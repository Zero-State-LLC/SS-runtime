import SpriteKit
import SwiftUI
import Testing
import Vision
@testable import SSRuntime
@testable import SurveillanceCore

@Suite(.serialized) @MainActor
struct WeaponUpgradePresentationTests {
    @Test func dischargeRequiresMatchingEventAndExpiresWithoutNodeGrowth() throws {
        var snap = PresentationSnapshot(try Simulation.make(seed: 1).state)
        snap.tick = 1
        let id = EntityID(999)
        snap.combatFeedback.shot = .init(projectile: id, origin: .init(unitsX: 40, unitsY: 50), velocity: .init(unitsX: -12, unitsY: 0))
        let renderer = CombatFeedbackRenderer()
        renderer.update(snap, events: [], settings: .standard)
        #expect(renderer.discharge.isHidden)
        snap.tick = 2
        let event = AuthoritativeEvent(tick: 2, phase: 7, type: .weaponFired, primary: id, payload: [:], insertion: 0)
        renderer.update(snap, events: [event], settings: .standard)
        #expect(!renderer.discharge.isHidden)
        #expect(renderer.discharge.position == CGPoint(x: 40, y: 50))
        #expect(abs(abs(renderer.aim.zRotation) - .pi) < 0.001)
        // Facing is deliberately east; aim is west.
        #expect(snap.playerDirection == "e")
        for tick in 3...1000 {
            snap.tick = UInt64(tick)
            snap.combatFeedback = .init()
            renderer.update(snap, events: [], settings: .standard)
            #expect(renderer.root.children.count == 4)
        }
        #expect(renderer.discharge.isHidden)
        renderer.reset()
        let allHidden = renderer.root.children.allSatisfy { $0.isHidden }
        #expect(allHidden)
    }

    @Test func upgradeContoursAreDistinctStaticUnderReductionAndClearOnRestart() throws {
        var snap = PresentationSnapshot(try Simulation.make(seed: 1).state)
        snap.tick = 20
        snap.combatFeedback.jammerReducedExposure = true
        snap.ghostConcealmentActive = true
        let renderer = CombatFeedbackRenderer()
        var reduced = PresentationVFXSettings.standard
        reduced.reducedMotion = true
        renderer.update(snap, events: [], settings: reduced)
        #expect(!renderer.jammer.isHidden && !renderer.concealment.isHidden)
        #expect(renderer.jammer.zRotation == 0)
        #expect(!renderer.jammer.hasActions() && !renderer.concealment.hasActions())
        #expect(renderer.jammer.path?.boundingBox != renderer.concealment.path?.boundingBox)
        snap.tick += 1
        snap.combatFeedback = .init()
        snap.ghostConcealmentActive = false
        renderer.update(snap, events: [], settings: reduced)
        #expect(renderer.jammer.isHidden && renderer.concealment.isHidden)
        renderer.reset()
        let allHidden = renderer.root.children.allSatisfy { $0.isHidden }
        #expect(allHidden)
    }

