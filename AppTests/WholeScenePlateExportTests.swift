import CoreImage
import SpriteKit
@testable import SSRuntime
@testable import SurveillanceCore
import Testing
import UIKit

/// D-128 (`SA-005`) / T1042–T1046 / D-022–D-024 / E-021:
/// Exports whole-scene visual review plates from the shipping 2.5D `GameScene`,
/// `WorldRenderer`, and `HUDRenderer` at native `704 × 326`, `50%` scale,
/// grayscale, deuteranopia color-vision simulation, authoritative footprint
/// overlay, and `667 × 375` SE handedness layouts into `/tmp/ss-whole-scene-plates`.
///
/// Per `acceptance.md` (`Whole-scene acceptance clarification, 2026-11-16`),
/// exporting these plates satisfies technical capture (`SA-005-plates`) only and
/// never substitutes for owner visual acceptance (`SA-005-owner`).
@Suite(.serialized)
@MainActor
struct WholeScenePlateExportTests {
    private static let outDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("ss-whole-scene-plates", isDirectory: true)
    private static let hostOutDir = URL(fileURLWithPath: "/tmp/ss-whole-scene-plates", isDirectory: true)

    private func steer(_ session: GameSession, toward target: CGPoint, dodge: Bool = false) {
        let p = session.snapshot.player
        let dx = Double(target.x) - p.exactX
        let dy = Double(target.y) - p.exactY
        let dist = (dx * dx + dy * dy).squareRoot()
        if dist < 8 {
            session.moveX = 0
            session.moveY = 0
        } else {
            session.moveX = Int16((dx / dist * 1_000).rounded())
            session.moveY = Int16((dy / dist * 1_000).rounded())
        }
        session.dodgePressed = dodge
    }

