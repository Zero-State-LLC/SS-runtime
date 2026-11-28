extension Simulation {
    mutating func openEliteGateIfDue(tick: UInt64) {
        guard let openTick = state.eliteGateOpenTick, tick >= openTick else { return }
        if let gate = state.gates.firstIndex(where: { $0.id == "gate-elite-forward" }) {
            state.gates[gate].closed = false
        }
        state.eliteGateOpenTick = nil
    }

    /// D-101 (exposure.md § Quiet approach), phase 14 after the Detection
    /// State resolves: `tracked` or higher before M-C activates clears the
    /// latch. M-C's activation is resolved before this tick's Exposure (it
    /// forces Lockdown here), so from the activation tick on the check is
    /// skipped and the forced Lockdown never costs it.
    ///
    /// Kept out of `step` for the debug-stack reason (SS-runtime #104).
    @inline(never)
    mutating func resolveQuietApproach() {
        guard state.exposure.quietApproach,
              state.encounters["M-C"]?.activated != true
        else { return }
        switch state.exposure.detectionState {
        case .tracked, .hunted, .lockdown: state.exposure.quietApproach = false
        case .hidden, .observed: break
        }
    }

    mutating func resolveObjectives(tick: UInt64) {
        if !state.extraction.armed,
           EncounterDirector.extractionArmed(
            mobAComplete: state.encounters["M-A"]?.completed == true,
            mobBComplete: state.encounters["M-B"]?.completed == true,
            mobCComplete: state.encounters["M-C"]?.completed == true,
            eliteDefeated: state.eliteDefeated,
            bossDefeated: state.bossDefeated,
            playerAlive: state.player.isAlive,
            runFailed: state.outcome == .failure
           )
        {
            state.extraction.armed = true
            events.emit(tick: tick, phase: 16, type: .extractionArmed)
        }
    }

    mutating func resolveExtraction(tick: UInt64) {
        guard state.extraction.armed, state.outcome == .playing || state.outcome == .upgradeSelectionPending else { return }
        let inside = state.arena.extraction.aabb.contains(
            VecI(x: state.player.position.x.unitsTruncated, y: state.player.position.y.unitsTruncated)
        )
        if inside {
            if state.extraction.remaining > 0 {
                state.extraction.remaining -= 1
                events.emit(
                    tick: tick,
                    phase: 17,
                    type: .extractionCountdownChanged,
                    payload: ["remainingTicks": .integer(Int64(state.extraction.remaining))]
                )
                if !state.networkBlackout,
                   state.extraction.pursuitSpawned < 4,
                   [299, 239, 179, 119].contains(state.extraction.remaining),
                   spawnExtractionPursuer(tick: tick)
                {
                    state.extraction.pursuitSpawned += 1
                }
            }
            if state.extraction.remaining == 0 && state.player.isAlive {
                succeed(tick: tick)
            }
            state.extraction.wasInside = true
        } else if state.extraction.wasInside {
            let previous = state.extraction.remaining
            state.extraction.remaining = state.arena.extraction.countdownTicks
            state.extraction.wasInside = false
            events.emit(
                tick: tick,
                phase: 17,
                type: .extractionReset,
                payload: ["previousRemainingTicks": .integer(Int64(previous))]
            )
        }
    }

    /// D-127: bounded Extraction pursuit from `extractionPressureSockets`
    /// (`xp-01..04`) while `networkBlackout == false`.
    mutating func spawnExtractionPursuer(tick: UInt64) -> Bool {
        guard let stats = state.content.standardEnemies[.autonomousInformant] else { return false }
        let closed = Set(state.gates.filter(\.closed).map(\.id))
        let mounts = state.cameras.map { camera in
            AABB(
                center: camera.position,
                halfSize: VecI(x: camera.mountCollisionRadius, y: camera.mountCollisionRadius)
            )
        }
        guard let socket = SpawnFairness.select(
            sockets: state.arena.extractionPressureSockets,
            player: state.player.position,
            heading: state.player.facing,
            archetypeRadius: stats.radius,
            manifest: state.arena,
            closedGateIDs: closed,
            extraSolids: mounts,
            lethalVolumes: lethalVolumes()
        ) else { return false }
        let id = state.allocator.next()
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: .autonomousInformant,
                position: VecI(x: socket.x, y: socket.y).asQ8,
                velocity: .zero,
                integrity: stats.hp,
                radius: stats.radius,
                speedUnitsPerSecond: stats.speed,
                contactDps: stats.contactDps,
                state: .pursue,
                stateTicks: 0,
                spawnTick: tick,
                nextSpecialTick: tick,
                lockPosition: nil,
                encounterId: "extraction",
                awareness: .aware
            )
        )
        return true
    }

    mutating func emitExposure(_ resolution: ExposureState.Resolution, tick: UInt64) {
        for change in resolution.changes {
            events.emit(
                tick: tick,
                phase: 13,
                type: .exposureChanged,
                payload: [
                    "before": .integer(Int64(change.before)),
                    "after": .integer(Int64(change.after)),
                    "reason": .string(change.reason.rawValue)
                ]
            )
        }
        if resolution.stateAfter != resolution.stateBefore {
            events.emit(
                tick: tick,
                phase: 14,
                type: .detectionStateChanged,
                payload: [
                    "before": .string(resolution.stateBefore.rawValue),
                    "after": .string(resolution.stateAfter.rawValue)
                ]
            )
        }
        if resolution.lockdownEnteredThisTick {
            events.emit(
                tick: tick,
                phase: 14,
                type: .lockdownEntered,
                payload: ["reason": .string(resolution.reason.rawValue)]
            )
        }
    }

    mutating func sealTerminal(tick: UInt64) {
        guard state.terminalDigest == nil else { return }
        state.terminalTick = tick
        state.terminalDigest = state.digest()
    }

    mutating func succeed(tick: UInt64) {
        guard state.outcome != .failure, state.outcome != .invalid else { return }
        guard state.outcome != .success else { return }
        state.outcome = .success
        sealTerminal(tick: tick)
        events.emit(
            tick: tick,
            phase: 18,
            type: .runSucceeded,
            payload: ["finalDigest": .string(state.terminalDigest!)]
        )
    }

    mutating func fail(_ reason: FailureReason, tick: UInt64) {
        guard state.outcome != .invalid else { return }
        if state.outcome == .failure { return }
        state.outcome = .failure
        state.failureReason = reason
        sealTerminal(tick: tick)
        events.emit(
            tick: tick,
            phase: 18,
            type: .runFailed,
            payload: ["reason": .string(reason.rawValue)]
        )
    }

    mutating func invalidate(_ code: DiagnosticCode) {
        guard state.outcome == .playing || state.outcome == .upgradeSelectionPending else { return }
        state.outcome = .invalid
        state.diagnostic = code
        sealTerminal(tick: state.tick)
        events.emit(
            tick: state.tick,
            phase: 18,
            type: .diagnosticFailure,
            payload: ["code": .string(code.rawValue)]
        )
    }
}