    @Test(arguments: [UInt8(0), 1, 2])
    func nativeChoiceBoundaryFreezesUntilChoiceAndClearsHeldInput(index: UInt8) throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_primeEncounterForCompletion("M-A")
        let session = GameSession(simulation: sim)
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 844, height: 390))
        view.isPaused = true
        let scene = GameScene(size: view.bounds.size, session: session)
        view.presentScene(scene)
        defer { view.presentScene(nil) }
        let finger = NSObject()
        let token = TouchController.TouchToken(id: ObjectIdentifier(finger))
        let layout = try #require(scene.controlLayout)
        scene.beginTouch(token: token, atPoints: CGPoint(x: layout.stickCentre.x + layout.stickRadius, y: layout.stickCentre.y))
        scene.update(1)
        #expect(scene.upgradeSelection.isPresented)
        let tick = scene.currentTick
        scene.update(2)
        #expect(scene.currentTick == tick)
        #expect(!scene.chooseUpgrade(3))
        #expect(scene.chooseUpgrade(index))
        #expect(!scene.chooseUpgrade((index + 1) % 3))
        scene.update(3)
        #expect(scene.currentTick == tick + 1)
        #expect(session.simulation.state.upgrade.selected == UpgradeID.from(index: index))
        #expect(session.commandLog.last?.moveX == 0)
        #expect(session.commandLog.last?.dodgePressed == false)
        #expect(!scene.upgradeSelection.isPresented)
        scene.update(4)
        #expect(session.commandLog.last?.moveX == 0)
        scene.restartRun()
        #expect(!scene.upgradeSelection.isPresented && !scene.upgradeSelection.submitted)
    }

    /// Raster the production host, not a SpriteKit stand-in or model-only fixture.
    /// Native touch/VoiceOver activation remains separate physical acceptance.
    @Test func shippingOverlayRendersAllChoicesAfterMACompletionAndDismissesAfterChoice() async throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_primeEncounterForCompletion("M-A")
        let scene = GameScene(size: CGSize(width: 844, height: 390), session: GameSession(simulation: sim))
        let skView = SKView(frame: CGRect(origin: .zero, size: scene.size))
        skView.isPaused = true
        // SKView presentation can schedule callbacks after this async test yields.
        // Hold through the production guard, not only the view's initial flag.
        scene.setPaused(true)
        skView.presentScene(scene)
        scene.setPaused(true)
        let heldTick = scene.currentTick
        let host = UIHostingController(rootView: UpgradeOverlayHost(scene: scene))
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        window.frame = skView.bounds
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            skView.presentScene(nil)
            window.isHidden = true
            window.rootViewController = nil
        }
        try await Task.sleep(for: .milliseconds(300))
        let before = try captureHostedRaster(host.view, name: "upgrade-before")
        #expect(!before.joined(separator: " ").contains("Choose one upgrade"))
        #expect(!scene.upgradeSelection.isPresented)
        #expect(scene.currentTick == heldTick)

        scene.setPaused(false)
        scene.update(1)
        scene.setPaused(true)
        try #require(scene.upgradeSelection.isPresented)
        try await Task.sleep(for: .milliseconds(300))
        let top = try captureHostedRaster(host.view, name: "upgrade-top")
        #expect(top.joined(separator: " ").contains("Choose one upgrade"))
        let scroll = try #require(firstScrollView(in: host.view))
        let maximumOffset = max(0, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
        var visibleText = top
        for (index, offset) in [maximumOffset / 2, maximumOffset].enumerated() {
            scroll.setContentOffset(CGPoint(x: 0, y: offset), animated: false)
            try await Task.sleep(for: .milliseconds(300))
            visibleText += try captureHostedRaster(host.view, name: "upgrade-scroll-\(index)")
        }
        let renderedCopy = visibleText.joined(separator: " ")
        for card in UpgradePresentation.selectionCards() {
            #expect(renderedCopy.contains(card.name))
        }
        print("UPGRADE_UI_RENDERED_CARDS: \(renderedCopy)")
        // Action logic is already tested independently above. This call tests
        // that its publication removes the actual rendered SwiftUI surface.
        try #require(scene.chooseUpgrade(0))
        scene.setPaused(false)
        scene.update(2)
        scene.setPaused(true)
        try await Task.sleep(for: .milliseconds(300))
        let after = try captureHostedRaster(host.view, name: "upgrade-after")
        #expect(!after.joined(separator: " ").contains("Choose one upgrade"))
        #expect(!scene.upgradeSelection.isPresented)
        #expect(scene.session.simulation.state.upgrade.selected == .signalJammer)
    }

    /// A known visible SwiftUI control validates the raster/OCR detector.
    /// Public UIKit AX traversal was falsified by this control, see issue #305.
    @Test func rasterProbeRecognizesKnownVisibleSwiftUIButtonControl() async throws {
        let host = UIHostingController(rootView:
            Button("KNOWN VISIBLE BUTTON") {}
                .accessibilityIdentifier("upgrade-positive-control")
                .padding(40)
                .background(Color.white)
                .foregroundStyle(Color.black))
        let windowScene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        window.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await Task.sleep(for: .milliseconds(300))
        host.view.layoutIfNeeded()
        let recognized = try captureHostedRaster(host.view, name: "known-button-control")
        print("UPGRADE_UI_CONTROL_RASTER: \(recognized)")
        #expect(recognized.joined(separator: " ").contains("KNOWN VISIBLE BUTTON"))
    }

    private func captureHostedRaster(_ view: UIView, name: String) throws -> [String] {
        view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in
            view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
        }
        let png = try #require(image.pngData())
        let cgImage = try #require(image.cgImage)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
        let text = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        let roots = [FileManager.default.temporaryDirectory.appendingPathComponent("ss-upgrade-ui-probe"),
                     URL(fileURLWithPath: "/tmp/ss-upgrade-ui-probe", isDirectory: true)]
        for root in roots {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try png.write(to: root.appendingPathComponent("\(name).png"), options: .atomic)
            try text.joined(separator: "\n").write(to: root.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
        }
        return text
    }

    private func firstScrollView(in root: UIView) -> UIScrollView? {
        if let scroll = root as? UIScrollView { return scroll }
        for child in root.subviews {
            if let scroll = firstScrollView(in: child) { return scroll }
        }
        return nil
    }

    @Test func accessibilityTextUsesScrollingSingleColumnAndNativeSurfaceHosts() {
        #expect(UpgradeSelectionView.columnCount(width: 844, accessibility: false) == 3)
        #expect(UpgradeSelectionView.columnCount(width: 844, accessibility: true) == 1)
        #expect(UpgradeSelectionView.columnCount(width: 667, accessibility: false) == 1)
        let model = UpgradeSelectionModel()
        model.synchronize(pending: true)
        let host = UIHostingController(rootView: UpgradeSelectionView(model: model, onChoose: { _ in })
            .environment(\.dynamicTypeSize, .accessibility3))
        host.loadViewIfNeeded()
        host.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        host.view.layoutIfNeeded()
        #expect(host.view.bounds.width == 667)
        #expect(!model.submitted) // Layout/focus must not implicitly choose.
    }
}