    @Test func exportWholeSceneReviewPlatesFromShippingRenderer() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)

        // 1. Quiet composition in Z-02 Camera Corridor (Player, complete municipal Camera + paired-contour
        //    field, Transit Patrol + patrol cone, streetcar groove rails, 2.5D corner solids, ordinary HUD on).
        let quietSession = GameSession(simulation: try Simulation.make(seed: 1))
        quietSession.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for _ in 0..<110 {
            steer(quietSession, toward: CGPoint(x: 470, y: 360))
            quietSession.step()
            if quietSession.snapshot.player.x >= 460 { break }
        }
        let quietMeta = try renderAndExportSuite(
            prefix: "01-quiet-corridor",
            session: quietSession,
            includeOverlay: true,
            includeDeuteranopia: false
        )

        // 2. Legal encounter in M-A Civic Plaza Audit (Player firing Civic Pulse, aware standard enemies,
        //    Camera field, upright 2.5D civic architecture, ordinary HUD on).
        let legalSession = GameSession(simulation: try Simulation.make(seed: 1))
        legalSession.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for stepIdx in 0..<700 {
            let snap = legalSession.snapshot
            if snap.upgradePending {
                legalSession.pendingUpgradeChoice = UpgradeID.ricochetPulse.selectionIndex
                legalSession.moveX = 0
                legalSession.moveY = 0
                legalSession.dodgePressed = false
                legalSession.step()
                continue
            }
            let target: CGPoint
            if snap.player.exactX < 410 {
                target = CGPoint(x: 420, y: 420)
            } else if snap.player.exactX < 900, snap.enemies.filter({ !$0.unaware }).count < 2 {
                target = CGPoint(x: 960, y: 576)
            } else {
                target = CGPoint(x: 920 + Double((stepIdx / 30) % 2) * 80, y: 560)
            }
            steer(legalSession, toward: target, dodge: stepIdx % 90 == 45)
            legalSession.step()
            let current = legalSession.snapshot
            let awareCount = current.enemies.filter { !$0.unaware }.count
            if current.player.exactX >= 860, awareCount >= 3, !current.projectiles.isEmpty {
                break
            }
        }
        let legalMeta = try renderAndExportSuite(
            prefix: "02-legal-encounter",
            session: legalSession,
            includeOverlay: true,
            includeDeuteranopia: false
        )

        // 3. Dense legal encounter in M-C Lockdown Ring (forced Lockdown tint, >= 5 live enemies,
        //    Vendor receiptMine hostile keyline ring, Witch sutroBolts / telegraphs, ordinary HUD on).
        var denseSim = try Simulation.make(seed: 1)
        denseSim.testing_completeEncounter("M-A")
        denseSim.testing_completeEncounter("M-B")
        denseSim.testing_selectUpgrade(.ricochetPulse)
        denseSim.testing_setPlayerPosition(VecI(x: 1664, y: 832))
        _ = denseSim.state.exposure.resolveTick(
            survivingContactCount: 0,
            tamperAmounts: [],
            signalJammer: false,
            forceLockdown: true
        )
        if let cLast = denseSim.state.content.encounters["M-C"]?.waves.last {
            let queue = cLast.members.reversed().flatMap { Array(repeating: $0.archetype, count: $0.count) }
            denseSim.testing_activateEncounter("M-C", spawnQueue: queue)
        }
        let denseSession = GameSession(simulation: denseSim)
        denseSession.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for stepIdx in 0..<220 {
            denseSession.withMutableSimulation { sim in
                sim.testing_setPlayerIntegrity(sim.state.player.maxIntegrity)
            }
            let angle = Double(stepIdx) * 0.08
            let orbit = CGPoint(x: 1664 + cos(angle) * 72, y: 832 + sin(angle) * 72)
            steer(denseSession, toward: orbit, dodge: stepIdx % 75 == 30)
            denseSession.step()
            let cur = denseSession.snapshot
            if cur.enemies.count >= 5, !cur.mines.isEmpty, (!cur.telegraphs.isEmpty || !cur.projectiles.isEmpty) {
                break
            }
        }
        let denseMeta = try renderAndExportSuite(
            prefix: "03-dense-lockdown-encounter",
            session: denseSession,
            includeOverlay: true,
            includeDeuteranopia: true
        )

        // 4. SE-class `667 × 375` right-handed and left-handed full-viewport plates (`F-010`).
        let seRight = try exportViewportPlate(
            name: "04-se-667x375-right-handed",
            size: CGSize(width: 667, height: 375),
            handedness: .right,
            session: legalSession
        )
        let seLeft = try exportViewportPlate(
            name: "05-se-667x375-left-handed",
            size: CGSize(width: 667, height: 375),
            handedness: .left,
            session: legalSession
        )

        let manifest: [String: Any] = [
            "schemaVersion": "whole-scene-plates-001",
            "specificationCommit": ContractVersions.specificationCommit,
            "rulesetVersion": ContractVersions.ruleset,
            "visualVersion": "visual-civic-seam-002",
            "status": "CAPTURED_AWAITING_OWNER_ACCEPTANCE",
            "plates": [quietMeta, legalMeta, denseMeta, seRight, seLeft]
        ]
        let manifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        try manifestData.write(to: Self.outDir.appendingPathComponent("manifest.json"), options: .atomic)
        try? manifestData.write(to: Self.hostOutDir.appendingPathComponent("manifest.json"), options: .atomic)
    }

    /// D-129 Gate P (anti-mannequin single-pose gate): renders the Blender 4.2.5 LTS south-idle
    /// candidate inside the real `704 × 326` `GameScene` / `WorldRenderer` / `HUDRenderer` at native,
    /// `50%` (`352 × 163`), and grayscale without mutating the shipping Player asset bundle (BP-006).
    @Test func exportGatePSouthIdleComparisonPlates() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)

        let bundle = Bundle(for: BenchmarkCaptureTests.self)
        let candidateURL = try #require(
            bundle.url(forResource: "gate-p-player-idle-s-01@4x", withExtension: "png", subdirectory: "BenchmarkAssets")
                ?? bundle.url(forResource: "gate-p-player-idle-s-01@4x", withExtension: "png"),
            "Missing Gate P candidate PNG in test bundle"
        )
        let candidateImage = try #require(UIImage(contentsOfFile: candidateURL.path))
        let candidateTex = SKTexture(image: candidateImage)
        candidateTex.filteringMode = .linear
        candidateTex.usesMipmaps = true

        let session = GameSession(simulation: try Simulation.make(seed: 1))
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for _ in 0..<95 {
            steer(session, toward: CGPoint(x: 470, y: 360))
            session.step()
            if session.snapshot.player.x >= 440 { break }
        }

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

        let digestBefore = session.simulation.state.digest()
        let playerSprite = try #require(scene.childNode(withName: "//sprite-player") as? SKSpriteNode)
        playerSprite.removeAllActions()
        playerSprite.texture = candidateTex

        let camera = try #require(scene.camera)
        let halfW = viewport.width * camera.xScale / 2
        let halfH = viewport.height * camera.yScale / 2
        let crop = CGRect(x: camera.position.x - halfW, y: camera.position.y - halfH, width: halfW * 2, height: halfH * 2)
        let tex = try #require(view.texture(from: scene, crop: crop))
        let nativeImage = UIImage(cgImage: tex.cgImage())

        var files: [String] = []
        try writePNG(nativeImage, filename: "gate-p-south-idle-native-704x326.png", into: &files)
        try writePNG(scaled(nativeImage, size: CGSize(width: 352, height: 163)), filename: "gate-p-south-idle-half-352x163.png", into: &files)
        try writePNG(grayscale(nativeImage), filename: "gate-p-south-idle-grayscale-704x326.png", into: &files)
        #expect(session.simulation.state.digest() == digestBefore)
    }

    /// D-129 Slices 5–7 (BP-006 staged candidate family review): renders representative East stride,
    /// North idle, West idle, and South extraction frames inside the real `704 × 326` `GameScene`
    /// without mutating shipping `RuntimeAssets/` or `player.spriteatlas` until owner sign-off.
    @Test func exportPlayerFamilyFourFacingComparisonPlates() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)

        let bundle = Bundle(for: BenchmarkCaptureTests.self)
        let cases: [(resource: String, filename: String)] = [
            ("candidate-player-move-e-01@4x", "family-facing-e-stride-native-704x326.png"),
            ("candidate-player-idle-n-01@4x", "family-facing-n-idle-native-704x326.png"),
            ("candidate-player-idle-w-01@4x", "family-facing-w-idle-native-704x326.png"),
            ("candidate-player-extraction-s-04@4x", "family-extraction-s-native-704x326.png"),
        ]

        let session = GameSession(simulation: try Simulation.make(seed: 1))
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for _ in 0..<95 {
            steer(session, toward: CGPoint(x: 470, y: 360))
            session.step()
            if session.snapshot.player.x >= 440 { break }
        }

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

        let digestBefore = session.simulation.state.digest()
        let playerSprite = try #require(scene.childNode(withName: "//sprite-player") as? SKSpriteNode)
        let camera = try #require(scene.camera)
        let halfW = viewport.width * camera.xScale / 2
        let halfH = viewport.height * camera.yScale / 2
        let crop = CGRect(x: camera.position.x - halfW, y: camera.position.y - halfH, width: halfW * 2, height: halfH * 2)

        var files: [String] = []
        for entry in cases {
            let url = try #require(
                bundle.url(forResource: entry.resource, withExtension: "png", subdirectory: "BenchmarkAssets")
                    ?? bundle.url(forResource: entry.resource, withExtension: "png"),
                "Missing staged candidate PNG \(entry.resource) in test bundle"
            )
            let img = try #require(UIImage(contentsOfFile: url.path))
            let tex = SKTexture(image: img)
            tex.filteringMode = .linear
            tex.usesMipmaps = true
            playerSprite.removeAllActions()
            playerSprite.texture = tex
            let plateTex = try #require(view.texture(from: scene, crop: crop))
            try writePNG(UIImage(cgImage: plateTex.cgImage()), filename: entry.filename, into: &files)
        }
        #expect(files.count == cases.count)
        #expect(session.simulation.state.digest() == digestBefore)
    }

    /// D-130 (BP-006 staged Municipal Camera family review): renders all 4 persistent damage tiers
    /// (`OPERATIONAL`, `DAMAGED`, `CRITICAL`, `DESTROYED`) on the visible street-corner Camera inside
    /// the real `704 × 326` `GameScene` alongside the adopted D-129 Player without mutating shipping assets.
    @Test func exportCameraFamilyFourTierComparisonPlates() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)

        let bundle = Bundle(for: BenchmarkCaptureTests.self)
        let cases: [(resource: String, filename: String)] = [
            ("candidate-camera-operational@4x", "camera-tier-01-operational-704x326.png"),
            ("candidate-camera-damaged@4x", "camera-tier-02-damaged-704x326.png"),
            ("candidate-camera-critical@4x", "camera-tier-03-critical-704x326.png"),
            ("candidate-camera-destroyed@4x", "camera-tier-04-destroyed-704x326.png"),
        ]

        let session = GameSession(simulation: try Simulation.make(seed: 1))
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for _ in 0..<110 {
            steer(session, toward: CGPoint(x: 520, y: 390))
            session.step()
            if session.snapshot.player.x >= 490 { break }
        }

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

        let digestBefore = session.simulation.state.digest()
        var camSprites: [SKSpriteNode] = []
        scene.enumerateChildNodes(withName: "//sprite-camera-*") { node, _ in
            if let sp = node as? SKSpriteNode { camSprites.append(sp) }
        }
        #expect(!camSprites.isEmpty, "Expected visible Municipal Camera sprites in GameScene")

        let camera = try #require(scene.camera)
        let halfW = viewport.width * camera.xScale / 2
        let halfH = viewport.height * camera.yScale / 2
        let crop = CGRect(x: camera.position.x - halfW, y: camera.position.y - halfH, width: halfW * 2, height: halfH * 2)

        var files: [String] = []
        for entry in cases {
            let url = try #require(
                bundle.url(forResource: entry.resource, withExtension: "png", subdirectory: "BenchmarkAssets")
                    ?? bundle.url(forResource: entry.resource, withExtension: "png"),
                "Missing staged Camera PNG \(entry.resource) in test bundle"
            )
            let img = try #require(UIImage(contentsOfFile: url.path))
            let tex = SKTexture(image: img)
            tex.filteringMode = .linear
            tex.usesMipmaps = true
            for sp in camSprites {
                sp.removeAllActions()
                sp.texture = tex
            }
            let plateTex = try #require(view.texture(from: scene, crop: crop))
            try writePNG(UIImage(cgImage: plateTex.cgImage()), filename: entry.filename, into: &files)
        }
        #expect(files.count == cases.count)
        #expect(session.simulation.state.digest() == digestBefore)
    }

    private func renderAndExportSuite(
        prefix: String,
        session: GameSession,
        includeOverlay: Bool,
        includeDeuteranopia: Bool
    ) throws -> [String: Any] {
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

        let digestBefore = session.simulation.state.digest()
        // Anti-regression guard: all 14 permanent 2.5D building/solid sprites loaded from `@4x` SKTextureAtlas
        // must counter-rotate upright (`-45°`), never flatten onto the rotated ground plane.
        var uprightBuildingSolids = 0
        scene.enumerateChildNodes(withName: "//environment-upright-env_solid_*") { node, _ in
            if abs(node.zRotation - (-WorldProjection.groundRotationRadians)) < 0.001 {
                uprightBuildingSolids += 1
            }
        }
        #expect(uprightBuildingSolids == 14, "Expected all 14 permanent 2.5D building solids upright in \(prefix), got \(uprightBuildingSolids)")
        let camera = try #require(scene.camera)
        let halfW = viewport.width * camera.xScale / 2
        let halfH = viewport.height * camera.yScale / 2
        let crop = CGRect(
            x: camera.position.x - halfW,
            y: camera.position.y - halfH,
            width: halfW * 2,
            height: halfH * 2
        )
        let tex = try #require(view.texture(from: scene, crop: crop))
        let cg = tex.cgImage()
        let nativeImage = UIImage(cgImage: cg)
        #expect(cg.width >= 704 && cg.height >= 326)

        var files: [String] = []
        try writePNG(nativeImage, filename: "\(prefix)-native-704x326.png", into: &files)
        try writePNG(scaled(nativeImage, size: CGSize(width: 352, height: 163)), filename: "\(prefix)-half-352x163.png", into: &files)
        try writePNG(grayscale(nativeImage), filename: "\(prefix)-grayscale-704x326.png", into: &files)

        if includeDeuteranopia {
            try writePNG(deuteranopia(nativeImage), filename: "\(prefix)-deuteranopia-704x326.png", into: &files)
        }

        if includeOverlay {
            let overlay = makeProjectedGeometryOverlay(snapshot: session.snapshot)
            scene.addChild(overlay)
            defer { overlay.removeFromParent() }
            let overlayTex = try #require(view.texture(from: scene, crop: crop))
            try writePNG(UIImage(cgImage: overlayTex.cgImage()), filename: "\(prefix)-geometry-overlay-704x326.png", into: &files)
        }

        #expect(session.simulation.state.digest() == digestBefore)
        let snap = session.snapshot
        return [
            "prefix": prefix,
            "tick": snap.tick,
            "digest": digestBefore,
            "logicalViewport": "704x326",
            "backingPixels": "\(cg.width)x\(cg.height)",
            "scaleFactor": view.contentScaleFactor,
            "enemiesVisible": snap.enemies.count,
            "minesVisible": snap.mines.count,
            "projectilesVisible": snap.projectiles.count,
            "files": files
        ]
    }

    private func exportViewportPlate(
        name: String,
        size: CGSize,
        handedness: Handedness,
        session: GameSession
    ) throws -> [String: Any] {
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.isPaused = true
        let scene = GameScene(size: size, session: session)
        var settings = PresentationSettings.defaults
        settings.handedness = handedness
        settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        scene.apply(settings: settings)
        view.presentScene(scene)
        defer { view.presentScene(nil) }
        scene.skipIntroIfRunning()

        let camera = try #require(scene.camera)
        let halfW = size.width * camera.xScale / 2
        let halfH = size.height * camera.yScale / 2
        let crop = CGRect(x: camera.position.x - halfW, y: camera.position.y - halfH, width: halfW * 2, height: halfH * 2)
        let tex = try #require(view.texture(from: scene, crop: crop))
        let image = UIImage(cgImage: tex.cgImage())
        var files: [String] = []
        try writePNG(image, filename: "\(name).png", into: &files)
        return [
            "prefix": name,
            "logicalViewport": "\(Int(size.width))x\(Int(size.height))",
            "handedness": handedness.rawValue,
            "files": files
        ]
    }

    private func makeProjectedGeometryOverlay(snapshot: PresentationSnapshot) -> SKNode {
        let root = SKNode()
        root.zPosition = 950
        for solid in snapshot.solids {
            let corners = [
                CGPoint(x: CGFloat(solid.center.x - solid.halfSize.x), y: CGFloat(solid.center.y - solid.halfSize.y)),
                CGPoint(x: CGFloat(solid.center.x + solid.halfSize.x), y: CGFloat(solid.center.y - solid.halfSize.y)),
                CGPoint(x: CGFloat(solid.center.x + solid.halfSize.x), y: CGFloat(solid.center.y + solid.halfSize.y)),
                CGPoint(x: CGFloat(solid.center.x - solid.halfSize.x), y: CGFloat(solid.center.y + solid.halfSize.y))
            ].map(WorldProjection.toScreen)
            let path = CGMutablePath()
            path.move(to: corners[0])
            for c in corners.dropFirst() { path.addLine(to: c) }
            path.closeSubpath()
            let shape = SKShapeNode(path: path)
            shape.strokeColor = UIColor(red: 1.0, green: 0.15, blue: 0.85, alpha: 0.92)
            shape.fillColor = .clear
            shape.lineWidth = 1.5
            root.addChild(shape)
        }
        let playerScreen = WorldProjection.toScreen(CGPoint(x: snapshot.player.exactX, y: snapshot.player.exactY))
        let marker = SKShapeNode(circleOfRadius: 6)
        marker.position = playerScreen
        marker.strokeColor = .cyan
        marker.fillColor = .clear
        marker.lineWidth = 1.5
        root.addChild(marker)
        return root
    }

    private func scaled(_ image: UIImage, size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private func grayscale(_ image: UIImage) -> UIImage {
        guard let input = CIImage(image: image),
              let filter = CIFilter(name: "CIColorControls") else { return image }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(0, forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage,
              let cg = CIContext(options: nil).createCGImage(output, from: output.extent) else { return image }
        return UIImage(cgImage: cg)
    }

    private func deuteranopia(_ image: UIImage) -> UIImage {
        guard let input = CIImage(image: image),
              let filter = CIFilter(name: "CIColorMatrix") else { return image }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: 0.625, y: 0.375, z: 0.0, w: 0.0), forKey: "inputRVector")
        filter.setValue(CIVector(x: 0.700, y: 0.300, z: 0.0, w: 0.0), forKey: "inputGVector")
        filter.setValue(CIVector(x: 0.0, y: 0.300, z: 0.700, w: 0.0), forKey: "inputBVector")
        filter.setValue(CIVector(x: 0.0, y: 0.0, z: 0.0, w: 1.0), forKey: "inputAVector")
        guard let output = filter.outputImage,
              let cg = CIContext(options: nil).createCGImage(output, from: output.extent) else { return image }
        return UIImage(cgImage: cg)
    }

    private func writePNG(_ image: UIImage, filename: String, into list: inout [String]) throws {
        let data = try #require(image.pngData())
        let url = Self.outDir.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        try? data.write(to: Self.hostOutDir.appendingPathComponent(filename), options: .atomic)
        list.append(filename)
    }
}
