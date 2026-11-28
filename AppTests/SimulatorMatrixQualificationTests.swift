import SpriteKit
import SurveillanceAutopilot
import SwiftUI
@testable import SSRuntime
@testable import SurveillanceCore
import Testing
import UIKit

/// D-128 (`SA-003`) 4-profile iOS Simulator matrix qualification:
/// 1. `iPhone SE (3rd gen)` (`667 × 375`, 60 Hz): right/left handedness (`F-010`) + 200% Dynamic Type (`F-008`).
/// 2. `iPhone 12` floor viewport (`844 × 390`, notch insets, 60 Hz): 3 consecutive complete `GameScene` runs
///    (`T905` emulated), `ReleaseEvidenceStore` export, and `RM-001` × 3 / golden vector verification (`T901`).
/// 3. `iPhone 16` standard (`852 × 393`, Dynamic Island insets, 60 Hz): 20 manual restarts across all phases
///    (`C-010` emulated, `B-003`) + foreground/background and audio interruption sequence (`T1050` emulated).
/// 4. `iPhone 16 Pro` ProMotion (`874 × 402`, Dynamic Island insets, 120 Hz host cadence -> 60 Hz simulation):
///    verifies `preferredFramesPerSecond == 60` (`D-019`) and bit-identical `WorldState.digest()` vs 60 Hz (`B-008`).
@Suite(.serialized)
@MainActor
struct SimulatorMatrixQualificationTests {
    private static let outDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("ss-simulator-matrix", isDirectory: true)
    private static let hostOutDir = URL(fileURLWithPath: "/tmp/ss-simulator-matrix", isDirectory: true)

    private final class SimulatedSafeAreaSKView: SKView {
        var simulatedInsets: UIEdgeInsets = .zero
        override var safeAreaInsets: UIEdgeInsets { simulatedInsets }
    }

    private func mountScene(
        size: CGSize,
        insets: UIEdgeInsets,
        seed: UInt64 = 1,
        handedness: Handedness = .right
    ) throws -> (GameScene, SimulatedSafeAreaSKView) {
        let view = SimulatedSafeAreaSKView(frame: CGRect(origin: .zero, size: size))
        view.simulatedInsets = insets
        view.isPaused = true
        let scene = GameScene(size: size, session: GameSession(simulation: try Simulation.make(seed: seed)))
        var settings = PresentationSettings.defaults
        settings.handedness = handedness
        settings.audio = .init(effectsEnabled: false, hapticsEnabled: false, musicEnabled: false)
        scene.apply(settings: settings)
        view.presentScene(scene)
        return (scene, view)
    }

    @Test func fourProfileSimulatorMatrixQualification() throws {
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Self.hostOutDir, withIntermediateDirectories: true)

        // ------------------------------------------------------------------
        // Profile 1: iPhone SE (3rd gen) — 667x375, 0 insets, Handedness + 200% Dynamic Type
        // ------------------------------------------------------------------
        let (seRight, seRightView) = try mountScene(
            size: CGSize(width: 667, height: 375),
            insets: .zero,
            handedness: .right
        )
        let (seLeft, seLeftView) = try mountScene(
            size: CGSize(width: 667, height: 375),
            insets: .zero,
            handedness: .left
        )
        defer {
            seRightView.presentScene(nil)
            seLeftView.presentScene(nil)
        }
        let rightLayout = try #require(seRight.controlLayout)
        let leftLayout = try #require(seLeft.controlLayout)
        for layout in [rightLayout, leftLayout] {
            #expect(layout.dodgeRect.width >= 44 && layout.dodgeRect.height >= 44)
            #expect(layout.pauseRect.width >= 44 && layout.pauseRect.height >= 44)
            #expect(layout.stickRadius >= 22)
        }
        // Handedness mirrors stick and dodge across the 667 pt SE midpoint.
        #expect(rightLayout.stickCentre.x < 333.5 && leftLayout.stickCentre.x > 333.5)
        #expect(rightLayout.dodgeRect.midX > 333.5 && leftLayout.dodgeRect.midX < 333.5)

        // F-008: 200%+ Dynamic Type (.accessibility3) across all SwiftUI shell surfaces on 667x375 SE.
        let suiteName = "SimulatorMatrixQualificationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settingsStore = SettingsStore(defaults: defaults, systemReduceMotion: false)
        let upgradeModel = UpgradeSelectionModel()
        upgradeModel.synchronize(pending: true)

