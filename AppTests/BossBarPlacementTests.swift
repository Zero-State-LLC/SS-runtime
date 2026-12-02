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
        let scene = SKScene(size: size)
        let worldScaleNode = SKNode()
        worldScaleNode.yScale = WorldProjection.groundYScale
        let worldRotateNode = SKNode()
        worldRotateNode.zRotation = WorldProjection.groundRotationRadians
        let cameraNode = SKCameraNode()
        scene.addChild(worldScaleNode)
        worldScaleNode.addChild(worldRotateNode)
        scene.addChild(cameraNode)
        scene.camera = cameraNode

        let renderer = WorldRenderer()
        renderer.is25DProjected = true
        worldRotateNode.addChild(renderer.root)

        let hud = HUDRenderer()
        hud.configure(projector: projector, handedness: .right, hudScale: .standard)
        cameraNode.addChild(hud.root)

        let session = GameSession()
        let state = try Simulation.make(seed: 1).state
        let playerWorld = CGPoint(x: 1920, y: 640)
        cameraNode.position = WorldProjection.toScreen(playerWorld)

        // World-space offsets from Player covering Authority Court north entry,
        // level engagement, directly due-south in the lower combat band, and south flanks.
        let bossWorldOffsets: [(label: String, dx: Double, dy: Double)] = [
            ("north-court", 140, 140),
            ("level-east", 120, -120),
            ("due-south-lower-band", -120, -120),
            ("south-east-flank", 20, -220),
            ("south-west-flank", -220, 20)
        ]

        for offset in bossWorldOffsets {
            var snapshot = PresentationSnapshot(state)
            snapshot.player.x = Int(playerWorld.x)
            snapshot.player.y = Int(playerWorld.y)
            snapshot.player.exactX = Double(playerWorld.x)
            snapshot.player.exactY = Double(playerWorld.y)
            let bx = Double(playerWorld.x) + offset.dx
            let by = Double(playerWorld.y) + offset.dy
            let bossId = EntityID(999)
            snapshot.enemies = [
                PresentationSnapshot.CircleSprite(
                    id: bossId,
                    x: Int(bx.rounded()),
                    y: Int(by.rounded()),
                    exactX: bx,
                    exactY: by,
                    radius: 30,
                    role: "algorithmicModerate",
                    silhouette: .officialInsignia,
                    clipId: "algorithmicModerate_idle",
                    direction: "s"
                )
            ]
            snapshot.boss = PresentationSnapshot.BossHUD(
                id: bossId,
                integrity: 480,
                maxIntegrity: 600,
                phase: .publicSafety,
                inTransition: false
            )
            renderer.render(snapshot)
            hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)

            let bossSprite = try #require(
                renderer.nodes[.actors]?["sprite-enemy-\(bossId.raw)"] as? SKSpriteNode
            )
            let backdropNode = try #require(
                hud.root.children.first { $0.userData?["hudElementKey"] as? String == "boss-backdrop" }
            )

            // Project both the real Boss sprite and boss-backdrop into the exact same cameraNode coordinate space.
            let sx = -bossSprite.size.width * bossSprite.anchorPoint.x
            let sy = -bossSprite.size.height * bossSprite.anchorPoint.y
            let sw = bossSprite.size.width
            let sh = bossSprite.size.height
            let bossPts = [
                CGPoint(x: sx, y: sy),
                CGPoint(x: sx + sw, y: sy),
                CGPoint(x: sx, y: sy + sh),
                CGPoint(x: sx + sw, y: sy + sh)
            ].map { cameraNode.convert($0, from: bossSprite) }
            let bossRectInCamera = CGRect(
                x: bossPts.map(\.x).min()!,
                y: bossPts.map(\.y).min()!,
                width: bossPts.map(\.x).max()! - bossPts.map(\.x).min()!,
                height: bossPts.map(\.y).max()! - bossPts.map(\.y).min()!
            )
            let backdropInCamera = backdropNode.calculateAccumulatedFrame()
            #expect(
                !backdropInCamera.intersects(bossRectInCamera),
                "Boss bar \(backdropInCamera) overlaps real projected boss \(bossRectInCamera) at \(offset.label)"
            )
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
