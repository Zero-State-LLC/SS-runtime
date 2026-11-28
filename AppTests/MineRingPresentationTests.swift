import CoreGraphics
import SpriteKit
import Testing
@testable import SSRuntime
@testable import SurveillanceCore

/// D-122 (`visual-language-002`): the Victorian Vendor mine renders a high-contrast
/// `#EF4B47` ring with a 2-unit dark outer keyline, sweeping arming progress arc
/// while arming, and subtle wash + width 4 stroke once armed.
@Suite(.serialized)
@MainActor
struct MineRingPresentationTests {
    private static func rgba(_ color: SKColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        let space = CGColorSpace(name: CGColorSpace.extendedSRGB)!
        let converted = color.cgColor.converted(to: space, intent: .defaultIntent, options: nil) ?? color.cgColor
        let parts = converted.components ?? []
        let thousandth = { (index: Int) -> CGFloat in
            let value = index < parts.count ? parts[index] : -1
            return (value * 1000).rounded() / 1000
        }
        return (thousandth(0), thousandth(1), thousandth(2), thousandth(3))
    }

    @Test func ringUsesD122KeylinedCrimsonAndSweepingArmingArc() throws {
        let state = try Simulation.make(seed: 1).state
        let mine = try #require(state.content.standardEnemies[.victorianVendor]?.mine)
        var snap = PresentationSnapshot(state)
        let arming = PresentationSnapshot.MineSprite(
            id: EntityID(7),
            x: 40,
            y: 50,
            radius: mine.radius,
            armed: false,
            armRemaining: mine.arm / 2,
            lifeRemaining: mine.lifetime
        )
        let armed = PresentationSnapshot.MineSprite(
            id: EntityID(8),
            x: 80,
            y: 90,
            radius: mine.radius,
            armed: true,
            armRemaining: 0,
            lifeRemaining: mine.lifetime
        )
        snap.mines = [arming, armed]

        let renderer = WorldRenderer()
        renderer.render(snap)

        let armingNode = try #require(renderer.root.childNode(withName: "//mine-7") as? SKShapeNode)
        let armedNode = try #require(renderer.root.childNode(withName: "//mine-8") as? SKShapeNode)
        let armingKeyline = try #require(renderer.root.childNode(withName: "//mine-keyline-7") as? SKShapeNode)
        let armedKeyline = try #require(renderer.root.childNode(withName: "//mine-keyline-8") as? SKShapeNode)
        let armingSweep = renderer.root.childNode(withName: "//mine-sweep-7") as? SKShapeNode
        let armedSweep = renderer.root.childNode(withName: "//mine-sweep-8")

        let authored = SKShapeNode(circleOfRadius: CGFloat(mine.radius))
        let authoredBounds = try #require(authored.path).boundingBox
        let clear = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        let expectedCrimson = Self.rgba(SKColor(red: 239.0 / 255.0, green: 75.0 / 255.0, blue: 71.0 / 255.0, alpha: 0.95))
        #expect(Self.rgba(Palette.mineStroke) == expectedCrimson)
        #expect(Self.rgba(armingNode.fillColor) == clear)
        #expect(Self.rgba(armedNode.fillColor).3 > 0)
        for (sprite, node) in [(arming, armingNode), (armed, armedNode)] {
            #expect(Self.rgba(node.strokeColor) == expectedCrimson)
            #expect(node.path?.boundingBox == authoredBounds)
            #expect(node.position == CGPoint(x: sprite.x, y: sprite.y))
        }
        #expect(armingNode.lineWidth == 2)
        #expect(armedNode.lineWidth == 4)
        #expect(armingKeyline.lineWidth == 6)
        #expect(armedKeyline.lineWidth == 8)
        #expect(armingSweep != nil)
        #expect(armedSweep == nil)

        snap.mines = []
        renderer.render(snap)
        #expect(renderer.root.childNode(withName: "//mine-7") == nil)
        #expect(renderer.root.childNode(withName: "//mine-8") == nil)
        #expect(renderer.root.childNode(withName: "//mine-keyline-7") == nil)
        #expect(renderer.root.childNode(withName: "//mine-sweep-7") == nil)
    }
}
