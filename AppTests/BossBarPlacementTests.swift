import SpriteKit
@testable import SurveillanceCore
import Testing
import UIKit
@testable import SSRuntime

/// OD-2: verify the compact bottom-center boss integrity bar remains inside the
/// safe canvas, never overlaps controls or upper-arena combat space, and leaves
/// authoritative simulation untouched across supported viewports and HUD scales.
@Suite(.serialized) @MainActor
struct BossBarPlacementTests {
    @Test func compactBossBarStaysClearOfControlsAndUpperCombatField() throws {
        let phases: [BossPhase] = [.publicSafety, .civilLiberties, .temporarySafeguard, .independentReview]
        for size in [CGSize(width: 704, height: 326), CGSize(width: 667, height: 375), CGSize(width: 844, height: 390)] {
            for hand in [Handedness.left, .right] {
                for scale in HUDScaleSetting.allCases {
                    for insets in [
                        EdgeInsetsPoints.zero,
                        EdgeInsetsPoints(top: 0, left: 44, bottom: 21, right: 20),
                        EdgeInsetsPoints(top: 12, left: 20, bottom: 21, right: 44)
                    ] {
                        let projector = HUDProjector(viewSize: size, safeInsets: insets, sceneSize: size)
                        let hud = HUDRenderer()
                        hud.configure(projector: projector, handedness: hand, hudScale: scale)
                        let session = GameSession()
                        let digest = session.simulation.state.digest()
                        for phase in phases {
                            hud.reset()
                            var snapshot = session.snapshot
                            snapshot.upgrade = .ricochetPulse
                            snapshot.boss = PresentationSnapshot.BossHUD(
                                id: EntityID(999),
                                integrity: 420,
                                maxIntegrity: 600,
                                phase: phase,
                                inTransition: false
                            )
                            hud.captions = [
                                CaptionBoard.Entry(
                                    text: "3 BOLTS: NARROWLY TAILORED",
                                    cueId: "test",
                                    captionClass: .safety,
                                    priority: 1,
                                    tick: 0,
                                    sequence: 0
                                )
                            ]
                            hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)

                            func node(_ key: String) throws -> SKNode {
                                try #require(hud.root.children.first { $0.userData?["hudElementKey"] as? String == key })
                            }
                            func points(_ frame: CGRect) -> CGRect {
                                let topLeft = projector.points(fromScenePoint: CGPoint(x: frame.minX, y: frame.maxY))
                                let bottomRight = projector.points(fromScenePoint: CGPoint(x: frame.maxX, y: frame.minY))
                                return CGRect(
                                    x: topLeft.x,
                                    y: topLeft.y,
                                    width: bottomRight.x - topLeft.x,
                                    height: bottomRight.y - topLeft.y
                                )
                            }

                            let barFrame = try node("boss-frame").calculateAccumulatedFrame()
                            let phaseLabel = try node("boss-phase").calculateAccumulatedFrame()
                            let backdrop = try node("boss-backdrop").calculateAccumulatedFrame()
                            let barPoints = points(barFrame)
                            let backdropPoints = points(backdrop)
                            let safe = CGRect(x: 0, y: 0, width: projector.safeWidth, height: projector.safeHeight)

                            #expect(safe.contains(barPoints), "Boss bar out of safe bounds: \(size), \(hand), \(scale)")
                            #expect(safe.contains(points(phaseLabel)), "Boss phase label out of safe bounds: \(size), \(hand), \(scale)")
                            #expect(barPoints.minY > CGFloat(projector.safeHeight) * 0.72, "Boss bar must stay in bottom HUD strip, clear of Authority Court north entry")
                            #expect(backdropPoints.maxY <= CGFloat(projector.safeHeight), "Boss backdrop must stay inside safe height")

                            for key in ["integrity-frame", "exposure-frame", "upgrade-badge", "control-pause", "control-dodge", "control-stick-base", "caption-0"] {
                                #expect(!backdrop.intersects(try node(key).calculateAccumulatedFrame()),
                                        "Boss bar overlaps \(key): \(size), \(hand), \(scale)")
                            }
                            #expect(session.simulation.state.digest() == digest)
                        }
                    }
                }
            }
        }
    }

    @Test func compactBossBarClearsBossScreenFrameInCourtFraming() throws {
        let size = CGSize(width: 704, height: 326)
        let projector = HUDProjector(viewSize: size, safeInsets: .zero, sceneSize: size)
        let hud = HUDRenderer()
        hud.configure(projector: projector, handedness: .right, hudScale: .standard)
        let session = GameSession()
        var snapshot = session.snapshot
        snapshot.boss = PresentationSnapshot.BossHUD(
            id: EntityID(999),
            integrity: 480,
            maxIntegrity: 600,
            phase: .publicSafety,
            inTransition: false
        )
        hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
        let backdrop = try #require(
            hud.root.children.first { $0.userData?["hudElementKey"] as? String == "boss-backdrop" }
        ).calculateAccumulatedFrame()

        // Boss sprite is 96x96 in scene space centered on its projected offset from Player/camera center.
        // Verify north entry, level combat, and south-flank combat framing never intersect boss-backdrop.
        let bossScreenOffsets: [CGPoint] = [
            CGPoint(x: 0, y: 72),      // north of Player in Authority Court
            CGPoint(x: 84, y: 12),     // level engagement
            CGPoint(x: 168, y: -64),   // south-east flank (route-firstRun-boss-combat framing)
            CGPoint(x: -168, y: -64)   // south-west flank
        ]
        for offset in bossScreenOffsets {
            let bossRect = CGRect(x: offset.x - 48, y: offset.y - 48, width: 96, height: 96)
            #expect(!backdrop.intersects(bossRect), "Boss bar overlaps boss sprite at screen offset \(offset)")
        }
    }

    @Test func occlusionFadesBuildingAndPropForLivingEnemies() throws {
        let state = try Simulation.make(seed: 1).state
        var snap = PresentationSnapshot(state)
        // Park Player far from tested occluders so living enemy alone drives occlusion.
        snap.player.x = 64
        snap.player.y = 64
        snap.player.exactX = 64
        snap.player.exactY = 64
        snap.enemies = []

        let renderer = WorldRenderer()
        renderer.is25DProjected = true
        renderer.render(snap)

        let (_, buildingEntry) = try #require(renderer.buildingSprites.first)
        let parklet = try #require(
            renderer.uprightPropSprites.first { ($0.name ?? "").contains("parklet") }
        )
        #expect(abs(buildingEntry.sprite.alpha - 1.0) < 0.02, "Building starts opaque when clear")
        #expect(abs(parklet.alpha - 1.0) < 0.02, "Parklet starts opaque when clear")

        func livingEnemy(x: Double, y: Double) -> PresentationSnapshot.CircleSprite {
            PresentationSnapshot.CircleSprite(
                id: EntityID(9001),
                x: Int(x.rounded()),
                y: Int(y.rounded()),
                exactX: x,
                exactY: y,
                radius: 14,
                role: "cableCarCorrelator",
                silhouette: .longChassis,
                clipId: "cableCarCorrelator_idle",
                direction: "s"
            )
        }

        // Shift (+d, +d) in world space moves strictly straight up (+Y) on screen behind the facade.
        snap.enemies = [
            livingEnemy(x: Double(buildingEntry.box.center.x) + 24, y: Double(buildingEntry.box.center.y) + 24)
        ]
        renderer.render(snap)
        #expect(abs(buildingEntry.sprite.alpha - 0.35) < 0.02, "Building must fade to 0.35 when overlapping a living enemy behind it")

        snap.enemies = [livingEnemy(x: 64, y: 64)]
        renderer.render(snap)
        #expect(abs(buildingEntry.sprite.alpha - 1.0) < 0.02, "Building must restore to 1.0 once living enemy clears it")

        snap.enemies = [
            livingEnemy(x: Double(parklet.position.x) + 16, y: Double(parklet.position.y) + 16)
        ]
        renderer.render(snap)
        #expect(abs(parklet.alpha - 0.35) < 0.02, "Upright prop must fade to 0.35 when overlapping a living enemy behind it")

        snap.enemies = [livingEnemy(x: 64, y: 64)]
        renderer.render(snap)
        #expect(abs(parklet.alpha - 1.0) < 0.02, "Upright prop must restore to 1.0 once living enemy clears it")
    }
}
