import Testing
@testable import SurveillanceCore

@Suite(.serialized)
struct ExtractionCountdownTests {
    private func extractCenter(_ sim: Simulation) -> VecI {
        sim.state.arena.extraction.center
    }

    private func outsideExtraction(_ sim: Simulation) -> VecI {
        let region = sim.state.arena.extraction
        return VecI(x: region.center.x, y: region.center.y + region.halfSize.y + 64)
    }

    @Test func extractionT703ALockedRegionDoesNotCountDown() throws {
        var sim = try Simulation.make(seed: 1)
        let countdown = sim.state.arena.extraction.countdownTicks
        sim.testing_setPlayerPosition(extractCenter(sim))
        var countdownEvents = 0
        for tick in 1...10 {
            let result = sim.step(command: .neutral(tick: UInt64(tick)))
            countdownEvents += result.events.filter { $0.type == .extractionCountdownChanged }.count
        }
        #expect(!sim.state.extraction.armed)
        #expect(sim.state.extraction.remaining == countdown)
        #expect(countdownEvents == 0)
    }

    @Test func extractionT703AArmsWhenCombatGraphComplete() throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_completeCombatGraph()
        let result = sim.step(command: .neutral(tick: 1))
        #expect(sim.state.extraction.armed)
        #expect(result.events.contains(where: { $0.type == .extractionArmed }))
    }

    @Test func extractionAR008LeaveResetsAndReenterResumes() throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_completeCombatGraph()
        _ = sim.step(command: .neutral(tick: 1))
        let countdown = sim.state.arena.extraction.countdownTicks
        sim.testing_setPlayerPosition(extractCenter(sim))
        for tick in 2...300 {
            _ = sim.step(command: .neutral(tick: UInt64(tick)))
        }
        #expect(sim.state.extraction.remaining == 1)
        sim.testing_setPlayerPosition(outsideExtraction(sim))
        let reset = sim.step(command: .neutral(tick: 301))
        #expect(sim.state.extraction.remaining == countdown)
        let resetEvent = reset.events.first(where: { $0.type == .extractionReset })
        #expect(resetEvent != nil)
        if case .integer(let previous)? = resetEvent?.payload["previousRemainingTicks"] {
            #expect(previous == 1)
        } else {
            Issue.record("expected previousRemainingTicks payload")
        }
        sim.testing_setPlayerPosition(extractCenter(sim))
        _ = sim.step(command: .neutral(tick: 302))
        #expect(sim.state.extraction.remaining == countdown - 1)
    }

    @Test func extractionUI006LeaveAtOneTickResetsDisplayedSeconds() throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_armExtraction()
        let countdown = sim.state.arena.extraction.countdownTicks
        sim.testing_setPlayerPosition(extractCenter(sim))
        sim.testing_setExtractionRemaining(1)
        sim.testing_setExtractionWasInside(true)
        sim.testing_setPlayerPosition(outsideExtraction(sim))
        let result = sim.step(command: .neutral(tick: 1))
        #expect(sim.state.extraction.remaining == countdown)
        #expect(HUDLayout.extractionSeconds(sim.state.extraction.remaining) == 5)
        #expect(result.events.contains(where: { $0.type == .extractionReset }))
    }

    @Test func extractionAR009LethalDamageBeatsExtractionSuccess() throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_armExtraction()
        sim.testing_setPlayerPosition(extractCenter(sim))
        sim.testing_setExtractionRemaining(1)
        // D-090: a 10-damage bolt removes 5 Integrity, so 5 is lethal.
        sim.testing_setPlayerIntegrity(5)
        sim.testing_injectHostileBolt(damage: 10)
        let result = sim.step(command: .neutral(tick: 1))
        #expect(result.outcome == .failure)
        #expect(result.events.contains(where: { $0.type == .runSucceeded }) == false)
    }

    @Test func extractionT703AArmedOutsideRegionDoesNotTick() throws {
        var sim = try Simulation.make(seed: 1)
        sim.testing_armExtraction()
        let countdown = sim.state.arena.extraction.countdownTicks
        sim.testing_setPlayerPosition(outsideExtraction(sim))
        for tick in 1...5 {
            _ = sim.step(command: .neutral(tick: UInt64(tick)))
        }
        #expect(sim.state.extraction.remaining == countdown)
    }

    @Test func extractionD127BlackoutSilencesPursuitWhileLiveNetworkSpawnsBoundedInformants() throws {
        var contested = try Simulation.make(seed: 1)
        contested.testing_completeCombatGraph()
        _ = contested.step(command: .neutral(tick: 1))
        contested.testing_setPlayerPosition(extractCenter(contested))
        for tick in 2...200 {
            _ = contested.step(command: .neutral(tick: UInt64(tick)))
        }
        let contestedPursuers = contested.state.enemies.filter { $0.encounterId == "extraction" }
        #expect(contested.state.extraction.pursuitSpawned == 4)
        #expect(contestedPursuers.count == 4)
        #expect(contestedPursuers.allSatisfy { $0.archetype == .autonomousInformant && $0.awareness == .aware })

        var blackout = try Simulation.make(seed: 1)
        for index in blackout.state.cameras.indices {
            blackout.testing_destroyCameraAtIndex(index)
        }
        #expect(blackout.state.networkBlackout)
        blackout.testing_completeCombatGraph()
        _ = blackout.step(command: .neutral(tick: blackout.state.tick + 1))
        blackout.testing_setPlayerPosition(extractCenter(blackout))
        for _ in 0..<200 {
            _ = blackout.step(command: .neutral(tick: blackout.state.tick + 1))
        }
        #expect(blackout.state.extraction.pursuitSpawned == 0)
        #expect(blackout.state.enemies.filter { $0.encounterId == "extraction" }.isEmpty)
    }

    @Test func d127DaemonRoutesAroundSolidAndAuthorityCourtSealsRearGates() throws {
        // 1. Daemon Dijkstra pursuit routes around a blocking wall instead of stalling at its face.
        var sim = try Simulation.make(seed: 1)
        sim.testing_setCollisionSolids([
            AABB(center: VecI(x: 1152, y: 768), halfSize: VecI(x: 64, y: 160))
        ])
        sim.testing_setPlayerPosition(VecI(x: 960, y: 768))
        let daemonId = EntityID(777)
        sim.testing_insertEnemy(
            EnemyBody(
                id: daemonId,
                archetype: .improperSearchDaemon,
                position: VecI(x: 1344, y: 768).asQ8,
                velocity: .zero,
                integrity: 450,
                radius: 26,
                speedUnitsPerSecond: 108,
                contactDps: 14,
                state: .pursue,
                stateTicks: 120,
                spawnTick: 0,
                nextSpecialTick: 0,
                lockPosition: nil,
                encounterId: "elite"
            )
        )
        _ = sim.step(command: .neutral(tick: 1))
        let daemonAfter = try #require(sim.state.enemies.first { $0.id == daemonId })
        #expect(daemonAfter.position.y.raw != VecI(x: 1344, y: 768).asQ8.y.raw, "Daemon routes vertically around wall corner")

        // 2. Authority Court seals both gate-mc-forward and gate-elite-forward once Player clears into Z-06.
        var court = try Simulation.make(seed: 1)
        court.testing_completeMobAndEliteGraph()
        court.testing_setGateClosed(id: "gate-mc-forward", closed: false)
        court.testing_setGateClosed(id: "gate-elite-forward", closed: false)
        #expect(court.state.gates.first { $0.id == "gate-mc-forward" }?.closed == false)
        #expect(court.state.gates.first { $0.id == "gate-elite-forward" }?.closed == false)
        court.testing_setPlayerPosition(VecI(x: 1984, y: 640))
        _ = court.step(command: .neutral(tick: 1))
        #expect(court.state.gates.first { $0.id == "gate-mc-forward" }?.closed == true)
        #expect(court.state.gates.first { $0.id == "gate-elite-forward" }?.closed == true)
    }
}
