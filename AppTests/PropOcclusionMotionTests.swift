import CoreImage
import SpriteKit
import SurveillanceAutopilot
import UIKit
import XCTest
@testable import SSRuntime
@testable import SurveillanceCore

#if DEBUG
private enum PropMotionEvidenceError: Error, Sendable {
    case invalid(String)
}

/// Serializes PNG encoding, downscaling, grayscale conversion, exact-restoration
/// checks, and atomic writes off the live SpriteKit display-loop callback (#292).
/// Reuses a single `CIContext` and encodes each full-resolution image once while
/// preserving every fail-closed byte-equality assertion and output file verbatim.
private final class PropMotionCaptureWriter: @unchecked Sendable {
    private let output: URL
    private let queue = DispatchQueue(label: "com.zer0state.ss.prop-motion-capture", qos: .userInitiated)
    private let inflight = DispatchSemaphore(value: 16)
    private let lock = NSLock()
    private var recordedError: Error?
    private lazy var ciContext = CIContext()

    init(output: URL) {
        self.output = output
    }

    private func hasError() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return recordedError != nil
    }

    private func record(_ error: Error) {
        lock.lock()
        if recordedError == nil { recordedError = error }
        lock.unlock()
    }

    func enqueueDisplay(_ image: CGImage, filename: String) {
        inflight.wait()
        queue.async { [self] in
            defer { inflight.signal() }
            guard !hasError() else { return }
            do {
                let half = try halfScale(image)
                guard let png = UIImage(cgImage: half).pngData() else {
                    throw PropMotionEvidenceError.invalid("Could not encode displayed candidate PNG")
                }
                try png.write(to: output.appendingPathComponent(filename), options: .atomic)
            } catch {
                record(error)
            }
        }
    }

    func enqueueTriple(
        control: CGImage,
        candidate: CGImage,
        restored: CGImage,
        base: String,
        expectClearMatch: Bool
    ) -> [String: [String: String]] {
        let names: [String: [String: String]] = [
            "control": fileMap(base: base + "-control"),
            "candidate": fileMap(base: base + "-candidate"),
            "restored": fileMap(base: base + "-restored")
        ]
        inflight.wait()
        queue.async { [self] in
            defer { inflight.signal() }
            guard !hasError() else { return }
            do {
                guard let controlPNG = UIImage(cgImage: control).pngData(),
                      let candidatePNG = UIImage(cgImage: candidate).pngData(),
                      let restoredPNG = UIImage(cgImage: restored).pngData() else {
                    throw PropMotionEvidenceError.invalid("Could not encode native comparison PNG")
                }
                guard controlPNG == restoredPNG else {
                    throw PropMotionEvidenceError.invalid("Control pixels did not restore exactly")
                }
                if expectClearMatch {
                    guard controlPNG == candidatePNG else {
                        throw PropMotionEvidenceError.invalid("Clear scene retained candidate opacity")
                    }
                }
                try saveVariant(image: control, nativePNG: controlPNG, base: base + "-control")
                try saveVariant(image: candidate, nativePNG: candidatePNG, base: base + "-candidate")
                try saveVariant(image: restored, nativePNG: restoredPNG, base: base + "-restored")
            } catch {
                record(error)
            }
        }
        return names
    }

    func finish() throws {
        queue.sync {}
        lock.lock()
        let error = recordedError
        lock.unlock()
        if let error { throw error }
    }

    private func fileMap(base: String) -> [String: String] {
        [
            "native": "\(base)-native.png",
            "half": "\(base)-half.png",
            "grayscale": "\(base)-grayscale.png"
        ]
    }

    private func halfScale(_ image: CGImage) throws -> CGImage {
        let width = 352
        let height = 163
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            throw PropMotionEvidenceError.invalid("Could not allocate half-scale CGContext")
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else {
            throw PropMotionEvidenceError.invalid("Could not render half-scale CGImage")
        }
        return scaled
    }

    private func saveVariant(image: CGImage, nativePNG: Data, base: String) throws {
        let half = try halfScale(image)
        guard let halfPNG = UIImage(cgImage: half).pngData() else {
            throw PropMotionEvidenceError.invalid("Could not encode half-scale PNG")
        }
        let input = CIImage(cgImage: image)
        let filtered = input.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        guard let grayCG = ciContext.createCGImage(filtered, from: input.extent),
              let grayPNG = UIImage(cgImage: grayCG).pngData() else {
            throw PropMotionEvidenceError.invalid("Could not encode grayscale PNG")
        }
        for (variant, data) in [("native", nativePNG), ("half", halfPNG), ("grayscale", grayPNG)] {
            try data.write(to: output.appendingPathComponent("\(base)-\(variant).png"), options: .atomic)
        }
    }
}

