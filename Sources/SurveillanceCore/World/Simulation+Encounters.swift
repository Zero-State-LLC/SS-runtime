extension Simulation {
    mutating func advanceEncounters(tick: UInt64, forceLockdown: inout Bool) {
        if tick == 1 { spawnPatrols(tick: tick) }
        if state.bossRuntime != nil, !state.bossDefeated {
            lockAuthorityCourtRearGates()
        }
        for trigger in state.arena.encounterTriggers {
            let id = trigger.encounterId ?? trigger.id
            if id == "improperSearchDaemon" {
                if state.encounters["M-A"]?.completed == true,
                   state.encounters["M-B"]?.completed == true,
                   state.encounters["M-C"]?.completed == true,
                   !state.eliteDefeated,
                   !state.enemies.contains(where: { $0.archetype == .improperSearchDaemon }),
                   trigger.aabb.contains(VecI(x: state.player.position.x.unitsTruncated, y: state.player.position.y.unitsTruncated))
                {
                    spawnElite(tick: tick)
                }
                continue
            }
            if id == "algorithmicModerate" {
                if state.eliteDefeated,
                   !state.bossDefeated,
                   !state.enemies.contains(where: { $0.archetype == .algorithmicModerate }),
                   trigger.aabb.contains(VecI(x: state.player.position.x.unitsTruncated, y: state.player.position.y.unitsTruncated))
                {
                    spawnBoss(tick: tick)
                }
                continue
            }
            guard var runtime = state.encounters[id], !runtime.activated else { continue }
            if trigger.aabb.contains(VecI(x: state.player.position.x.unitsTruncated, y: state.player.position.y.unitsTruncated)) {
                runtime.activated = true
                if id == "M-C" { forceLockdown = true }
                if let spec = state.content.encounters[id], let first = spec.waves.first {
                    (runtime.spawnQueue, runtime.queuedReinforcements) = waveQueue(first, encounter: id)
                    runtime.nextSpawnTick = tick + UInt64(first.delay)
                    events.emit(
                        tick: tick,
                        phase: 15,
                        type: .waveStarted,
                        payload: ["encounterId": .string(id), "waveId": .string(first.id)]
                    )
                }
                closeForwardGate(for: id)
                state.encounters[id] = runtime
            }
        }

        for id in EncounterDirector.encounterOrder {
            guard var runtime = state.encounters[id], runtime.activated, !runtime.completed else { continue }
            if !runtime.spawnQueue.isEmpty, tick >= runtime.nextSpawnTick {
                if runtime.deferTicks >= SpawnFairness.timeoutTicks {
                    invalidate(.spawnFairnessTimeout)
                } else {
                    // Reinforcements are the queue's tail (D-083).
                    let reinforcement = runtime.spawnQueue.count <= runtime.queuedReinforcements
                    let archetype = runtime.spawnQueue.removeFirst()
                    if spawnEnemy(archetype, encounter: id, tick: tick, heatReinforcement: reinforcement) {
                        if reinforcement { runtime.queuedReinforcements -= 1 }
                        runtime.spawned += 1
                        runtime.living += 1
                        runtime.deferTicks = 0
                        let interval = state.content.encounters[id]?.waves[runtime.waveIndex].interval ?? 30
                        runtime.nextSpawnTick = tick + UInt64(interval)
                    } else {
                        runtime.spawnQueue.insert(archetype, at: 0)
                        runtime.deferTicks += SpawnFairness.retryIntervalTicks
                        runtime.nextSpawnTick = tick + UInt64(SpawnFairness.retryIntervalTicks)
                    }
                }
            }
            if runtime.spawnQueue.isEmpty, runtime.living == 0, let spec = state.content.encounters[id] {
                if runtime.waveIndex + 1 < spec.waves.count {
                    runtime.waveIndex += 1
                    let wave = spec.waves[runtime.waveIndex]
                    (runtime.spawnQueue, runtime.queuedReinforcements) = waveQueue(wave, encounter: id)
                    runtime.nextSpawnTick = tick + UInt64(wave.delay)
                    events.emit(
                        tick: tick,
                        phase: 15,
                        type: .waveStarted,
                        payload: ["encounterId": .string(id), "waveId": .string(wave.id)]
                    )
                } else if runtime.spawned >= spec.totals {
                    runtime.completed = true
                    events.emit(
                        tick: tick,
                        phase: 15,
                        type: .mobEncounterCompleted,
                        payload: ["encounterId": .string(id)]
                    )
                    if id == "M-A" {
                        state.upgrade.pending = true
                        state.outcome = .upgradeSelectionPending
                        state.tutorial.noteMobAComplete()
                    }
                }
            }
            state.encounters[id] = runtime
        }
    }

    /// Phase 5's opening (D-089): the Detection State resolved after the
    /// previous tick, the previous tick's damage, sight, then a one-hop ally
    /// alert, in ascending entity ID. Publishes `enemyAlerted` and returns the
    /// alerted IDs.
    ///
    /// Kept out of `step` on purpose. Debug builds give every temporary in a
    /// function its own stack slot, and older toolchains reuse almost none of
    /// them: CI's Swift 6.1 needed over 512 KB for a single damage tick once
    /// this block was inline, against about 96 KB with Swift 6.3, and crashed
    /// Swift Testing's 512 KB worker threads with SIGBUS (SS-runtime #104).
    @inline(never)
    mutating func resolveAwareness(tick: UInt64, solids: [(id: String, box: AABB)]) -> Set<EntityID> {
        let alerts = AwarenessSystem.resolve(
            enemies: &state.enemies,
            player: state.player.position,
            detection: state.exposure.detectionState,
            spec: state.content.awareness,
            solids: solids,
            patrol: state.content.patrol
        )
        for alert in alerts {
            events.emit(
                tick: tick,
                phase: 5,
                type: .enemyAlerted,
                primary: alert.entityId,
                payload: [
                    "entityId": .string(alert.entityId.decimalString),
                    "cause": .string(alert.cause.rawValue)
                ]
            )
        }
        return Set(alerts.map(\.entityId))
    }

    /// D-091 (EN-024): every `patrols` member spawns unaware at its first
    /// waypoint in the first tick's spawn phase, in route order. No spawn
    /// fairness applies: the waypoints are authored and validated.
    @inline(never)
    mutating func spawnPatrols(tick: UInt64) {
        for (index, route) in state.arena.patrols.enumerated() {
            guard let stats = state.content.standardEnemies[route.archetype] else { continue }
            let id = state.allocator.next()
            state.enemies.append(
                PatrolSystem.member(
                    route: route,
                    index: index,
                    id: id,
                    stats: stats,
                    integrityPercent: state.content.patrol.integrityPercent,
                    tick: tick,
                    nextSpecialTick: Self.firstSpecialTick(stats: stats, spawnTick: tick)
                )
            )
        }
    }

    /// The tick of a standard enemy's first special attack, read from its
    /// `combat-content` ability block (`ADR-001`).
    static func firstSpecialTick(stats: StandardEnemyStats, spawnTick tick: UInt64) -> UInt64 {
        tick + UInt64(stats.firstSpecialDelay ?? 0)
    }

    func waveQueue(_ wave: WaveSpec, encounter: String) -> (queue: [ArchetypeID], reinforcements: Int) {
        let heat = state.content.heat
        let added = heat.reinforcements(
            encounter: encounter, state: state.exposure.detectionState, signalJammer: state.upgrade.signalJammer
        )
        return (flatten(wave.members) + repeatElement(heat.reinforcementArchetype, count: added), added)
    }

    func flatten(_ members: [WaveMember]) -> [ArchetypeID] {
        var result: [ArchetypeID] = []
        for member in members {
            result.append(contentsOf: repeatElement(member.archetype, count: member.count))
        }
        return result
    }

    mutating func spawnEnemy(
        _ archetype: ArchetypeID,
        encounter: String,
        tick: UInt64,
        heatReinforcement: Bool = false
    ) -> Bool {
        guard let stats = state.content.standardEnemies[archetype] else { return false }
        guard let sockets = state.arena.enemySpawnSockets[encounter] else { return false }
        let closed = Set(state.gates.filter(\.closed).map(\.id))
        let mounts = state.cameras.map { camera in
            AABB(
                center: camera.position,
                halfSize: VecI(x: camera.mountCollisionRadius, y: camera.mountCollisionRadius)
            )
        }
        guard let socket = SpawnFairness.select(
            sockets: sockets,
            player: state.player.position,
            heading: state.player.facing,
            archetypeRadius: stats.radius,
            manifest: state.arena,
            closedGateIDs: closed,
            extraSolids: mounts,
            lethalVolumes: lethalVolumes()
        ) else { return false }
        let id = state.allocator.next()
        let nextSpecial = Self.firstSpecialTick(stats: stats, spawnTick: tick)
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: archetype,
                position: VecI(x: socket.x, y: socket.y).asQ8,
                velocity: .zero,
                integrity: stats.hp,
                radius: stats.radius,
                speedUnitsPerSecond: stats.speed,
                contactDps: stats.contactDps,
                state: .pursue,
                stateTicks: 0,
                spawnTick: tick,
                nextSpecialTick: nextSpecial,
                lockPosition: nil,
                encounterId: encounter,
                // D-089 spawning: the Detection State resolved after the
                // previous tick (encounters run before this tick's Exposure
                // resolution), the encounter, and whether it is heat.
                awareness: state.content.awareness.spawnsAware(
                    archetype: archetype,
                    encounter: encounter,
                    state: state.exposure.detectionState,
                    heatReinforcement: heatReinforcement
                ) ? .aware : .unaware
            )
        )
        return true
    }

    func lethalVolumes() -> [SpawnFairness.LethalVolume] {
        var volumes: [SpawnFairness.LethalVolume] = []
        for mine in state.mines where mine.lifeRemaining > 0 {
            volumes.append(SpawnFairness.LethalVolume(center: mine.position, radius: mine.radius))
        }
        for enemy in state.enemies where enemy.alive {
            switch enemy.state {
            case .telegraph, .resolve, .charge, .fire, .throwMine,
                 .queryTelegraph, .queryResolve, .dashTelegraph, .dash:
                if let stats = state.content.standardEnemies[enemy.archetype] {
                    if let pulse = stats.pulse {
                        volumes.append(SpawnFairness.LethalVolume(center: enemy.position, radius: pulse.range))
                    }
                    if stats.charge != nil {
                        volumes.append(
                            SpawnFairness.LethalVolume(
                                center: enemy.lockPosition ?? enemy.position,
                                radius: enemy.radius
                            )
                        )
                    }
                    if let mine = stats.mine, let mark = enemy.lockPosition {
                        volumes.append(SpawnFairness.LethalVolume(center: mark, radius: mine.radius))
                    }
                }
                for marker in enemy.queryMarkers {
                    volumes.append(
                        SpawnFairness.LethalVolume(center: marker, radius: DaemonQuery.circleRadius)
                    )
                }
            default:
                break
            }
        }
        return volumes
    }

    mutating func spawnElite(tick: UInt64) {
        let spawn = state.arena.eliteSpawn
        let id = state.allocator.next()
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: .improperSearchDaemon,
                position: VecI(x: spawn.x, y: spawn.y).asQ8,
                velocity: .zero,
                integrity: state.content.eliteHP,
                radius: state.content.eliteRadius,
                speedUnitsPerSecond: state.content.eliteSpeed,
                contactDps: state.content.eliteContactDps,
                state: .pursue,
                stateTicks: state.content.eliteCycle.pursuitTicks,
                spawnTick: tick,
                nextSpecialTick: tick + UInt64(state.content.eliteSpawnDelay),
                lockPosition: nil,
                encounterId: "elite"
            )
        )
        events.emit(tick: tick, phase: 16, type: .eliteActivated, payload: ["eliteId": .string(ArchetypeID.improperSearchDaemon.rawValue)])
    }

    mutating func spawnBoss(tick: UInt64) {
        let spawn = state.arena.bossSpawn
        let id = state.allocator.next()
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: .algorithmicModerate,
                position: VecI(x: spawn.x, y: spawn.y).asQ8,
                velocity: .zero,
                integrity: state.content.bossHP,
                radius: state.content.bossRadius,
                speedUnitsPerSecond: state.content.bossSpeed,
                contactDps: state.content.bossContactDps,
                state: .pursue,
                stateTicks: 0,
                spawnTick: tick,
                nextSpecialTick: tick + UInt64(state.content.bossInitialDelay),
                lockPosition: nil,
                encounterId: "boss"
            )
        )
        state.bossPhase = "publicSafety"
        state.phasesReached = ["publicSafety"]
        state.bossRuntime = BossRuntime(bands: state.content.bossPhaseBands, spec: state.content.bossSpec)
        events.emit(tick: tick, phase: 16, type: .bossActivated, payload: ["bossId": .string(ArchetypeID.algorithmicModerate.rawValue)])
        events.emit(
            tick: tick,
            phase: 16,
            type: .bossPhaseChanged,
            payload: [
                "before": .null,
                "after": .string("publicSafety"),
                "remainingIntegrity": .integer(Int64(state.content.bossHP))
            ]
        )
        if let gate = state.gates.firstIndex(where: { $0.id == "gate-mc-forward" }) {
            state.gates[gate].closed = true
        }
        lockAuthorityCourtRearGates()
        applyCourtThreshold()
    }

    /// D-127: seal Authority Court rear routes (`gate-mc-forward` and
    /// `gate-elite-forward`) once the Player's circle clears `gate-elite-forward`
    /// eastward into `Z-06`, preventing kiting the Captain back into `Z-05`.
    mutating func lockAuthorityCourtRearGates() {
        let playerCircle = Circle(center: state.player.position, radiusUnits: PlayerBody.radiusUnits)
        for gateId in ["gate-mc-forward", "gate-elite-forward"] {
            guard let index = state.gates.firstIndex(where: { $0.id == gateId }),
                  !state.gates[index].closed else { continue }
            let box = state.gates[index].box
            if gateId == "gate-elite-forward" {
                guard state.player.position.x.unitsTruncated > box.maxX + PlayerBody.radiusUnits,
                      !playerCircle.penetrates(box) else { continue }
            } else if playerCircle.penetrates(box) {
                continue
            }
            state.gates[index].closed = true
        }
    }

    /// Captain Court threshold (D-096, bosses.md, BO-020/BO-021): on the
    /// `bossActivated` tick, ordered after the activation in phase 16, the
    /// Player is raised to at least `courtThresholdRestorePercent` of
    /// `player.integrity` and never lowered. It is a restore, not damage:
    /// `damageTaken` and the damage remainder are untouched, and the receipt
    /// records it as `player.integrityRestored`.
    ///
    /// Kept out of `step` for the same debug-stack reason as
    /// `resolveAwareness` (SS-runtime #104).
    @inline(never)
    mutating func applyCourtThreshold() {
        // D-101: a quiet approach raises the floor.
        let player = state.content.player
        let target = state.exposure.quietApproach ? player.courtQuietIntegrity : player.courtThresholdIntegrity
        let floor = min(target, state.player.maxIntegrity)
        guard state.player.isAlive, state.player.integrity < floor else { return }
        state.player.integrityRestored += floor - state.player.integrity
        state.player.integrity = floor
    }

    mutating func closeForwardGate(for encounter: String) {
        guard let id = ArenaReachability.forwardGateID(for: encounter),
              let index = state.gates.firstIndex(where: { $0.id == id }) else { return }
        let box = state.gates[index].box
        if Circle(center: state.player.position, radiusUnits: PlayerBody.radiusUnits).penetrates(box) {
            return
        }
        state.gates[index].closed = true
    }
}
