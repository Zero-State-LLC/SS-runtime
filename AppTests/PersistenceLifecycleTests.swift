import Foundation
import SpriteKit
import Testing
@testable import SSRuntime
@testable import SurveillanceCore

@Suite(.serialized)
@MainActor
struct PersistenceLifecycleTests {
    private func withTempDirectory(_ body: (URL) throws -> Void) throws {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("SSPersistenceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        try body(temp)
    }

    @Test func medalStorePrunesPreviousDayEvenWhenEarnedEmptyAndFailsClosedOnWriteError() throws {
        try withTempDirectory { root in
            let firstNew = MedalStore.record(earned: [.cleanSweep], seed: 100, baseDirectory: root)
            #expect(firstNew == [.cleanSweep])
            #expect(MedalStore.earned(seed: 100, baseDirectory: root) == [.cleanSweep])

            // New day with zero earned medals still prunes yesterday's seed file.
            let emptyNew = MedalStore.record(earned: [], seed: 200, baseDirectory: root)
            #expect(emptyNew.isEmpty)
            #expect(MedalStore.load(seed: 100, baseDirectory: root) == nil)

            // Blocking the directory path with a regular file forces write failure;
            // MedalStore must return `[]` rather than falsely claiming `NEW`.
            let blockedRoot = root.appendingPathComponent("not-a-directory")
            try Data("file".utf8).write(to: blockedRoot)
            let failedNew = MedalStore.record(earned: [.unseen], seed: 300, baseDirectory: blockedRoot)
            #expect(failedNew.isEmpty)
        }
    }

    @Test func ghostAndReleaseEvidenceStoresIsolateAndSanitizeFilenames() throws {
        try withTempDirectory { root in
            var sim = try Simulation.make(seed: 42)
            _ = sim.testing_completeRunSuccess(upgrade: .signalJammer)
            let ghost = try #require(GhostRecord(successfulRun: sim.state, commands: []))
            #expect(GhostStore.storeIfBest(ghost, baseDirectory: root))
            #expect(GhostStore.load(seed: 42, baseDirectory: root)?.ticks == ghost.ticks)

            let evidence = DeviceRunEvidence.performanceFloor(
                deviceClass: "iPhone14,5 Simulator",
                consecutiveCompleteRuns: 3,
                frameTimePassesGateC: true,
                memoryWarnings: 0,
                thermalState: "nominal",
                residentMemoryBytes: 64_000_000,
                atlasMemoryBytes: 16_000_000
            )
            let url = try ReleaseEvidenceStore.exportDeviceRunEvidence(evidence, baseDirectory: root)
            #expect(!url.lastPathComponent.contains(","))
            #expect(!url.lastPathComponent.contains(" "))
            #expect(FileManager.default.fileExists(atPath: url.path))

            let customMeta = PresentationReceiptMetadata(
                tutorialsEnabled: false,
                hudScale: .large,
                handedness: .left,
                reducedMotion: true,
                reducedFlash: true,
                reducedSensory: false
            )
            let archived = try #require(
                ReceiptStore.persistTerminalReceipt(
                    for: sim.state,
                    presentation: customMeta,
                    baseDirectory: root
                )
            )
            #expect(archived.serialized.contains("\"handedness\":\"left\""))
            #expect(archived.serialized.contains("\"hudScale\":1150"))
            #expect(archived.serialized.contains("\"reducedMotion\":true"))
        }
    }

    @Test func runInstrumentationMarksUpgradePendingNonTerminalAndHandlesPauseDiscontinuity() throws {
        let instrumentation = RunInstrumentation()
        var state = try Simulation.make(seed: 1).state
        state.outcome = .upgradeSelectionPending
        instrumentation.recordSimulation(state)
        #expect(instrumentation.terminalTelemetry == nil)

        state.outcome = .success
        instrumentation.recordSimulation(state)
        #expect(instrumentation.terminalTelemetry?.outcomeSummary.terminal == true)

        instrumentation.frameTimes.recordFrame(timestamp: 1.0)
        instrumentation.frameTimes.recordFrame(timestamp: 1.016)
        instrumentation.frameTimes.noteDiscontinuity()
        instrumentation.frameTimes.recordFrame(timestamp: 1.500) // 484 ms pause gap ignored
        instrumentation.frameTimes.recordFrame(timestamp: 1.516)
        let summary = instrumentation.frameTimes.summarize()
        #expect(summary.sampleCount == 2)
        #expect(summary.passesGateC())
    }
}