/// BP-009 live display-loop comparison, not production occlusion admission.
/// Uses the real GameScene, touch controller, action playback, camera and HUD.
/// Release has no benchmarkPlaybackObserver, so this evidence is explicitly Debug-only.
@MainActor
final class PropOcclusionMotionTests: XCTestCase {
    private let viewport = CGSize(width: 704, height: 326)
    private let startDigest = "0da84d57869cf45436ba06cff8656d30c790e94ac67c8daf1e946c7935136bfe"
    private var output: URL {
#if targetEnvironment(simulator)
        // Use the same host export root as WholeScenePlateExportTests. XCTest
        // can run in a cloned simulator whose temporary container is not the
        // one queried by CI after testing (#281). Required writes fail closed.
        URL(fileURLWithPath: "/tmp/ss-whole-scene-plates/prop-motion-debug", isDirectory: true)
#else
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ss-whole-scene-plates/prop-motion-debug", isDirectory: true)
#endif
    }

    private typealias EvidenceError = PropMotionEvidenceError

    private func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw EvidenceError.invalid(message) }
    }

    private func legalSession() throws -> GameSession {
        let session = GameSession(simulation: try Simulation.make(seed: 1))
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        var pilot = ProbePilot(profile: .competent, arena: session.simulation.state.arena)
        for _ in 0..<1_500 {
            if session.snapshot.upgradePending {
                session.pendingUpgradeChoice = UpgradeID.ricochetPulse.selectionIndex
                session.moveX = 0
                session.moveY = 0
                session.dodgePressed = false
            } else {
                let command = pilot.command(session.snapshot)
                session.moveX = command.moveX
                session.moveY = command.moveY
                session.dodgePressed = command.dodge
            }
            session.step()
        }
        try require(session.snapshot.tick == 1_500, "Legal prefix did not reach tick1500")
        try require(session.simulation.state.digest() == startDigest, "Legal prefix changed")
        try require(!session.scenarioSeeded, "Legal prefix must use ordinary commands")
        return session
    }

    func testLivePropEntryExitReversalAndRestoration() async throws {
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let manifestURL = output.appendingPathComponent("manifest.json")
        if FileManager.default.fileExists(atPath: manifestURL.path) {
            try FileManager.default.removeItem(at: manifestURL)
        }
        let prefix = try legalSession()
        var runs: [[String: Any]] = []
        for speed in [1.0, 0.5] {
            for reducedMotion in [false, true] {
                runs.append(try await captureRun(start: prefix.simulation, prefix: prefix.commandLog,
                                                 speed: speed, reducedMotion: reducedMotion))
            }
        }
        let manifest: [String: Any] = [
            "schemaVersion": "prop-occlusion-motion-001",
            "status": "COMPARISON_ONLY_NOT_ADOPTED", "configuration": "Debug",
            "specificationCommit": ContractVersions.specificationCommit,
            "scope": "Every live post-action callback at 50% scale plus sampled native/grayscale controls. No physical-device performance or general occlusion acceptance.",
            "untested": ["multiple overlapping occluders", "scene edges", "building transitions", "corner traversal", "restart and removal lifecycle"],
            "runs": runs
        ]
        try writeJSON(manifest, to: manifestURL)
    }

    private func captureRun(start: Simulation, prefix: [PlayerCommand], speed: Double,
                            reducedMotion: Bool) async throws -> [String: Any] {
        let id = "speed-\(speed == 1 ? "full" : "half")-\(reducedMotion ? "reduced" : "normal")"
        let session = GameSession(simulation: start)
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        let window = UIWindow(frame: CGRect(origin: .zero, size: viewport))
        let controller = UIViewController()
        let view = SKView(frame: window.bounds)
        controller.view = view
        window.rootViewController = controller
        window.makeKeyAndVisible()
        let scene = GameScene(size: viewport, session: session)
        defer {
            scene.benchmarkPlaybackObserver = nil
            view.isPaused = true
            view.presentScene(nil)
            window.isHidden = true
        }
        var settings = PresentationSettings.defaults
        settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        settings.vfx.reducedMotion = reducedMotion
        scene.apply(settings: settings)
        view.isPaused = true
        view.presentScene(scene)
        scene.skipIntroIfRunning()
        let layout = try XCTUnwrap(scene.controlLayout)
        final class Finger {}
        let finger = Finger()
        let token = TouchController.TouchToken(id: ObjectIdentifier(finger))
        defer { scene.endTouch(token: token) }
        _ = scene.beginTouch(token: token, atPoints: layout.stickCentre)
        func steer(_ direction: Double) {
            // Invert the existing stick dead-zone and -45 degree rotation, not projection scale.
            let magnitude = direction == 0 ? 0 : 0.15 + 0.85 * speed
            let offset = CGFloat(direction * magnitude / sqrt(2)) * layout.stickRadius
            scene.moveTouch(token: token, toPoints: CGPoint(x: layout.stickCentre.x + offset,
                                                           y: layout.stickCentre.y - offset))
        }
        var originals: [String: (SKSpriteNode, CGFloat)] = [:]
        scene.enumerateChildNodes(withName: "//environment-upright-*") { node, _ in
            if let sprite = node as? SKSpriteNode, let name = sprite.name, name.contains("env_prop_") {
                // OD-2: shipping WorldRenderer already fades foreground occluding props to 0.35;
                // retain 1.0 as the opaque control baseline for comparison evidence.
                originals[name] = (sprite, 1.0)
            }
        }
        defer { for (_, pair) in originals { pair.0.alpha = pair.1 } }
        try require(originals["environment-upright-9-env_prop_parklet"] != nil, "Missing parklet")
        let completed = expectation(description: "\(id) live entry, reversal and clearance")
        let writer = PropMotionCaptureWriter(output: output)
        var records: [[String: Any]] = []
        var phase = "retreat"
        var phaseStart = start.state.tick
        var previousPhase = ""
        var previousSelection: [String] = []
        var captureCount = 0
        var lastCaptureTick = start.state.tick
        var finished = false
        var captureError: Error?
        func finish() {
            guard !finished else { return }
            finished = true
            steer(0)
            view.isPaused = true
            completed.fulfill()
        }
        scene.benchmarkPlaybackObserver = { [self] time, snapshot, _, observed, _ in
            guard !finished else { return }
            do {
                try require(snapshot.outcome == .playing && !snapshot.upgradePending,
                            "Route ended or reached an upgrade gate before coverage")
                try require(snapshot.tick <= start.state.tick + 900, "Motion route exceeded bounded tick budget")
                let x = snapshot.player.exactX
                switch phase {
                case "retreat" where x <= 780:
                    phase = "front-hold"
                    phaseStart = snapshot.tick
                case "front-hold" where snapshot.tick >= phaseStart + 20:
                    phase = "advance"
                case "advance" where x >= 925:
                    phase = "rear-hold"
                    phaseStart = snapshot.tick
                case "rear-hold" where snapshot.tick >= phaseStart + 20:
                    phase = "exit"
                case "exit" where x <= 780:
                    phase = "done"
                default: break
                }
                // Keep scene access directly in the synchronous post-action callback.
                // Xcode 16.4 diagnoses nested inferred-isolation closures here.
                guard let player = scene.childNode(withName: "//sprite-player") as? SKSpriteNode else {
                    throw EvidenceError.invalid("Missing Player sprite")
                }
                let playerBounds = bounds(player, in: scene)
                let playerDepth = depth(player)
                let names = originals.keys.sorted()
                var selected: [String] = []
                for name in names {
                    guard let sprite = originals[name]?.0 else { continue }
                    let canvas = bounds(sprite, in: scene)
                    let overlaps = canvas.minX < playerBounds.maxX && playerBounds.minX < canvas.maxX
                        && canvas.minY < playerBounds.maxY && playerBounds.minY < canvas.maxY
                    if depth(sprite) > playerDepth && overlaps { selected.append(name) }
                }
                let shouldCapture = records.isEmpty || phase != previousPhase || selected != previousSelection
                    || snapshot.tick >= lastCaptureTick + 45
                let before = shouldCapture ? session.simulation.state.digest() : nil
                let previousAlphas = names.map { originals[$0]!.0.alpha }
                for name in names { originals[name]!.0.alpha = originals[name]!.1 }
                let restoredAlphas = Dictionary(uniqueKeysWithValues: names.map { ($0, Double(originals[$0]!.0.alpha)) })
                var capture: [String: Any]?
                var control: CGImage?
                guard let camera = scene.camera else {
                    throw EvidenceError.invalid("Missing scene camera")
                }
                let crop = CGRect(x: camera.position.x - viewport.width * camera.xScale / 2,
                                  y: camera.position.y - viewport.height * camera.yScale / 2,
                                  width: viewport.width * camera.xScale, height: viewport.height * camera.yScale)
                if shouldCapture {
                    try require(captureCount < 50, "Capture budget exceeded, refusing incomplete success")
                    control = try cgImage(view: view, scene: scene, crop: crop)
                }
                // Keep the previous candidate state across callbacks, then recompute every sprite.
                // A node leaving the selection must regain its original opacity on this callback.
                for (name, alpha) in zip(names, previousAlphas) { originals[name]!.0.alpha = alpha }
                for name in names {
                    originals[name]!.0.alpha = selected.contains(name) ? 0.35 : originals[name]!.1
                }
                var props: [[String: Any]] = []
                for name in names {
                    let (sprite, original) = originals[name]!
                    props.append(["name": name, "sceneCanvas": rect(bounds(sprite, in: scene)),
                                  "effectiveDepth": Double(depth(sprite)), "originalAlpha": Double(original),
                                  "candidateAlpha": Double(sprite.alpha), "restoredAlpha": restoredAlphas[name]!])
                }
                let candidate = try cgImage(view: view, scene: scene, crop: crop)
                let displayFile = "\(id)-display-\(String(format: "%04d", records.count)).png"
                writer.enqueueDisplay(candidate, filename: displayFile)
                if let control {
                    for name in names { originals[name]!.0.alpha = originals[name]!.1 }
                    let restored = try cgImage(view: view, scene: scene, crop: crop)
                    let base = "\(id)-\(String(format: "%03d", captureCount))-tick-\(snapshot.tick)"
                    capture = writer.enqueueTriple(
                        control: control,
                        candidate: candidate,
                        restored: restored,
                        base: base,
                        expectClearMatch: selected.isEmpty
                    )
                    captureCount += 1
                    lastCaptureTick = snapshot.tick
                    for name in names {
                        originals[name]!.0.alpha = selected.contains(name) ? 0.35 : originals[name]!.1
                    }
                    try require(session.simulation.state.digest() == before, "Capture changed authoritative state")
                }
                var row: [String: Any] = [
                    "index": records.count, "displayTime": time, "tick": snapshot.tick, "phase": phase,
                    "playerWorld": [snapshot.player.exactX, snapshot.player.exactY],
                    "playerSceneCanvas": rect(playerBounds), "playerEffectiveDepth": Double(playerDepth),
                    "framePath": try XCTUnwrap(observed.deliveredPath),
                    "clip": try XCTUnwrap(observed.clipToken), "displayFile": displayFile,
                    "selected": selected, "props": props,
                    "camera": [Double(scene.camera!.position.x), Double(scene.camera!.position.y)]
                ]
                if let capture, let before {
                    row["capture"] = capture
                    row["captureDigestBefore"] = before
                    row["captureDigestAfter"] = session.simulation.state.digest()
                }
                records.append(row)
                previousPhase = phase
                previousSelection = selected
                switch phase {
                case "retreat", "exit": steer(-1)
                case "advance": steer(1)
                default: steer(0)
                }
                if phase == "done" { finish() }
            } catch {
                captureError = error
                finish()
            }
        }
        steer(-1)
        view.isPaused = false
        await fulfillment(of: [completed], timeout: 180)
        view.isPaused = true
        scene.benchmarkPlaybackObserver = nil
        do {
            try writer.finish()
        } catch {
            if captureError == nil { captureError = error }
        }
        try writeJSON(["status": "UNVALIDATED_OBSERVATIONS", "id": id, "records": records],
                      to: output.appendingPathComponent(id + "-observations.json"))
        if let captureError {
            try? writeJSON(["status": "FAILED_NOT_ACCEPTANCE_EVIDENCE", "id": id,
                            "error": String(describing: captureError), "phase": phase,
                            "tick": session.snapshot.tick, "records": records],
                           to: output.appendingPathComponent(id + "-failure.json"))
            throw captureError
        }
        if !finished || phase != "done" {
            try? writeJSON(["status": "FAILED_NOT_ACCEPTANCE_EVIDENCE", "id": id,
                            "error": "Display-loop timeout", "phase": phase,
                            "tick": session.snapshot.tick, "records": records],
                           to: output.appendingPathComponent(id + "-failure.json"))
        }
        try require(finished && phase == "done", "Live display loop did not complete route")
        try require(records.count > 30, "Insufficient observed display callbacks")
        let phases = Set(records.compactMap { $0["phase"] as? String })
        try require(phases == Set(["retreat", "front-hold", "advance", "rear-hold", "exit", "done"]),
                    "Missing a required live phase")
        let selections = records.map { ($0["selected"] as? [String] ?? []).contains("environment-upright-9-env_prop_parklet") }
        var changes: [Bool] = []
        for selected in selections where changes.last != selected { changes.append(selected) }
        try require(changes == [true, false, true, false], "Parklet overlap-clear-overlap-clear was not observed")
        if !reducedMotion {
            let moving = records.filter { ($0["clip"] as? String)?.hasPrefix("player_move") == true }
            try require(Set(moving.compactMap { $0["framePath"] as? String }).count > 1,
                        "Normal-motion action playback must expose more than one delivered frame")
        }
        let expectedAxis = Int((speed * Double(PlayerCommand.axisMaximum)).rounded())
        for command in session.commandLog {
            try require(!command.dodgePressed && command.upgradeChoiceIndex == nil && abs(Int(command.moveY)) <= 1,
                        "Continuation must remain a straight-axis ordinary movement/hold comparison")
            if command.moveX != 0 {
                try require(abs(abs(Int(command.moveX)) - expectedAxis) <= 1,
                            "Actual touch command magnitude disagrees with the declared speed")
            }
        }
        let final = session.simulation.state
        var replay = start
        for command in session.commandLog { _ = replay.step(command: command) }
        try require(replay.state.digest() == final.digest(), "Actual touch commands failed deterministic continuation replay")
        let ghost = GhostRecord(identity: final.identity, seed: final.seed, ticks: final.tick,
                                digest: final.digest(), commands: prefix + session.commandLog)
        let replayFile = id + "-commands.json"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(ghost).write(to: output.appendingPathComponent(replayFile), options: .atomic)
        return ["id": id, "speed": speed, "reducedMotion": reducedMotion, "startTick": start.state.tick,
                "startDigest": startDigest, "endTick": final.tick, "endDigest": final.digest(),
                "replayDigest": replay.state.digest(), "completed": true, "records": records,
                "replayFile": replayFile]
    }

    private func bounds(_ sprite: SKSpriteNode, in scene: SKScene) -> CGRect {
        let x = -sprite.size.width * sprite.anchorPoint.x
        let y = -sprite.size.height * sprite.anchorPoint.y
        let points = [CGPoint(x: x, y: y), CGPoint(x: x + sprite.size.width, y: y),
                      CGPoint(x: x, y: y + sprite.size.height),
                      CGPoint(x: x + sprite.size.width, y: y + sprite.size.height)]
            .map { scene.convert($0, from: sprite) }
        let xs = points.map(\.x), ys = points.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    private func depth(_ node: SKNode) -> CGFloat {
        var value: CGFloat = 0
        var current: SKNode? = node
        while let node = current {
            value += node.zPosition
            current = node.parent
        }
        return value
    }

    private func rect(_ value: CGRect) -> [String: Double] {
        ["x": Double(value.minX), "y": Double(value.minY), "width": Double(value.width), "height": Double(value.height)]
    }

    private func cgImage(view: SKView, scene: SKScene, crop: CGRect) throws -> CGImage {
        let texture = try XCTUnwrap(view.texture(from: scene, crop: crop))
        return texture.cgImage()
    }

    private func writeJSON(_ value: [String: Any], to url: URL) throws {
        try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys])
            .write(to: url, options: .atomic)
    }
}
#endif
