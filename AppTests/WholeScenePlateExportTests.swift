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
            session.moveX = Int16((dx / dist * Double(PlayerCommand.axisMaximum)).rounded())
            session.moveY = Int16((dy / dist * Double(PlayerCommand.axisMaximum)).rounded())
        }
        session.dodgePressed = dodge
    }

    private enum CaptureSetupError: Error {
        case notReady(name: String, tick: UInt64)
        case actorOutsideViewport
    }

    /// Throw before rendering or writing a success manifest. A bounded loop is not proof of readiness.
    private func requireSetup(_ ready: Bool, name: String, session: GameSession) throws {
        guard ready else { throw CaptureSetupError.notReady(name: name, tick: session.snapshot.tick) }
    }

    private struct RouteRequirementError: Error, CustomStringConvertible {
        let description: String
    }

    /// Plain-Swift requirement checks for the legal-route export. The Release toolchain
    /// (Swift 6.1.2) crashes type-checking `#require` expansions in that function.
    private func demand(_ condition: Bool, _ message: String) throws {
        guard condition else { throw RouteRequirementError(description: message) }
    }

    private func unwrapRequired<T>(_ value: T?, _ name: String) throws -> T {
        guard let value else { throw RouteRequirementError(description: "missing required value: \(name)") }
        return value
    }

    private func legalEncounterReady(_ session: GameSession) -> Bool {
        let snap = session.snapshot
        guard let encounter = session.simulation.state.encounters["M-A"] else { return false }
        return encounter.activated && !encounter.completed
            && snap.player.exactX >= 860
            && snap.enemies.filter { !$0.unaware }.count >= 3
            && snap.projectiles.contains { !$0.hostile }
    }

    private func denseEncounterReady(_ session: GameSession) -> Bool {
        let snap = session.snapshot
        guard let encounter = session.simulation.state.encounters["M-C"] else { return false }
        return encounter.activated && !encounter.completed && snap.detection == .lockdown
            && snap.enemies.count >= 5 && !snap.mines.isEmpty
            && (!snap.telegraphs.isEmpty || !snap.projectiles.isEmpty)
    }

    @Test func steerUsesFullCommandAxisAndStopsAtTarget() throws {
        let session = GameSession(simulation: try Simulation.make(seed: 1))
        let p = session.snapshot.player
        steer(session, toward: CGPoint(x: p.exactX + 100, y: p.exactY))
        #expect(session.moveX == PlayerCommand.axisMaximum)
        #expect(session.moveY == 0)
        steer(session, toward: CGPoint(x: p.exactX - 100, y: p.exactY))
        #expect(session.moveX == -PlayerCommand.axisMaximum)
        steer(session, toward: CGPoint(x: p.exactX + 100, y: p.exactY + 100))
        let magnitude = hypot(Double(session.moveX), Double(session.moveY))
        #expect(abs(magnitude - Double(PlayerCommand.axisMaximum)) < 1)
        steer(session, toward: CGPoint(x: p.exactX, y: p.exactY))
        #expect(session.moveX == 0 && session.moveY == 0)
        #expect(!session.dodgePressed)
    }

    @Test func unpreparedCapturesFailClosed() throws {
        let session = GameSession(simulation: try Simulation.make(seed: 1))
        let readiness = [session.snapshot.player.x >= 460, legalEncounterReady(session), denseEncounterReady(session)]
        for ready in readiness {
            #expect(!ready)
            #expect(throws: CaptureSetupError.self) {
                try requireSetup(ready, name: "unprepared regression", session: session)
            }
        }
        try requireSetup(true, name: "positive gate regression", session: session)
    }

    /// D-128 / #290: ordinary-command route evidence, never staged success or owner acceptance.
    /// Missing milestones remain explicit, even when the run itself terminates successfully.
    @Test func exportLegalRouteMilestones() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        let required = ["tutorial", "combat", "dense-encounter", "camera-field", "camera-destruction",
                        "network-blackout", "enemy-attack", "vendor-mine", "elite-pursuit",
                        "authority-court", "boss-combat", "extraction", "success", "failure"]
        var runs: [[String: Any]] = []
        var allCaptured = Set<String>()
        for profile in [ProbePilot.Profile.competent, .loud, .firstRun] {
            // Existing DeviceSittingQA daily first-run fixture reaches both blackout
            // and genuine failure. Seed 1 succeeds even for the first-run pilot.
            let seed: UInt64 = profile.name == "firstRun" ? 9_972_847_794_717_746_389 : 1
            let session = GameSession(simulation: try Simulation.make(seed: seed))
            session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
            var pilot = ProbePilot(profile: profile, arena: session.simulation.state.arena)
            // Match PacingProbe's actual profile driver, including its perception
            // history and pilot advancement during the upgrade-choice tick.
            // Reusing only its daily seed silently turns firstRun into another route.
            var history: [PresentationSnapshot] = []
            var captured = Set<String>()
            var plates: [[String: Any]] = []
            var rejectedViewportCaptures: [String: Int] = [:]
            for _ in 0..<40_000 {
                let before = session.snapshot
                history.append(before)
                if history.count > profile.perceptionDelayTicks + 1 { history.removeFirst() }
                let delayedSnapshot = try unwrapRequired(history.first, "delayedSnapshot")
                let command = pilot.command(delayedSnapshot)
                if before.upgradePending {
                    session.pendingUpgradeChoice = UpgradeID.ricochetPulse.selectionIndex
                    session.moveX = 0
                    session.moveY = 0
                    session.dodgePressed = false
                } else {
                    session.moveX = command.moveX
                    session.moveY = command.moveY
                    session.dodgePressed = command.dodge
                }
                session.step()
                let snap = session.snapshot
                let awareCount = snap.enemies.filter { !$0.unaware }.count
                let predicates: [(String, Bool)] = [
                    ("tutorial", snap.tutorialCopy != nil && !snap.tutorialCopyIsSafetyMessage),
                    ("combat", awareCount >= 3 && snap.projectiles.contains { !$0.hostile }),
                    ("dense-encounter", awareCount >= 5 && snap.objectiveNode == .mobC),
                    ("camera-field", snap.cameras.contains { $0.fieldVisible }),
                    ("camera-destruction", session.lastEvents.contains { $0.type == .cameraDestroyed }),
                    ("network-blackout", snap.networkBlackout),
                    ("enemy-attack", !snap.telegraphs.isEmpty),
                    ("vendor-mine", !snap.mines.isEmpty),
                    ("elite-pursuit", snap.objectiveNode == .improperSearchDaemon
                        && snap.enemies.contains { $0.role == "improperSearchDaemon" && !$0.unaware }),
                    ("authority-court", session.courtReached && snap.boss != nil),
                    ("boss-combat", snap.boss.map { boss in
                        snap.telegraphs.contains { $0.ownerId == boss.id }
                    } ?? false),
                    ("extraction", snap.extractionArmed && snap.extractionRemaining > 0),
                    ("success", snap.outcome == .success),
                    ("failure", snap.outcome == .failure)
                ]
                for (name, ready) in predicates {
                    guard ready, !captured.contains(name) else { continue }
                    try requireSetup(ready && !session.scenarioSeeded, name: name, session: session)
                    let requiresBossInViewport = name == "boss-combat" || name == "authority-court"
                    if requiresBossInViewport && snap.tick % 15 != 0 { continue }
                    var plate: [String: Any]
                    do {
                        plate = try renderAndExportSuite(
                            prefix: "route-\(profile.name)-\(name)", session: session,
                            includeOverlay: false, includeDeuteranopia: true,
                            requiredVisibleNodeName: requiresBossInViewport
                                ? snap.boss.map { "sprite-enemy-\($0.id.raw)" } : nil)
                    } catch CaptureSetupError.actorOutsideViewport {
                        rejectedViewportCaptures[name, default: 0] += 1
                        continue
                    }
                    // V1 compares the original legal-route frame, not a later,
                    // more favorable boss pose. Keep this after existing selection.
                    if profile.name == "competent" && name == "boss-combat" {
                        try demand(snap.tick == 12_795, "V1 evidence must retain the reviewed boss frame")
                    }
                    plate["milestone"] = name
                    plate["objectiveNode"] = snap.objectiveNode.rawValue
                    plate["outcome"] = snap.outcome.rawValue
                    plate["predicateSatisfied"] = true
                    plate["eventTypes"] = session.lastEvents.map { $0.type.rawValue }
                    plate["telegraphOwnerIDs"] = snap.telegraphs.map { String(describing: $0.ownerId) }
                    if let boss = snap.boss { plate["bossID"] = String(describing: boss.id) }
                    plate["visibilityQualification"] = "snapshot predicate only; viewport and animation review required"
                    plates.append(plate)
                    captured.insert(name)
                    allCaptured.insert(name)
                }
                if snap.outcome.isTerminal { break }
            }
            try requireSetup(session.snapshot.outcome.isTerminal && !session.scenarioSeeded,
                             name: "bounded legal route \(profile.name)", session: session)
            if profile.name == "firstRun" {
                // Pin the existing daily failure, not just any terminal outcome.
                try demand(session.snapshot.outcome == .failure, "requirement failed: session.snapshot.outcome == .failure")
                try demand(session.snapshot.tick == 19_681, "requirement failed: session.snapshot.tick == 19_681")
                try demand(captured.contains("failure"), "requirement failed: captured.contains(\"failure\")")
            }
            let digest = session.simulation.state.digest()
            let envelope = ReplayEnvelope(identity: .current, seed: seed,
                                          commands: session.commandLog, expectedFinalDigest: digest)
            let replay = try Simulation.execute(envelope).get()
            try demand(replay.digest == digest, "requirement failed: replay.digest == digest")
            let commands: [[String: Any]] = session.commandLog.map { command in
                var row: [String: Any] = ["tick": command.tick, "moveX": command.moveX,
                                        "moveY": command.moveY, "dodgePressed": command.dodgePressed]
                if let choice = command.upgradeChoiceIndex { row["upgradeChoiceIndex"] = choice }
                return row
            }
            let replayObject: [String: Any] = [
                "schemaVersion": ContractVersions.replaySchema, "rulesetVersion": ContractVersions.ruleset,
                "contentVersion": ContractVersions.content, "arenaVersion": ContractVersions.arena,
                "seed": seed, "commands": commands, "expectedFinalDigest": digest
            ]
            let replayData = try JSONSerialization.data(withJSONObject: replayObject, options: [.sortedKeys])
            let loaded = try ReplayEnvelope.load(json: replayData).get()
            try demand(loaded.commands == session.commandLog, "requirement failed: loaded.commands == session.commandLog")
            let replayFile = "route-\(profile.name)-replay.json"
            try replayData.write(to: Self.outDir.appendingPathComponent(replayFile), options: .atomic)
            let missingMilestones = required.filter { !captured.contains($0) }
            let runRecord: [String: Any] = [
                "profile": profile.name, "seed": seed, "upgrade": "ricochetPulse",
                "tick": session.snapshot.tick, "outcome": session.snapshot.outcome.rawValue,
                "digest": digest, "replayDigest": replay.digest, "replayFile": replayFile,
                "scenarioSeeded": session.scenarioSeeded, "plates": plates,
                "rejectedViewportCaptures": rejectedViewportCaptures,
                "missingMilestones": missingMilestones
            ]
            runs.append(runRecord)
        }
        let missingOverall = required.filter { !allCaptured.contains($0) }
        let manifest: [String: Any] = [
            "schemaVersion": "legal-route-plates-001", "specificationCommit": ContractVersions.specificationCommit,
            "status": "CAPTURED_AWAITING_VISIBILITY_AND_OWNER_REVIEW",
            "scope": "seed 1 competent/loud and pinned daily seed 9972847794717746389 firstRun, Ricochet Pulse; no physical performance or human playability claim",
            "missingMilestones": missingOverall, "runs": runs
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: Self.outDir.appendingPathComponent("legal-route-manifest.json"), options: .atomic)
        // Simulator-container collection is not reliable for every hosted runner.
        // Publish this test's complete packet independently of other tests/order,
        // using the existing host artifact directory and fail-closed byte checks.
        try FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)
        var publishedFiles = ["legal-route-manifest.json"]
        for run in runs {
            let replayFile = try unwrapRequired(run["replayFile"] as? String, "replayFile")
            publishedFiles.append(replayFile)
            let runPlates = try unwrapRequired(run["plates"] as? [[String: Any]], "runPlates")
            for plate in runPlates {
                let plateFiles = try unwrapRequired(plate["files"] as? [String], "plateFiles")
                publishedFiles.append(contentsOf: plateFiles)
            }
        }
        for filename in publishedFiles {
            let bytes = try Data(contentsOf: Self.outDir.appendingPathComponent(filename))
            let destination = Self.hostOutDir.appendingPathComponent(filename)
            try bytes.write(to: destination, options: .atomic)
            let published = try Data(contentsOf: destination)
            try demand(published == bytes, "requirement failed: published == bytes")
        }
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
        try requireSetup(quietSession.snapshot.player.x >= 460, name: "quiet corridor", session: quietSession)
        let quietMeta = try renderAndExportSuite(
            prefix: "01-quiet-corridor",
            session: quietSession,
            includeOverlay: true,
            includeDeuteranopia: false
        )

        // 2. Ordinary-command replay into active M-A with a friendly Civic Pulse and >=3 aware
        //    snapshot enemies. Camera fields and enemy visibility still require crop review.
        let legalSession = GameSession(simulation: try Simulation.make(seed: 1))
        legalSession.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        var pilot = ProbePilot(profile: .competent, arena: legalSession.simulation.state.arena)
        for _ in 0..<1_800 {
            let snap = legalSession.snapshot
            if snap.upgradePending {
                legalSession.pendingUpgradeChoice = UpgradeID.ricochetPulse.selectionIndex
                legalSession.moveX = 0
                legalSession.moveY = 0
                legalSession.dodgePressed = false
            } else {
                let command = pilot.command(snap)
                legalSession.moveX = command.moveX
                legalSession.moveY = command.moveY
                legalSession.dodgePressed = command.dodge
            }
            legalSession.step()
            if legalEncounterReady(legalSession) { break }
        }
        try requireSetup(legalEncounterReady(legalSession), name: "legal M-A encounter", session: legalSession)
        let legalMeta = try renderAndExportSuite(
            prefix: "02-legal-encounter",
            session: legalSession,
            includeOverlay: true,
            includeDeuteranopia: false
        )

        // 3. Staged dense fixture in M-C Lockdown Ring, NOT an ordinary-command legal replay.
        //    Existing scenario hooks force encounter/position/upgrade/Lockdown and restore Integrity.
        //    Snapshot population does not establish visibility of mines, bolts or telegraphs.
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
            if denseEncounterReady(denseSession) { break }
        }
        try requireSetup(denseEncounterReady(denseSession), name: "staged dense Lockdown", session: denseSession)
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

        // BP-009 comparison only: preserve the shipping control and the exact legal snapshot.
        // Canvas overlap is conservative evidence, never collision or production policy.
        let propComparisons = try [false, true].map {
            try exportPropOcclusionComparison(session: legalSession, reducedMotion: $0)
        }

        let manifest: [String: Any] = [
            "schemaVersion": "whole-scene-plates-002",
            "specificationCommit": ContractVersions.specificationCommit,
            "rulesetVersion": ContractVersions.ruleset,
            "visualVersion": "visual-civic-seam-002",
            "status": "CAPTURED_AWAITING_OWNER_ACCEPTANCE",
            "plates": [quietMeta, legalMeta, denseMeta, seRight, seLeft],
            "propOcclusionComparisons": propComparisons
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
        try requireSetup(session.snapshot.player.x >= 440, name: "Player comparison corridor", session: session)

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
        try requireSetup(session.snapshot.player.x >= 440, name: "Player comparison corridor", session: session)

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
        let cases: [(resource: String, filename: String, integrity: Int)] = [
            ("candidate-camera-operational@4x", "camera-tier-01-operational-704x326.png", 3),
            ("candidate-camera-damaged@4x", "camera-tier-02-damaged-704x326.png", 2),
            ("candidate-camera-critical@4x", "camera-tier-03-critical-704x326.png", 1),
            ("candidate-camera-destroyed@4x", "camera-tier-04-destroyed-704x326.png", 0),
        ]

        let session = GameSession(simulation: try Simulation.make(seed: 1))
        session.audioSettings = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        for _ in 0..<110 {
            steer(session, toward: CGPoint(x: 520, y: 390))
            session.step()
            if session.snapshot.player.x >= 490 { break }
        }
        try requireSetup(session.snapshot.player.x >= 490, name: "Camera comparison corridor", session: session)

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
            var stagedSnap = session.snapshot
            stagedSnap.cameras = stagedSnap.cameras.map { cam in
                var updated = cam
                updated.integrity = entry.integrity
                updated.fieldVisible = entry.integrity > 0
                updated.presentationState = CameraPresentation.persistentState(integrity: entry.integrity)
                return updated
            }
            scene.renderBenchmarkSnapshot(stagedSnap, reducedMotion: false)

            let url = try #require(
                bundle.url(forResource: entry.resource, withExtension: "png", subdirectory: "BenchmarkAssets")
                    ?? bundle.url(forResource: entry.resource, withExtension: "png"),
                "Missing staged Camera PNG \(entry.resource) in test bundle"
            )
            let img = try #require(UIImage(contentsOfFile: url.path))
            let tex = SKTexture(image: img)
            tex.filteringMode = .linear
            tex.usesMipmaps = true
            scene.enumerateChildNodes(withName: "//sprite-camera-*") { node, _ in
                if let sp = node as? SKSpriteNode {
                    sp.removeAllActions()
                    sp.texture = tex
                }
            }
            let plateTex = try #require(view.texture(from: scene, crop: crop))
            try writePNG(UIImage(cgImage: plateTex.cgImage()), filename: entry.filename, into: &files)
        }
        #expect(files.count == cases.count)
        #expect(session.simulation.state.digest() == digestBefore)
    }

    /// BP-009's controlled foreground-prop comparison, not an admitted renderer treatment.
    /// No root, geometry, camera, texture, layer or authoritative state is changed.
    private func exportPropOcclusionComparison(session: GameSession, reducedMotion: Bool) throws -> [String: Any] {
        let viewport = CGSize(width: 704, height: 326)
        let view = SKView(frame: CGRect(origin: .zero, size: viewport))
        view.isPaused = true
        let scene = GameScene(size: viewport, session: session)
        var settings = PresentationSettings.defaults
        settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        settings.vfx.reducedMotion = reducedMotion
        scene.apply(settings: settings)
        view.presentScene(scene)
        defer { view.presentScene(nil) }
        scene.skipIntroIfRunning()
        let digest = session.simulation.state.digest()
        let player = try #require(scene.childNode(withName: "//sprite-player") as? SKSpriteNode)
        let camera = try #require(scene.camera)
        let crop = CGRect(x: camera.position.x - viewport.width * camera.xScale / 2,
                          y: camera.position.y - viewport.height * camera.yScale / 2,
                          width: viewport.width * camera.xScale, height: viewport.height * camera.yScale)

        func bounds(_ sprite: SKSpriteNode) -> CGRect {
            let x0 = -sprite.size.width * sprite.anchorPoint.x
            let y0 = -sprite.size.height * sprite.anchorPoint.y
            let points = [CGPoint(x: x0, y: y0), CGPoint(x: x0 + sprite.size.width, y: y0),
                          CGPoint(x: x0, y: y0 + sprite.size.height),
                          CGPoint(x: x0 + sprite.size.width, y: y0 + sprite.size.height)]
                .map { scene.convert($0, from: sprite) }
            let xs = points.map(\.x), ys = points.map(\.y)
            return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        }
        func depth(_ node: SKNode) -> CGFloat {
            var result: CGFloat = 0
            var current: SKNode? = node
            while let n = current { result += n.zPosition; current = n.parent }
            return result
        }
        func rectRecord(_ rect: CGRect) -> [String: Double] {
            ["x": Double(rect.minX), "y": Double(rect.minY), "width": Double(rect.width), "height": Double(rect.height)]
        }
        let playerBounds = bounds(player)
        let playerDepth = depth(player)
        var props: [SKSpriteNode] = []
        scene.enumerateChildNodes(withName: "//environment-upright-*") { node, _ in
            if let sprite = node as? SKSpriteNode, sprite.name?.contains("env_prop_") == true {
                props.append(sprite)
            }
        }
        props.sort { ($0.name ?? "") < ($1.name ?? "") }
        _ = try #require(props.first, "Expected delivered upright props in the legal comparison scene")
        let overlapping = props.filter { depth($0) > playerDepth && bounds($0).intersects(playerBounds) }
        let originalAlphas = overlapping.map(\.alpha)
        defer { for (sprite, alpha) in zip(overlapping, originalAlphas) { sprite.alpha = alpha } }
        let records: [[String: Any]] = props.map { sprite in
            let origin = scene.convert(CGPoint.zero, from: sprite)
            return ["name": sprite.name ?? "", "sceneRoot": [Double(origin.x), Double(origin.y)],
                    "sceneCanvas": rectRecord(bounds(sprite)), "effectiveDepth": Double(depth(sprite)),
                    "originalAlpha": Double(sprite.alpha),
                    "foregroundCanvasOverlap": overlapping.contains { $0 === sprite }]
        }
        let prefix = reducedMotion ? "06-prop-occlusion-reduced-motion" : "06-prop-occlusion-normal"
        var files: [String] = []
        func capture(_ suffix: String) throws -> UIImage {
            let texture = try #require(view.texture(from: scene, crop: crop))
            let image = UIImage(cgImage: texture.cgImage())
            try writePNG(image, filename: "\(prefix)-\(suffix)-native.png", into: &files)
            try writePNG(scaled(image, size: CGSize(width: 352, height: 163)), filename: "\(prefix)-\(suffix)-half.png", into: &files)
            try writePNG(grayscale(image), filename: "\(prefix)-\(suffix)-grayscale.png", into: &files)
            return image
        }
        let control = try capture("shipping-control")
        for sprite in overlapping { sprite.alpha = 0.35 }
        _ = try capture("candidate-alpha035")
        for (sprite, alpha) in zip(overlapping, originalAlphas) { sprite.alpha = alpha }
        let restored = try capture("restored-control")
        #expect(control.pngData() == restored.pngData(), "Comparison must restore exact shipping pixels")
        #expect(session.simulation.state.digest() == digest)
        let origin = scene.convert(CGPoint.zero, from: player)
        return ["status": "COMPARISON_ONLY_NOT_ADOPTED", "tick": session.snapshot.tick, "digest": digest,
                "reducedMotion": reducedMotion, "playerSceneRoot": [Double(origin.x), Double(origin.y)],
                "playerSceneCanvas": rectRecord(playerBounds), "playerEffectiveDepth": Double(playerDepth),
                "candidateAlpha": 0.35, "classifier": "foreground depth plus projected canvas overlap, not pixel coverage",
                "props": records, "files": files]
    }

    private func renderAndExportSuite(
        prefix: String,
        session: GameSession,
        includeOverlay: Bool,
        includeDeuteranopia: Bool,
        requiredVisibleNodeName: String? = nil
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
        if session.snapshot.outcome.isTerminal {
            // A newly presented paused scene has not built its run card yet.
            // Use the shipping idle-gate lifecycle, never synthetic results rows.
            let tickBefore = session.snapshot.tick
            let commandsBefore = session.commandLog.count
            scene.update(0)
            let card = try #require(scene.currentRunCard)
            try #require(!card.rows.isEmpty)
            try #require(session.snapshot.tick == tickBefore)
            try #require(session.commandLog.count == commandsBefore)
            try #require(session.simulation.state.digest() == digestBefore)
        }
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
        if let name = requiredVisibleNodeName {
            let sprite = try #require(scene.childNode(withName: "//\(name)") as? SKSpriteNode)
            let x0 = -sprite.size.width * sprite.anchorPoint.x
            let y0 = -sprite.size.height * sprite.anchorPoint.y
            let corners = [CGPoint(x: x0, y: y0), CGPoint(x: x0 + sprite.size.width, y: y0),
                           CGPoint(x: x0, y: y0 + sprite.size.height),
                           CGPoint(x: x0 + sprite.size.width, y: y0 + sprite.size.height)]
                .map { scene.convert($0, from: sprite) }
            guard corners.allSatisfy({ crop.insetBy(dx: 4, dy: 4).contains($0) }) else {
                throw CaptureSetupError.actorOutsideViewport
            }
        }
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
        let measuresHUD = prefix == "route-competent-boss-combat"
            || prefix == "route-competent-dense-encounter"
        let hudEvidence: [String: Any] = measuresHUD
            ? try measuredHUDVisibility(scene: scene, session: session, viewport: viewport) : [:]
        return [
            "prefix": prefix,
            "tick": snap.tick,
            "digest": digestBefore,
            "logicalViewport": "704x326",
            "backingPixels": "\(cg.width)x\(cg.height)",
            "scaleFactor": view.contentScaleFactor,
            "renderCamera": ["x": Double(camera.position.x), "y": Double(camera.position.y),
                             "xScale": Double(camera.xScale), "yScale": Double(camera.yScale),
                             "rotationRadians": Double(camera.zRotation)],
            "renderCrop": ["x": Double(crop.minX), "y": Double(crop.minY),
                           "width": Double(crop.width), "height": Double(crop.height)],
            "selectedUpgrade": snap.upgrade?.rawValue ?? "none",
            "snapshotEnemyCount": snap.enemies.count,
            "snapshotMineCount": snap.mines.count,
            "snapshotFriendlyProjectileCount": snap.projectiles.filter { !$0.hostile }.count,
            "snapshotAwareEnemyCount": snap.enemies.filter { !$0.unaware }.count,
            "populationScope": "authoritative snapshot, not viewport visibility",
            "requiredVisibleNodeName": requiredVisibleNodeName ?? "none",
            "requiredActorViewportContained": requiredVisibleNodeName != nil,
            "viewportQualificationScope": "sprite canvas containment only; HUD overlap and occlusion require image review",
            "setupKind": prefix == "03-dense-lockdown-encounter" ? "staged-scenario-hooks" : "ordinary-commands",
            "snapshotProjectileCount": snap.projectiles.count,
            "nativeHUDVisibility": hudEvidence,
            "files": files
        ]
    }

    /// V1 native evidence only. Project actual rendered bounds into logical
    /// viewport points. AABB separation is conservative, not pixel visibility,
    /// collision geometry, human acceptance, or a substitute for image review.
    private func measuredHUDVisibility(
        scene: GameScene, session: GameSession, viewport: CGSize
    ) throws -> [String: Any] {
        let camera = try #require(scene.camera)
        let digest = session.simulation.state.digest()
        let tick = session.snapshot.tick
        let commands = session.commandLog.count
        func projectedBounds(_ node: SKNode) throws -> CGRect {
            let parent = try #require(node.parent)
            let frame = node.calculateAccumulatedFrame()
            try #require(!frame.isNull && !frame.isInfinite && frame.width > 0 && frame.height > 0)
            let corners = [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
                           CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.maxX, y: frame.maxY)]
                .map { camera.convert($0, from: parent) }
                .map { CGPoint(x: $0.x + viewport.width / 2, y: viewport.height / 2 - $0.y) }
            let xs = corners.map(\.x), ys = corners.map(\.y)
            let rect = CGRect(x: xs.min()!, y: ys.min()!,
                              width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            try #require([rect.minX, rect.minY, rect.maxX, rect.maxY].allSatisfy { $0.isFinite })
            return rect
        }
        func record(_ rect: CGRect) -> [String: Double] {
            ["x": Double(rect.minX), "y": Double(rect.minY),
             "width": Double(rect.width), "height": Double(rect.height)]
        }
        func overlapArea(_ a: CGRect, _ b: CGRect) -> Double {
            let intersection = a.intersection(b)
            return intersection.isNull ? 0 : Double(intersection.width * intersection.height)
        }
        var hud: [String: CGRect] = [:]
        var visibleNodes: [SKNode] = []
        func collect(_ parent: SKNode) {
            for node in parent.children where !node.isHidden && node.alpha > 0 {
                visibleNodes.append(node)
                collect(node)
            }
        }
        collect(scene)
        for node in visibleNodes {
            if let key = node.userData?["hudElementKey"] as? String,
               key == "upgrade-badge" || key == "upgrade-badge-glyph"
                || key.hasPrefix("control-") || key.hasPrefix("caption-") {
                hud[key] = try projectedBounds(node)
            }
        }
        let badge = try #require(hud["upgrade-badge"])
        let glyph = try #require(hud["upgrade-badge-glyph"])
        let viewportRect = CGRect(origin: .zero, size: viewport)
        #expect(viewportRect.contains(badge), "V1 badge must remain entirely in the native viewport")
        #expect(badge.contains(glyph), "V1 glyph must remain within its unchanged badge")
        let controls = ["control-stick-base", "control-dodge", "control-pause"]
        var separation: [[String: Any]] = []
        for key in controls {
            let control = try #require(hud[key])
            let area = overlapArea(badge, control)
            #expect(area == 0, "V1 badge overlaps \(key) at tick \(tick)")
            separation.append(["first": "upgrade-badge", "second": key, "overlapAreaPointsSquared": area])
        }
        let captions = hud.keys.filter { $0.hasPrefix("caption-") }.sorted()
        for key in captions {
            let caption = try #require(hud[key])
            #expect(viewportRect.contains(caption), "Native caption clipped at tick \(tick)")
            for other in controls + ["upgrade-badge", "upgrade-badge-glyph"] {
                let area = overlapArea(caption, try #require(hud[other]))
                #expect(area == 0, "Native \(key) overlaps \(other) at tick \(tick)")
                separation.append(["first": key, "second": other, "overlapAreaPointsSquared": area])
            }
        }
        var attackRecords: [[String: Any]] = []
        if let boss = session.snapshot.boss {
            let telegraphs = session.snapshot.telegraphs.filter { $0.ownerId == boss.id }
            try #require(!telegraphs.isEmpty, "Reviewed boss evidence must include an active boss attack")
            for telegraph in telegraphs {
                for name in [telegraph.key, BossCourtRenderer.ringPrefix + telegraph.key] {
                    let node = try #require(visibleNodes.first { $0.name == name }, "Missing visible boss geometry \(name)")
                    let bounds = try projectedBounds(node)
                    let badgeArea = overlapArea(badge, bounds)
                    let glyphArea = overlapArea(glyph, bounds)
                    #expect(badgeArea == 0 && glyphArea == 0, "V1 badge/glyph obscures \(name) at original tick \(tick)")
                    attackRecords.append(["name": name, "projectedFrame": record(bounds),
                                          "badgeOverlapAreaPointsSquared": badgeArea,
                                          "glyphOverlapAreaPointsSquared": glyphArea])
                }
            }
        }
        #expect(session.snapshot.tick == tick)
        #expect(session.commandLog.count == commands)
        #expect(session.simulation.state.digest() == digest)
        return ["schemaVersion": "native-hud-visibility-001", "tick": tick, "digest": digest,
                "coordinateSpace": "704x326 logical viewport points, top-left origin",
                "measurementScope": "rendered accumulated AABBs, including strokes; not pixel masks or authoritative collision",
                "hudProjectedFrames": hud.mapValues { record($0) }, "separationChecks": separation,
                "bossAttackGeometry": attackRecords, "visibleCaptionCount": captions.count,
                "captionReadiness": captions.isEmpty ? "NO_LIVE_CAPTIONS_IN_THIS_CAPTURE; matrix coverage remains separate" : "LIVE_RENDERED_CAPTIONS_MEASURED",
                "qualification": "MEASURED_GEOMETRY_ONLY_OWNER_AND_HUMAN_REVIEW_REQUIRED"]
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
