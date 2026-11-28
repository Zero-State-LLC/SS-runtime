import Testing
@testable import SurveillanceCore

@Suite struct StageAQualificationTests {
    @Test func defaultInputsRemainPending() {
        let report = StageAQualificationEvaluator.report(StageAInputs())
        #expect(report.decision == .pending)
        #expect(report.canonical().sha256Hex().count == 64)
    }

    @Test func exportedPlatesWithoutOwnerSignOffRemainPendingPerWholeSceneContract() {
        let inputs = StageAInputs(
            sa001AutomatedAndBundle: .passed,
            sa002CrossISAReplayParity: .passed,
            sa003SimulatorMatrix: .passed,
            competentWinningMedianMinutes: 5.6,
            sa005WholeScenePlatesExported: .passed,
            sa005OwnerVisualAcceptance: .pending,
            openSeverityOneDefects: 0,
            openSeverityTwoDefects: 0
        )
        #expect(StageAQualificationEvaluator.evaluate(inputs) == .pending)
    }

    @Test func allChecksAndOwnerSignOffQualifyStageAWithoutClosingStageB() {
        let inputs = StageAInputs(
            sa001AutomatedAndBundle: .passed,
            sa002CrossISAReplayParity: .passed,
            sa003SimulatorMatrix: .passed,
            competentWinningMedianMinutes: 5.6,
            sa005WholeScenePlatesExported: .passed,
            sa005OwnerVisualAcceptance: .passed,
            openSeverityOneDefects: 0,
            openSeverityTwoDefects: 0
        )
        #expect(StageAQualificationEvaluator.evaluate(inputs) == .qualified)
        // Stage B remains independently gated on physical D-020/D-021 and external playtests.
        #expect(ExpansionGateEvaluator.evaluate(.init()) == .notComputable)
    }

    @Test func outOfBandPacingOrOpenDefectFailsStageA() {
        let fast = StageAInputs(
            sa001AutomatedAndBundle: .passed,
            sa002CrossISAReplayParity: .passed,
            sa003SimulatorMatrix: .passed,
            competentWinningMedianMinutes: 4.2,
            sa005WholeScenePlatesExported: .passed,
            sa005OwnerVisualAcceptance: .passed
        )
        #expect(StageAQualificationEvaluator.evaluate(fast) == .failed)

        let defect = StageAInputs(
            sa001AutomatedAndBundle: .passed,
            sa002CrossISAReplayParity: .passed,
            sa003SimulatorMatrix: .passed,
            competentWinningMedianMinutes: 6.0,
            sa005WholeScenePlatesExported: .passed,
            sa005OwnerVisualAcceptance: .passed,
            openSeverityTwoDefects: 1
        )
        #expect(StageAQualificationEvaluator.evaluate(defect) == .failed)
    }

    @Test func failureRunReplayDigestMatchesEndOfTickWorldDigest() throws {
        func makeLethalContactSim() throws -> Simulation {
            var sim = try Simulation.make(seed: 1)
            let playerPos = VecI(
                x: sim.state.player.position.x.unitsTruncated,
                y: sim.state.player.position.y.unitsTruncated
            )
            sim.testing_setPlayerIntegrity(1)
            sim.state.player.contactAccumulator = 180
            sim.testing_spawnInformant(at: playerPos)
            sim.testing_relocateCamera(at: 0, position: VecI(x: playerPos.x, y: playerPos.y + 48), headingMilli: 270_000)
            return sim
        }

        var liveSim = try makeLethalContactSim()
        var replaySim = try makeLethalContactSim()
        let cmd = PlayerCommand(tick: 1, moveX: 0, moveY: 0, dodgePressed: false)
        _ = liveSim.step(command: cmd)
        let replayResult = replaySim.run(commands: [cmd])

        #expect(liveSim.state.outcome == .failure)
        // Phase-14 camera exposure resolves after phase-12 player death seals `terminalDigest`.
        #expect(liveSim.state.terminalDigest != liveSim.state.digest())
        #expect(replayResult.outcome == .failure)
        #expect(replayResult.tick == liveSim.state.tick)
        #expect(replayResult.digest == liveSim.state.digest())
    }
}
