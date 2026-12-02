import SpriteKit
import Testing
import UIKit
@testable import SSRuntime
@testable import SurveillanceCore

/// D-134 / T1066: staged comparison, never represented as a legal replay.
@Suite(.serialized) @MainActor
struct AuthoredPropComparisonTests {
    @Test func exportUnchangedAuthoredPropsBesidePlayer() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("ss-whole-scene-plates/authored-prop-comparison", isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let initial = GameSession()
        let omitted = try ArenaPresentation.bundled().omittedDecorationIds
        var seen = Set<String>()
        let props = initial.snapshot.decorations.filter {
            !omitted.contains($0.id) && $0.assetId.hasPrefix("env_prop_") && EnvironmentTextures.projectionPlane(for: $0.assetId) == .upright
                && seen.insert($0.assetId).inserted
        }
        let required: Set<String> = ["env_prop_newsbox", "env_prop_hydrant_meters", "env_prop_street_tree",
            "env_prop_trolley_pole", "env_prop_signal_mast", "env_prop_bus_shelter", "env_prop_parklet",
            "env_prop_bike_rack", "env_prop_seismic_brace"]
        #expect(Set(props.map(\.assetId)) == required, "Every non-omitted upright authored family must be captured")
        var records: [[String: Any]] = []
        for prop in props {
            var simulation = try Simulation.make(seed: 1)
            // Stage only the Player, retaining all actual decoration placements and sizes.
            let playerPosition = VecI(x: Int(prop.center.x) + 96, y: Int(prop.center.y))
            simulation.testing_setPlayerPosition(playerPosition)
            let session = GameSession(simulation: simulation)
            let digest = session.simulation.state.digest()
            let viewport = CGSize(width: 704, height: 326)
            let view = SKView(frame: CGRect(origin: .zero, size: viewport))
            view.isPaused = true
            let scene = GameScene(size: viewport, session: session)
            var settings = PresentationSettings.defaults
            settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
            scene.apply(settings: settings)
            view.presentScene(scene)
            defer { view.presentScene(nil) }
            scene.skipIntroIfRunning()
            let player = try #require(scene.childNode(withName: "//sprite-player") as? SKSpriteNode)
            var target: SKSpriteNode?
            scene.enumerateChildNodes(withName: "//environment-upright-*") { node, stop in
                if let sprite = node as? SKSpriteNode, sprite.name?.hasSuffix("-" + prop.assetId) == true {
                    target = sprite
                    stop.pointee = true
                }
            }
            let sprite = try #require(target, "Missing authored renderer node for \(prop.assetId)")
            func bounds(_ node: SKSpriteNode) -> CGRect {
                let x = -node.size.width * node.anchorPoint.x
                let y = -node.size.height * node.anchorPoint.y
                let corners = [CGPoint(x: x, y: y), CGPoint(x: x + node.size.width, y: y),
                               CGPoint(x: x, y: y + node.size.height), CGPoint(x: x + node.size.width, y: y + node.size.height)]
                    .map { scene.convert($0, from: node) }
                let xs = corners.map(\.x), ys = corners.map(\.y)
                return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            }
            func record(_ node: SKSpriteNode) -> [String: Any] {
                let box = bounds(node)
                let root = scene.convert(CGPoint.zero, from: node)
                return ["name": node.name ?? "", "sceneCanvas": [box.minX, box.minY, box.width, box.height],
                        "sceneAnchor": [root.x, root.y], "nodeSize": [node.size.width, node.size.height],
                        "anchorPoint": [node.anchorPoint.x, node.anchorPoint.y], "nodeScale": [node.xScale, node.yScale]]
            }
            let camera = try #require(scene.camera)
            let crop = CGRect(x: camera.position.x - viewport.width * camera.xScale / 2,
                              y: camera.position.y - viewport.height * camera.yScale / 2,
                              width: viewport.width * camera.xScale, height: viewport.height * camera.yScale)
            #expect(crop.contains(bounds(player)), "Player must be fully framed")
            #expect(crop.contains(bounds(sprite)), "Authored prop must be fully framed, never resized to fit")
            let texture = try #require(view.texture(from: scene, crop: crop))
            let image = UIImage(cgImage: texture.cgImage())
            let png = try #require(image.pngData())
            let filename = prop.assetId + "-authored-native.png"
            try png.write(to: out.appendingPathComponent(filename), options: .atomic)
            if prop.assetId == "env_prop_newsbox" {
                // V2 diagnostic only. Keep the shipping control and undo every visibility change.
                // Canvas/depth overlap identifies candidates, not opaque-pixel coverage or mesh roots.
                func depth(_ node: SKNode) -> CGFloat {
                    var value: CGFloat = 0
                    var current: SKNode? = node
                    while let item = current {
                        value += item.zPosition
                        current = item.parent
                    }
                    return value
                }
                var foreground: [SKSpriteNode] = []
                scene.enumerateChildNodes(withName: "//environment-upright-*") { node, _ in
                    guard let other = node as? SKSpriteNode, other !== sprite,
                          !other.isHidden, other.alpha > 0 else { return }
                    if [sprite, player].contains(where: {
                        depth(other) > depth($0) && bounds(other).intersects(bounds($0))
                    }) {
                        foreground.append(other)
                    }
                }
                foreground.sort { ($0.name ?? "") < ($1.name ?? "") }
                try #require(!foreground.isEmpty, "V2 must reproduce foreground canvas overlap")
                let originalHidden = foreground.map(\.isHidden)
                defer {
                    for (node, hidden) in zip(foreground, originalHidden) { node.isHidden = hidden }
                }
                let diagnostic = out.appendingPathComponent("supplemental-newsbox", isDirectory: true)
                try FileManager.default.createDirectory(at: diagnostic, withIntermediateDirectories: true)
                try png.write(to: diagnostic.appendingPathComponent("shipping-control.png"), options: .atomic)
                let targetBefore = record(sprite)
                let playerBefore = record(player)
                let hiddenRecords = foreground.map { other -> [String: Any] in
                    var value = record(other)
                    value["effectiveDepth"] = depth(other)
                    value["originalAlpha"] = other.alpha
                    value["originalIsHidden"] = other.isHidden
                    return value
                }
                for other in foreground { other.isHidden = true }
                let isolatedTexture = try #require(view.texture(from: scene, crop: crop))
                let isolated = try #require(UIImage(cgImage: isolatedTexture.cgImage()).pngData())
                try isolated.write(to: diagnostic.appendingPathComponent("foreground-hidden-DIAGNOSTIC.png"), options: .atomic)
                for (node, hidden) in zip(foreground, originalHidden) { node.isHidden = hidden }
                let restoredTexture = try #require(view.texture(from: scene, crop: crop))
                let restored = try #require(UIImage(cgImage: restoredTexture.cgImage()).pngData())
                try restored.write(to: diagnostic.appendingPathComponent("restored-control.png"), options: .atomic)
                try #require(restored == png, "Diagnostic must restore exact shipping-control PNG bytes")
                try #require(isolated != png, "Hiding overlap candidates must change actual pixels")
                try #require(session.simulation.state.digest() == digest, "Diagnostic cannot change simulation")
                let unchangedGeometry = try JSONSerialization.data(withJSONObject: [record(sprite), record(player)], options: .sortedKeys)
                    == JSONSerialization.data(withJSONObject: [targetBefore, playerBefore], options: .sortedKeys)
                try #require(unchangedGeometry, "Diagnostic cannot move or resize the Player or target")
                let diagnosticManifest: [String: Any] = [
                    "schema": "authored-prop-occlusion-diagnostic-001",
                    "status": "DIAGNOSTIC_ONLY_FOREGROUND_HIDDEN_NOT_SHIPPING_OR_ACCEPTANCE",
                    "assetId": prop.assetId, "authoredScalePermille": prop.scale,
                    "specificationCommit": ContractVersions.specificationCommit,
                    "worldPlacement": [prop.center.x, prop.center.y],
                    "stagedPlayerPosition": [playerPosition.x, playerPosition.y],
                    "digestBefore": digest, "digestAfter": session.simulation.state.digest(),
                    "viewportPoints": [704, 326],
                    "pixelWidth": image.cgImage!.width, "pixelHeight": image.cgImage!.height,
                    "prop": targetBefore, "player": playerBefore, "hiddenForeground": hiddenRecords,
                    "classifier": "upright foreground depth plus projected canvas overlap, not pixel coverage",
                    "rootStatus": "not-source-verified-do-not-infer-from-anchor",
                    "files": [
                        "shipping-control.png": SHA256.hex(Array(png)),
                        "foreground-hidden-DIAGNOSTIC.png": SHA256.hex(Array(isolated)),
                        "restored-control.png": SHA256.hex(Array(restored))],
                    "limits": "Only listed foreground nodes are hidden in the diagnostic. Original scene visibility is NOT repaired. Player remains staged, no legal traversal, source-root measurement, art admission or physical acceptance. V2 shipping obstruction remains open."
                ]
                try JSONSerialization.data(withJSONObject: diagnosticManifest, options: [.prettyPrinted, .sortedKeys])
                    .write(to: diagnostic.appendingPathComponent("manifest.json"), options: .atomic)
            }
            #expect(session.simulation.state.digest() == digest)
            records.append(["assetId": prop.assetId, "file": filename, "pngSHA256": SHA256.hex(Array(png)),
                            "pixelWidth": image.cgImage!.width, "pixelHeight": image.cgImage!.height,
                            "authoredScalePermille": prop.scale, "worldPlacement": [prop.center.x, prop.center.y],
                            "stagedPlayerPosition": [playerPosition.x, playerPosition.y], "digest": digest,
                            "prop": record(sprite), "player": record(player),
                            "rootStatus": ["env_prop_trolley_pole", "env_prop_seismic_brace"].contains(prop.assetId)
                                ? "source-registered" : "not-source-verified-do-not-infer-from-anchor"])
        }
        let manifest: [String: Any] = ["schema": "authored-prop-comparison-001",
            "status": "STAGED_AUTHORED_SCALE_COMPARISON_NOT_ACCEPTANCE",
            "specificationCommit": ContractVersions.specificationCommit,
            "viewportPoints": [704, 326], "records": records,
            "contractOmittedDecorationIds": omitted.sorted(),
            "limits": "Player position staged. No legal replay, art admission, physical FPS or inferred Meshy ground root. All prop sizes, textures and world placements unchanged."]
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
            .write(to: out.appendingPathComponent("manifest.json"), options: .atomic)
#if targetEnvironment(simulator)
        // Xcode may execute tests in a cloned simulator, whose container is not
        // returned by CI's get_app_container for the requested destination.
        // Mirror the exact packet to the same host root as the whole-scene tests.
        // Unlike best-effort evidence, a missing or changed mirror fails this test.
        let host = URL(fileURLWithPath: "/tmp/ss-whole-scene-plates/authored-prop-comparison", isDirectory: true)
        let files = records.compactMap { $0["file"] as? String } + [
            "manifest.json", "supplemental-newsbox/manifest.json",
            "supplemental-newsbox/shipping-control.png",
            "supplemental-newsbox/foreground-hidden-DIAGNOSTIC.png",
            "supplemental-newsbox/restored-control.png"]
        try #require(files.count == records.count + 5)
        for file in files {
            let data = try Data(contentsOf: out.appendingPathComponent(file))
            let destination = host.appendingPathComponent(file)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
            let retained = try Data(contentsOf: destination)
            try #require(retained == data, "Hosted evidence must retain exact bytes: \(file)")
        }
#endif
    }
}