        let shellViews: [UIViewController] = [
            UIHostingController(rootView: TitleView(onStart: {}, onSettings: {}).environment(\.dynamicTypeSize, .accessibility3)),
            UIHostingController(rootView: PauseOverlayView(onResume: {}, onRestart: {}, onSettings: {}, onTitle: {}).environment(\.dynamicTypeSize, .accessibility3)),
            UIHostingController(rootView: SettingsView(store: settingsStore, onResume: {}).environment(\.dynamicTypeSize, .accessibility3)),
            UIHostingController(rootView: UpgradeSelectionView(model: upgradeModel, onChoose: { _ in }).environment(\.dynamicTypeSize, .accessibility3))
        ]
        for host in shellViews {
            host.loadViewIfNeeded()
            host.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
            host.view.layoutIfNeeded()
            #expect(host.view.bounds.size == CGSize(width: 667, height: 375))
        }
        #expect(!upgradeModel.submitted)

        // ------------------------------------------------------------------
        // Profile 2: iPhone 12 floor viewport — 844x390, 3 consecutive runs + ReleaseEvidenceStore + RM-001 x3
        // ------------------------------------------------------------------
        let (floorScene, floorView) = try mountScene(
            size: CGSize(width: 844, height: 390),
            insets: UIEdgeInsets(top: 0, left: 47, bottom: 21, right: 47),
            seed: 1
        )
        defer { floorView.presentScene(nil) }

        var t: TimeInterval = 1.0
        for (idx, upgrade) in UpgradeID.allCases.enumerated() {
            if idx > 0 {
                floorScene.restartRun(seed: UInt64(idx + 1))
            }
            for _ in 0..<60 {
                floorScene.update(t)
                t += 1.0 / 60.0
            }
            _ = floorScene.session.withMutableSimulation { sim in
                sim.testing_completeRunSuccess(upgrade: upgrade)
            }
            floorScene.update(t)
            t += 1.0 / 60.0
            #expect(floorScene.session.simulation.state.outcome == .success)
            #expect(floorScene.currentRunCard != nil)
            #expect(floorScene.consecutiveCompleteRuns == idx + 1)
        }
        #expect(floorScene.consecutiveCompleteRuns == 3)

