import Foundation
import Testing
@testable import SurveillanceCore

@Suite(.serialized)
struct ClipMetadataTests {
    @Test func clipCatalogDeclaresRequiredMarkersAndFourDirections() throws {
        let catalog = try ClipCatalog.bundled()
        let ids = catalog.clips.map(\.clipId)
        let dodge = try #require(catalog.clipsById["player_dodge"])
        let hurt = try #require(catalog.clipsById["player_hurt"])
        let destroy = try #require(catalog.clipsById["camera_destroy"])
        let fieldOff = try #require(catalog.clipsById["camera_field_off"])
        let idle = try #require(catalog.clipsById["player_idle"])
        let anticipateStates = ClipCatalog.distinctEnemyAnticipateIds.compactMap { catalog.clipsById[$0]?.state }
        let cameraDirections = catalog.clips.filter { $0.actorRole == "camera" }.map(\.directions)
        let dodgeFramesLookLikeEvent = dodge.frameIds.contains("dodgeStarted")
        let camerasHaveNoDirections = cameraDirections.allSatisfy { $0.isEmpty }
        let destroyTiming = try destroy.timing(forDirection: "none")
        let destroyDurationMs = Int((destroyTiming.frameSeconds.reduce(0, +) * 1000).rounded())
        #expect(catalog.schemaVersion == ContractVersions.clipMetadata)
        #expect(catalog.animationVersion == ContractVersions.animation)
        #expect(ids == ClipCatalog.v2ClipIds)
        #expect(dodge.directions == ClipCatalog.fourDirections)
        #expect(dodge.authoritativeEventMarker == EventType.dodgeStarted.rawValue)
        #expect(catalog.eventType(forClipId: "player_dodge") == .dodgeStarted)
        #expect(!dodgeFramesLookLikeEvent)
        #expect(hurt.authoritativeEventMarker == EventType.playerDamaged.rawValue)
        #expect(destroy.authoritativeEventMarker == EventType.cameraDestroyed.rawValue)
        #expect(destroyDurationMs <= 350)
        #expect(fieldOff.authoritativeEventMarker == EventType.cameraDestroyed.rawValue)
        #expect(fieldOff.blendOrTransition == "immediateOnEvent")
        #expect(fieldOff.audioCue == "camera_field_off")
        #expect(idle.loop)
        #expect(idle.authoritativeEventMarker == "none")
        #expect(idle.eventType == nil)
        #expect(Set(anticipateStates).count == 5)
        #expect(camerasHaveNoDirections)
    }

