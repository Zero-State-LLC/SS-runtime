public struct Simulation: Equatable, Sendable {
    public internal(set) var state: WorldState
    var events = EventBuffer()
    public internal(set) var combatFeedback = CombatFeedbackFrame()
    /// Trigger centres, patrol routes, and the unaware rules, derived once
    /// from the arena and content this run was built with (D-090, D-091).
    let unawareMovement: UnawareMovement

    public init(seed: UInt64, arena: ArenaManifest, content: CombatContent) throws {
        var allocator = EntityAllocator()
        let playerID = allocator.next()
        guard let cameras = CameraPlacement.select(
            sockets: arena.cameraSockets,
            geometry: arena.standardCameraGeometry,
            runSeed: seed,
            allocator: &allocator
        ), CameraPlacement.selectedSetPassesRuntimeAsserts(cameras) else {
            throw ArenaValidationError.cameraPlacement
        }
        var encounters: [String: EncounterRuntime] = [:]
        for id in EncounterDirector.encounterOrder {
            encounters[id] = EncounterRuntime(
                id: id,
                activated: false,
                completed: false,
                waveIndex: 0,
                spawnQueue: [],
                nextSpawnTick: 0,
                deferTicks: 0,
                living: 0,
                spawned: 0,
                cleanupTick: nil
            )
        }
        unawareMovement = UnawareMovement(arena: arena, content: content)
        let gates = arena.gates.map {
            GateState(id: $0.id, closed: $0.initiallyClosed ?? false, box: $0.aabb)
        }
        state = WorldState(
            identity: .current,
            seed: seed,
            clock: SimulationClock(),
            combatRng: .combat(runSeed: seed),
            allocator: allocator,
            outcome: .playing,
            failureReason: nil,
            diagnostic: nil,
            terminalTick: nil,
            terminalDigest: nil,
            player: PlayerBody(
                id: playerID,
                spawn: VecI(x: arena.playerSpawn.x, y: arena.playerSpawn.y),
                integrity: content.player.integrity
            ),
            cameras: cameras,
            enemies: [],
            projectiles: [],
            mines: [],
            exposure: ExposureState(),
            upgrade: UpgradeState(),
            extraction: ExtractionState(remaining: arena.extraction.countdownTicks),
            encounters: encounters,
            gates: gates,
            eliteDefeated: false,
            bossDefeated: false,
            bossPhase: nil,
            phasesReached: [],
            combat: CombatTotals(),
            destructions: [],
            lastPulseTick: 0,
            networkBlackout: false,
            arena: arena,
            content: content,
            tutorial: TutorialState(),
            bossRuntime: nil,
            handedness: .right,
            civicPool: ProjectilePool(),
            eliteGateOpenTick: nil
        )
        events.emit(
            tick: 0,
            phase: 18,
            type: .runStarted,
            payload: ["seed": .unsigned(seed)]
        )
        _ = events.publish()
    }

    public static func make(seed: UInt64) throws -> Simulation {
        try Simulation(seed: seed, arena: ArenaManifest.bundled(), content: .bundled())
    }

    public mutating func restart() {
        do {
            self = try Simulation(seed: state.seed, arena: state.arena, content: state.content)
        } catch {
            preconditionFailure("Simulation restart failed on validated state: \(error)")
        }
    }

    public var isTerminal: Bool {
        state.outcome.isTerminal
    }

    @discardableResult
    public mutating func step(command incoming: PlayerCommand?) -> TickResult {
        combatFeedback = CombatFeedbackFrame()
        if isTerminal {
            return TickResult(tick: state.tick, events: [], lazyState: state, outcome: state.outcome)
        }

        if state.upgrade.pending {
            guard let command = incoming,
                  let index = command.upgradeChoiceIndex,
                  UpgradeID.from(index: index) != nil,
                  command.moveX == 0,
                  command.moveY == 0,
                  command.dodgePressed == false
            else {
                return TickResult(tick: state.tick, events: [], lazyState: state, outcome: .upgradeSelectionPending)
            }
            applyUpgrade(index)
        }

        state.clock.advance()
        let tick = state.tick
        let command: PlayerCommand
        if let incoming {
            if incoming.tick != tick {
                invalidate(.lateOrFutureCommand)
                return finishTick()
            }
            command = incoming
        } else {
            command = .neutral(tick: tick)
        }

        if state.upgrade.pending {
            return TickResult(tick: state.tick, events: [], lazyState: state, outcome: .upgradeSelectionPending)
        }

        let liveSolids = state.liveSolids
        let previousPosition = state.player.position
        Movement.apply(
            player: &state.player,
            command: command,
            tick: tick,
            ghostStep: state.upgrade.ghostStep,
            bounds: state.arena.boundsUnits.aabb,
            solids: liveSolids,
            events: &events
        )
        let displacement = previousPosition.distanceUnits(to: state.player.position)
        state.player.movedUnitsLastTick = displacement
        state.tutorial.noteDisplacement(displacement)

        // Phase 5 begins with awareness (D-089). A separate method, not inline:
        // `step` is one long function, and every inline temporary costs its
        // debug stack frame (see `resolveAwareness`).
        let alertedThisTick = resolveAwareness(tick: tick, solids: liveSolids)

        var fogPulses: [Int] = []
        var enemyPlayerDamage: [(EntityID, Int)] = []
        EnemySystem.step(
            enemies: &state.enemies,
            player: state.player,
            tick: tick,
            content: state.content,
            bounds: state.arena.boundsUnits.aabb,
            solids: liveSolids,
            allocator: &state.allocator,
            projectiles: &state.projectiles,
            mines: &state.mines,
            exposurePulses: &fogPulses,
            playerDamage: &enemyPlayerDamage,
            alertedThisTick: alertedThisTick,
            unaware: unawareMovement
        )
        for (source, amount) in enemyPlayerDamage {
            applyPlayerDamage(source, amount: amount, tick: tick)
        }
        var observationPulses: [Int] = []
        var unmodifiedObservationPulses: [Int] = []
        if var runtime = state.bossRuntime,
           let index = state.enemies.firstIndex(where: { $0.archetype == .algorithmicModerate && $0.alive })
        {
            var pulse: Int?
            var playerDamage = 0
            BossSystem.step(
                boss: &state.enemies[index],
                runtime: &runtime,
                player: state.player,
                tick: tick,
                emitters: state.arena.captainCameraEmitters,
                solids: liveSolids,
                allocator: &state.allocator,
                projectiles: &state.projectiles,
                exposurePulse: &pulse,
                playerDamage: &playerDamage,
                events: &events,
                baseSpeed: state.content.bossSpeed,
                baseContact: state.content.bossContactDps,
                bounds: state.arena.boundsUnits.aabb,
                courtLockdown: state.exposure.lockdownEntered
            )
            state.bossRuntime = runtime
            state.bossPhase = runtime.phase.rawValue
            if !state.phasesReached.contains(runtime.phase.rawValue) {
                state.phasesReached.append(runtime.phase.rawValue)
            }
            if let pulse {
                let ratio = runtime.currentPhaseSpec.observation
                unmodifiedObservationPulses.append(
                    BossSystem.observationAmount(base: pulse, ratio: ratio, signalJammer: false)
                )
                observationPulses.append(
                    BossSystem.observationAmount(
                        base: pulse,
                        ratio: ratio,
                        signalJammer: state.upgrade.signalJammer
                    )
                )
            }
            if playerDamage > 0 {
                applyPlayerDamage(state.enemies[index].id, amount: playerDamage, tick: tick)
            }
        }

        let contacts = Detection.sampleContacts(
            cameras: &state.cameras,
            player: state.player,
            tick: tick,
            solids: liveSolids
        )
        state.tutorial.noteContact(!contacts.isEmpty)
        state.tutorial.lethalWarningPreempts = LethalWarning.isOn(state)
        state.tutorial.lockdownPreempts = state.exposure.lockdownEntered && state.tutorial.phase != .complete
        state.tutorial.extractionPreempts = tutorialExtractionPrompt()
        state.tutorial.notePresentedTick()
        // T1 "Camera in view" is tutorial state, which is authoritative, so it
        // tests the rules' view box rather than the D-094 presentation camera.
        let viewBox = RulesViewport.box(
            player: VecI(x: state.player.position.x.unitsTruncated, y: state.player.position.y.unitsTruncated),
            heading: state.player.facing,
            bounds: state.arena.boundsUnits
        )
        if state.cameras.contains(where: { viewBox.contains($0.position) }) {
            state.tutorial.noteCameraInViewport()
        }

        fireCivicPulseIfNeeded(tick: tick, solids: liveSolids)

        moveProjectilesAndCollectHits(tick: tick)

        let destroyedThisTick = resolveDamage(tick: tick, solids: liveSolids)
        let survivingContacts = contacts.filter { id in
            !destroyedThisTick.contains(id) && state.cameras.contains { $0.entityId == id && $0.isDamageable }
        }

        resolvePlayerDeathAndContact(tick: tick)

        var forceLockdown = false
        if state.outcome != .failure {
            advanceEncounters(tick: tick, forceLockdown: &forceLockdown)
        }

        // T410 / camera-destruction-001 §9: surviving contacts, then ordered Tamper, even on the death tick.
        let tamper = state.destructions.filter { $0.tick == tick }.sorted { $0.cameraId < $1.cameraId }.map { _ in ExposureState.tamperSpike }
        let resolution = state.exposure.resolveTick(
            survivingContactCount: survivingContacts.count,
            tamperAmounts: tamper,
            signalJammer: state.upgrade.signalJammer,
            forceLockdown: forceLockdown,
            // D-084: every Camera destroyed this run, this tick's included.
            destroyedCameras: state.destructions.count,
            // D-102: named pulses participate before final state/latch emission.
            // Preserve their existing suppression on the Player's lethal tick.
            fogPulseAmounts: state.outcome == .failure ? [] : fogPulses,
            observationPulseAmounts: state.outcome == .failure ? [] : observationPulses,
            unmodifiedObservationPulseAmounts: state.outcome == .failure ? [] : unmodifiedObservationPulses
        )
        combatFeedback.jammerReducedExposure = resolution.jammerReducedExposure
        emitExposure(resolution, tick: tick)
        resolveQuietApproach()

        if state.outcome == .failure {
            return finishTick()
        }

        openEliteGateIfDue(tick: tick)

        resolveObjectives(tick: tick)
        resolveExtraction(tick: tick)
        return finishTick()
    }

    public mutating func run(commands: [PlayerCommand], untilTick: UInt64? = nil) -> TickResult {
        var last = TickResult(tick: 0, events: [], digest: state.digest(), outcome: state.outcome)
        var index = 0
        let limit = untilTick ?? (commands.last?.tick ?? 0)
        while !isTerminal && state.tick < limit {
            let nextTick = state.tick + 1
            var command: PlayerCommand?
            if index < commands.count, commands[index].tick == nextTick {
                command = commands[index]
                index += 1
            }
            last = step(command: command)
        }
        return last
    }

    public static func execute(_ envelope: ReplayEnvelope) -> Result<TickResult, ReplayLoadError> {
        switch envelope.identity.compatibility() {
        case .compatible:
            break
        case .incompatible(let expected, let received):
            return .failure(.incompatibleIdentity(expected: expected, received: received))
        }
        do {
            var sim = try Simulation.make(seed: envelope.seed)
            let last = sim.run(commands: envelope.commands, untilTick: envelope.commands.last?.tick)
            if let expected = envelope.expectedFinalDigest, expected != last.digest {
                return .success(
                    TickResult(
                        tick: last.tick,
                        events: last.events,
                        digest: last.digest,
                        outcome: .invalid
                    )
                )
            }
            return .success(last)
        } catch {
            return .failure(.invalidJSON)
        }
    }

    mutating func applyUpgrade(_ index: UInt8) {
        guard let upgrade = UpgradeID.from(index: index) else { return }
        state.upgrade.selected = upgrade
        state.upgrade.pending = false
        state.outcome = .playing
        state.tutorial.noteUpgradeSelected()
        events.emit(
            tick: state.tick,
            phase: 2,
            type: .upgradeSelected,
            payload: [
                "upgradeId": .string(upgrade.rawValue),
                "selectionIndex": .integer(Int64(index))
            ]
        )
    }

    /// hud-tutorial-001: Extraction is a higher safety message and replaces the
    /// tutorial card while it applies — the armed prompt once it opens, and the
    /// prerequisite while the Player is in contact with a still-locked zone.
    func tutorialExtractionPrompt() -> TutorialState.ExtractionPrompt? {
        if state.extraction.armed { return .armed }
        let position = VecI(
            x: state.player.position.x.unitsTruncated,
            y: state.player.position.y.unitsTruncated
        )
        return state.arena.extraction.aabb.contains(position) ? .lockedContact : nil
    }

    mutating func finishTick() -> TickResult {
        let published = events.publish()
        return TickResult(tick: state.tick, events: published, lazyState: state, outcome: state.outcome)
    }
}