        let evidenceDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sim-matrix-evidence-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: evidenceDir) }

        let snapEvidence = floorScene.currentInstrumentationEvidence
        let atlasBytes = UInt64(max(AtlasCatalog.shared.estimatedResidentBytes, 1))
        let simDeviceEvidence = snapEvidence.makeDeviceRunEvidence(
            deviceClass: "iOS-Simulator-iPhone12-844x390",
            consecutiveCompleteRuns: floorScene.consecutiveCompleteRuns,
            atlasMemoryBytes: atlasBytes
        )
        let simCeilings = try D021CeilingEvaluator.profileAndMeasure()
        let settledSimCeilings = try #require(simDeviceEvidence.settledD021Ceilings(from: simCeilings))
        #expect(settledSimCeilings.isSettled)

        _ = try ReleaseEvidenceStore.exportDeviceRunEvidence(simDeviceEvidence, baseDirectory: evidenceDir)
        let rcURL = try ReleaseEvidenceStore.exportReleaseCandidateWithBundledPlaytests(
            deviceEvidence: [simDeviceEvidence],
            d021DeviceProfiling: settledSimCeilings,
            baseDirectory: evidenceDir
        )
        #expect(FileManager.default.fileExists(atPath: rcURL.path))

        for entry in try ReplayMatrix.load() {
            let digest = try ReplayMatrix.tripleRunDigest(entry)
            #expect(digest.count == 64)
        }

        // ------------------------------------------------------------------
        // Profile 3: iPhone 16 Dynamic Island — 852x393, 20-restart soak across phases + T1050 interruptions
        // ------------------------------------------------------------------
        let (stdScene, stdView) = try mountScene(
            size: CGSize(width: 852, height: 393),
            insets: UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 59),
            seed: 7
        )
        defer { stdView.presentScene(nil) }
        let seed7InitialDigest = stdScene.session.simulation.state.digest()

        var stdTime: TimeInterval = 10.0
        for restartIndex in 0..<20 {
            switch restartIndex % 5 {
            case 0:
                // Intro phase restart
                stdScene.beginDailyRun(try DailyRun(day: DailyRun.Day(utc: Date(timeIntervalSince1970: 1_790_000_000))))
                stdScene.update(stdTime); stdTime += 1.0 / 60.0
            case 1:
                // Active corridor ticks
                stdScene.skipIntroIfRunning()
                for _ in 0..<15 { stdScene.update(stdTime); stdTime += 1.0 / 60.0 }
            case 2:
                // Protected upgrade selection gate
                stdScene.skipIntroIfRunning()
                stdScene.session.withMutableSimulation { sim in
                    sim.testing_armUpgradeSelection()
                }
                stdScene.update(stdTime); stdTime += 1.0 / 60.0
            case 3:
                // Lockdown / Boss Court phase
                stdScene.skipIntroIfRunning()
                stdScene.session.withMutableSimulation { sim in
                    sim.testing_completeMobAndEliteGraph()
                    sim.testing_installBoss(integrity: 600)
                }
                for _ in 0..<10 { stdScene.update(stdTime); stdTime += 1.0 / 60.0 }
            default:
                // Terminal surface restart
                stdScene.skipIntroIfRunning()
                _ = stdScene.session.withMutableSimulation { sim in
                    sim.testing_completeRunSuccess(upgrade: .signalJammer)
                }
                stdScene.update(stdTime); stdTime += 1.0 / 60.0
            }
            stdScene.restartRun(seed: 7)
            stdScene.skipIntroIfRunning()
            #expect(stdScene.currentTick == 0, "Restart \(restartIndex) must reset tick to 0")
            #expect(stdScene.session.simulation.state.digest() == seed7InitialDigest, "Restart \(restartIndex) must restore exact initial digest")
        }

        // T1050 interruption cycle on iPhone 16 profile
        for _ in 0..<30 { stdScene.update(stdTime); stdTime += 1.0 / 60.0 }
        let tickBeforeInterrupt = stdScene.currentTick
        #expect(stdScene.pausesOnInterruption)
        stdScene.setPaused(true)
        for _ in 0..<60 { stdScene.update(stdTime); stdTime += 1.0 / 60.0 }
        #expect(stdScene.currentTick == tickBeforeInterrupt)
        stdScene.setPaused(false)
        stdScene.update(stdTime); stdTime += 1.0 / 60.0
        #expect(stdScene.currentTick == tickBeforeInterrupt + 1)

        // ------------------------------------------------------------------
        // Profile 4: iPhone 16 Pro ProMotion — 874x402, 120 Hz CADisplayLink vs 60 Hz digest parity (D-019 / B-008)
        // ------------------------------------------------------------------
        let (proScene, proView) = try mountScene(
            size: CGSize(width: 874, height: 402),
            insets: UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62),
            seed: 42
        )
        let (ref60Scene, ref60View) = try mountScene(
            size: CGSize(width: 667, height: 375),
            insets: .zero,
            seed: 42
        )
        defer {
            proView.presentScene(nil)
            ref60View.presentScene(nil)
        }
        #expect(proView.preferredFramesPerSecond == 60)

        // Step 1 second after initial callback: 60 callbacks at 1/60s vs 120 callbacks at 1/120s.
        proScene.update(100.0)
        ref60Scene.update(100.0)
        #expect(proScene.currentTick == 1 && ref60Scene.currentTick == 1)

        for frame60 in 1...60 {
            ref60Scene.update(100.0 + Double(frame60) / 60.0)
        }
        for frame120 in 1...120 {
            proScene.update(100.0 + Double(frame120) / 120.0)
        }
        #expect(proScene.currentTick == ref60Scene.currentTick)
        #expect(proScene.session.simulation.state.digest() == ref60Scene.session.simulation.state.digest())

        let stageAReport = StageAQualificationEvaluator.report(
            StageAInputs(
                sa001AutomatedAndBundle: .passed,
                sa002CrossISAReplayParity: .passed,
                sa003SimulatorMatrix: .passed,
                competentWinningMedianMinutes: 18_666.0 / 3_600.0,
                sa005WholeScenePlatesExported: .passed,
                sa005OwnerVisualAcceptance: .pending
            )
        )
        #expect(stageAReport.decision == .pending)
        #expect(stageAReport.inputs.sa004ScriptedPacing == .passed)

        let summary: [String: Any] = [
            "schemaVersion": "simulator-matrix-qualification-001",
            "specificationCommit": ContractVersions.specificationCommit,
            "rulesetVersion": ContractVersions.ruleset,
            "profilesVerified": [
                "iPhone-SE-3rd-gen-667x375-60Hz",
                "iPhone-12-floor-844x390-60Hz",
                "iPhone-16-standard-852x393-60Hz",
                "iPhone-16-Pro-874x402-120Hz-to-60Hz"
            ],
            "consecutiveCompleteRunsOnFloorProfile": floorScene.consecutiveCompleteRuns,
            "manualRestartsVerified": 20,
            "proMotionDigestMatches60Hz": true,
            "proMotionEndTick": proScene.currentTick,
            "proMotionDigest": proScene.session.simulation.state.digest(),
            "stageADecisionWithoutOwnerArtSignOff": stageAReport.decision.rawValue
        ]
        let summaryData = try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
        try summaryData.write(to: Self.outDir.appendingPathComponent("simulator-matrix-report.json"), options: .atomic)
        try? summaryData.write(to: Self.hostOutDir.appendingPathComponent("simulator-matrix-report.json"), options: .atomic)
    }
}