    @Test func clipCatalogUnknownSchemaFailsClosed() throws {
        let json = #"{"schemaVersion":"clip-metadata-000","animationVersion":"animation-civic-seam-001","clips":[]}"#.data(using: .utf8)!
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected schema failure")
        } catch ClipMetadataError.schemaVersion {
        }
    }

    @Test func clipCatalogMissingFieldFailsClosed() throws {
        let json = try mutatedBundled { clips in
            clips[0].removeValue(forKey: "authoritativeEventMarker")
        }
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected missing key")
        } catch ClipMetadataError.missingKey("authoritativeEventMarker") {
        }
    }

    @Test func clipCatalogMissingRequiredClipFailsClosed() throws {
        let json = try mutatedBundled { clips in
            clips.removeAll { ($0["clipId"] as? String) == "player_idle" }
        }
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected missing required clip")
        } catch ClipMetadataError.missingRequiredClip("player_idle") {
        }
    }

    @Test func clipCatalogRejectsMarkerCopiedFromFrameId() throws {
        let json = try mutatedBundled { clips in
            clips[0]["frameIds"] = ["none"]
        }
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected marker/frame collision")
        } catch ClipMetadataError.markerMatchesFrameId("player_idle") {
        }
    }

    @Test func clipCatalogRejectsUnknownEventMarker() throws {
        let json = try mutatedBundled { clips in
            clips[0]["authoritativeEventMarker"] = "inventedEvent"
        }
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected invalid marker")
        } catch ClipMetadataError.invalidMarker("player_idle") {
        }
    }

    @Test func clipCatalogFieldOffCannotWaitForDestroyClip() throws {
        let json = try mutatedBundled { clips in
            if let index = clips.firstIndex(where: { ($0["clipId"] as? String) == "camera_field_off" }) {
                clips[index]["cancelWindows"] = ["camera_destroy"]
                clips[index]["blendOrTransition"] = "waitForDestroyClip"
            }
        }
        do {
            _ = try ClipCatalogLoader.decode(json)
            Issue.record("expected camera field-off failure")
        } catch ClipMetadataError.cameraFieldOff {
        }
    }

    @Test func bothLoadersRejectUnsupportedTimingAndMalformedScalars() throws {
        let catalog = try AssetCatalog.bundled()
        let mutations: [(inout [[String: Any]]) -> Void] = [
            { $0[0]["framesPerSecond"] = 12 },
            { $0[0]["timing"] = ["unitsPerSecond": 0, "frameUnits": [1]] },
            { $0[0]["timing"] = ["unitsPerSecond": true, "frameUnits": [1]] },
            { $0[0]["timing"] = ["unitsPerSecond": 24, "frameUnits": [1.5]] },
            { $0[0]["loop"] = 1 },
            { $0[0]["anchor"] = ["x": 32.5, "y": 56] },
            { $0[0]["anchor"] = ["x": true, "y": false] },
            { $0[0]["anchor"] = ["x": 32, "y": 56, "extra": 1] }
        ]
        for mutate in mutations {
            let data = try mutatedBundled(mutate)
            #expect(throws: ClipMetadataError.self) { try ClipCatalogLoader.decode(data) }
            #expect(throws: ClipMetadataError.self) {
                try ClipFrameLibrary.make(clipJSON: data, catalog: catalog)
            }
        }
    }

    @Test func deliveryPreservesEveryValidatedClip() throws {
        let catalog = try ClipCatalog.bundled()
        let library = try ClipFrameLibrary.bundled()
        #expect(library.clips.count == catalog.clips.count)
        for source in catalog.clips {
            let delivered = try #require(library.clip(source.clipId))
            #expect(delivered.frameIds == source.frameIds)
            #expect(delivered.directions == source.directions)
            #expect(delivered.framesPerSecond == source.framesPerSecond)
            #expect(delivered.loop == source.loop)
            #expect(delivered.anchor == VecI(x: source.anchor.x, y: source.anchor.y))
            #expect(delivered.actorRole == source.actorRole)
            for direction in source.directions {
                #expect(library.frameIds(clipId: source.clipId, direction: direction) == source.frameIds(forDirection: direction))
            }
        }
    }

    @Test func deliveryAndReactionSelectAuthoredFacingWhenFramesInterleave() throws {
        let data = try mutatedBundled { clips in
            let ids = clips[0]["frameIds"] as! [String]
            let groups = ClipCatalog.fourDirections.map { direction in
                ids.filter { $0.contains("_\(direction)_") }
            }
            clips[0]["frameIds"] = (0..<groups[0].count).flatMap { index in
                groups.map { $0[index] }
            }
        }
        let catalog = try ClipCatalogLoader.decode(data)
        let library = try ClipFrameLibrary.make(clipJSON: data, catalog: AssetCatalog.bundled())
        let clip = try #require(catalog.clips.first)
        for direction in ClipCatalog.fourDirections {
            let ids = library.frameIds(clipId: clip.clipId, direction: direction)
            #expect(!ids.isEmpty)
            #expect(ids.allSatisfy { $0.contains("_\(direction)_") })
            #expect(ids == clip.frameIds(forDirection: direction))
            #expect(library.timing(clipId: clip.clipId, direction: direction) == (try clip.timing(forDirection: direction)))
        }
    }

    private func mutatedBundled(_ mutate: (inout [[String: Any]]) -> Void) throws -> Data {
        var root = try JSONSerialization.jsonObject(with: SpecBundle.contract(ContractVersions.clipMetadata)) as! [String: Any]
        var clips = root["clips"] as! [[String: Any]]
        mutate(&clips)
        root["clips"] = clips
        return try JSONSerialization.data(withJSONObject: root)
    }
}
