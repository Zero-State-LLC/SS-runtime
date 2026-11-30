import SpriteKit
@testable import SurveillanceCore
import Testing
import UIKit
@testable import SSRuntime

/// D-134 / T1065: exercise the actual renderer, not guessed GameScene internals.
@Suite(.serialized) @MainActor
struct CaptionPlacementTests {
    @Test func captionsClearTheBadgeAndControlsWithoutChangingCopy() throws {
        let copies = ["3 BOLTS: NARROWLY TAILORED", "1 RING, 1 GAP: INDEPENDENTLY REVIEWED", "PLAYER DAMAGED"]
        for size in [CGSize(width: 704, height: 326), CGSize(width: 667, height: 375), CGSize(width: 844, height: 390)] {
            for hand in [Handedness.left, .right] {
                for scale in HUDScaleSetting.allCases {
                    for insets in [EdgeInsetsPoints.zero, EdgeInsetsPoints(top: 0, left: 44, bottom: 21, right: 20)] {
                    let projector = HUDProjector(viewSize: size, safeInsets: insets, sceneSize: size)
                    let hud = HUDRenderer()
                    hud.configure(projector: projector, handedness: hand, hudScale: scale)
                    let session = GameSession()
                    var snapshot = session.snapshot
                    snapshot.upgrade = .ricochetPulse
                    hud.captions = copies.enumerated().map { index, text in
                        CaptionBoard.Entry(text: text, cueId: "test", captionClass: .safety,
                                           priority: 1, tick: 0, sequence: index)
                    }
                    hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
                    func node(_ key: String) throws -> SKNode {
                        try #require(hud.root.children.first { $0.userData?["hudElementKey"] as? String == key })
                    }
                    let obstacles = try ["upgrade-badge", "control-dodge", "control-stick-base", "control-pause"].map { try node($0).calculateAccumulatedFrame() }
                    let safeFrame = CGRect(x: -size.width / 2 + insets.left, y: -size.height / 2 + insets.bottom,
                                           width: size.width - insets.left - insets.right, height: size.height - insets.top - insets.bottom)
                    var previous: CGRect?
                    for (index, copy) in copies.enumerated() {
                        let label = try #require(try node("caption-\(index)") as? SKLabelNode)
                        let frame = label.calculateAccumulatedFrame()
                        #expect(label.text == "▌ " + copy)
                        #expect(abs(label.fontSize - 8 * HUDRenderer.framingScale) < 0.000001)
                        #expect(label.horizontalAlignmentMode == .right)
                        #expect(safeFrame.contains(frame), "Caption containment: \(size), \(hand), \(scale)")
                        for obstacle in obstacles {
                            #expect(!frame.intersects(obstacle), "Caption overlaps a badge/control: \(size), \(hand), \(scale)")
                        }
                        if let previous { #expect(frame.maxY < previous.minY) }
                        previous = frame
                    }
                    // The real node reuse path must clear expired captions, not leave stale text.
                    hud.captions = []
                    hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
                    #expect(!hud.root.children.contains { ($0.userData?["hudElementKey"] as? String)?.hasPrefix("caption-") == true })
                    }
                }
            }
        }
    }
}
