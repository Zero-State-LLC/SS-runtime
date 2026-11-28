extension Simulation {
    mutating func testing_armUpgradeSelection() {
        state.upgrade.pending = true
        state.outcome = .upgradeSelectionPending
    }

    mutating func testing_selectUpgrade(_ upgrade: UpgradeID) {
        state.upgrade.selected = upgrade
        state.upgrade.pending = false
        state.outcome = .playing
    }

    mutating func testing_setQuietApproach(_ value: Bool) {
        state.exposure.quietApproach = value
    }

    mutating func testing_setPlayerIntegrity(_ value: Int) {
        state.player.integrity = min(max(0, value), state.player.maxIntegrity)
    }

    /// D-119 digest check. The flag is presentation. Flipping it must not
    /// change `digest()`.
    mutating func testing_setLethalWarning(_ value: Bool) {
        state.tutorial.lethalWarningPreempts = value
    }

    mutating func testing_setEnemyCombat(
        _ id: EntityID,
        ai: EnemyAIState? = nil,
        stateTicks: Int? = nil,
        contactDps: Int? = nil,
        queryMarkers: [VecQ8]? = nil
    ) {
        guard let index = state.enemies.firstIndex(where: { $0.id == id }) else { return }
        if let ai { state.enemies[index].state = ai }
        if let stateTicks { state.enemies[index].stateTicks = stateTicks }
        if let contactDps { state.enemies[index].contactDps = contactDps }
        if let queryMarkers { state.enemies[index].queryMarkers = queryMarkers }
    }

    mutating func testing_keepOnlyCamera(at index: Int, integrity: Int) {
        for i in state.cameras.indices {
            state.cameras[i].integrity = i == index ? integrity : 0
        }
    }

    mutating func testing_injectHostileBolt(kind: ProjectileKind = .sutroBolt, damage: Int = 10) {
        let pos = state.player.position
        let projectile = ProjectileBody(
            id: state.allocator.next(),
            ownerId: EntityID(0),
            kind: kind,
            position: pos,
            previous: pos,
            velocity: .zero,
            radius: 6,
            damage: damage,
            cameraDamage: 0,
            age: 2,
            lifetime: 90,
            distanceTravelledQ8: 0,
            maxTravelQ8: Int64(10_000) * Q8.scale,
            hitEntityIds: [],
            alive: true
        )
        state.projectiles.append(projectile)
    }

    mutating func testing_installBoss(integrity: Int? = nil) {
        guard !state.enemies.contains(where: { $0.archetype == .algorithmicModerate }) else { return }
        let spawn = state.arena.bossSpawn
        let id = state.allocator.next()
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: .algorithmicModerate,
                position: VecI(x: spawn.x, y: spawn.y).asQ8,
                velocity: .zero,
                integrity: integrity ?? state.content.bossHP,
                radius: state.content.bossRadius,
                speedUnitsPerSecond: state.content.bossSpeed,
                contactDps: state.content.bossContactDps,
                state: .pursue,
                stateTicks: 0,
                spawnTick: state.tick,
                nextSpecialTick: state.tick + UInt64(state.content.bossInitialDelay),
                lockPosition: nil,
                encounterId: "boss"
            )
        )
        state.bossPhase = BossPhase.publicSafety.rawValue
        state.phasesReached = [BossPhase.publicSafety.rawValue]
        state.bossRuntime = BossRuntime(bands: state.content.bossPhaseBands, spec: state.content.bossSpec)
    }

    mutating func testing_insertMine(at position: VecI, armRemaining: Int, radius: Int = 40) {
        state.mines.append(
            MineBody(
                id: state.allocator.next(),
                ownerId: EntityID(1),
                position: position.asQ8,
                armRemaining: armRemaining,
                lifeRemaining: 300,
                radius: radius,
                damage: 15
            )
        )
    }

    mutating func testing_beginBossTelegraph(_ attack: BossAttackID, remaining: Int) {
        guard var runtime = state.bossRuntime else { return }
        runtime.currentAttack = attack
        runtime.telegraphRemaining = remaining
        runtime.recoveryRemaining = 0
        runtime.attackRemaining = 0
        runtime.cooldownRemaining = 0
        state.bossRuntime = runtime
    }

    mutating func testing_activateBossField(remaining: Int = 180) {
        guard var runtime = state.bossRuntime, let emitter = state.arena.captainCameraEmitters.first else { return }
        runtime.fieldRemaining = remaining
        runtime.activeEmitter = emitter
        runtime.currentAttack = .temporaryOrder
        state.bossRuntime = runtime
    }

    mutating func testing_injectBossBolt() {
        guard let boss = state.enemies.first(where: { $0.archetype == .algorithmicModerate }) else { return }
        let pos = boss.position
        state.projectiles.append(
            ProjectileBody(
                id: state.allocator.next(),
                ownerId: boss.id,
                kind: .bossBolt,
                position: pos,
                previous: pos,
                velocity: .zero,
                radius: 7,
                damage: 8,
                cameraDamage: 0,
                age: 2,
                lifetime: 90,
                distanceTravelledQ8: 0,
                maxTravelQ8: Int64(10_000) * Q8.scale,
                hitEntityIds: [],
                alive: true
            )
        )
    }

    /// D-103: install only preconditions; tests execute the normal tick/damage phase.
    mutating func testing_setCollisionSolids(_ boxes: [AABB], preserveCameras: Bool = false) {
        state.arena.permanentSolids = boxes.enumerated().map { index, box in
            NamedRect(id: "test-wall-\(index)", name: nil, owner: nil, encounterId: nil,
                      center: box.center, halfSize: box.halfSize, initiallyClosed: nil)
        }
        state.gates = []
        if !preserveCameras { state.cameras = [] }
    }

    mutating func testing_injectMovingPulse(from: VecQ8, velocity: VecQ8) {
        testing_injectPulseHitting(position: from)
        guard let index = state.projectiles.indices.last else { return }
        state.projectiles[index].velocity = velocity
        state.civicPool.replace(id: state.projectiles[index].id, with: state.projectiles[index])
    }

    mutating func testing_injectPulseHitting(position: VecQ8) {
        let id = state.allocator.next()
        let projectile = ProjectileBody(
            id: id,
            ownerId: state.player.id,
            kind: .civicPulse,
            position: position,
            previous: position,
            velocity: .zero,
            radius: Targeting.projectileRadius,
            damage: Targeting.enemyDamage,
            cameraDamage: Targeting.cameraDamage,
            age: 2,
            lifetime: 10,
            distanceTravelledQ8: 0,
            maxTravelQ8: Int64(Targeting.maxTravel) * Q8.scale,
            hitEntityIds: [],
            alive: true
        )
        guard state.civicPool.checkout(projectile) else { return }
        state.projectiles.append(projectile)
    }

    /// Primes `id` to the instant before its final completion check: activated,
    /// on its last wave, spawn queue drained, nothing living, every member
    /// spawned. Unlike `testing_completeEncounter`, this deliberately leaves
    /// `completed == false`, so the next `step` runs the real completion branch
    /// in `advanceEncounters` — for M-A, the branch that opens protected upgrade
    /// selection (T700). Sets preconditions only; the transition under test is
    /// performed by production code.
    mutating func testing_primeEncounterForCompletion(_ id: String) {
        guard let spec = state.content.encounters[id], !spec.waves.isEmpty else { return }
        var runtime = state.encounters[id] ?? EncounterRuntime(
            id: id,
            activated: true,
            completed: false,
            waveIndex: 0,
            spawnQueue: [],
            nextSpawnTick: 0,
            deferTicks: 0,
            living: 0,
            spawned: 0,
            cleanupTick: nil
        )
        runtime.activated = true
        runtime.completed = false
        runtime.waveIndex = spec.waves.count - 1
        runtime.spawnQueue = []
        runtime.queuedReinforcements = 0
        runtime.living = 0
        runtime.deferTicks = 0
        runtime.spawned = spec.totals
        state.encounters[id] = runtime
    }

    mutating func testing_completeEncounter(_ id: String) {
        var runtime = state.encounters[id] ?? EncounterRuntime(
            id: id,
            activated: true,
            completed: true,
            waveIndex: 0,
            spawnQueue: [],
            nextSpawnTick: 0,
            deferTicks: 0,
            living: 0,
            spawned: state.content.encounters[id]?.totals ?? 0,
            cleanupTick: nil
        )
        runtime.activated = true
        runtime.completed = true
        runtime.spawned = state.content.encounters[id]?.totals ?? runtime.spawned
        state.encounters[id] = runtime
    }

    mutating func testing_completeMobAndEliteGraph() {
        for id in EncounterDirector.encounterOrder {
            testing_completeEncounter(id)
        }
        state.eliteDefeated = true
    }

    mutating func testing_setGateClosed(id: String, closed: Bool) {
        if let idx = state.gates.firstIndex(where: { $0.id == id }) {
            state.gates[idx].closed = closed
        }
    }

    /// D-109 tests: spawn the Daemon and defeat it through the real defeat
    /// path, which releases the Lockdown latch for the Court.
    mutating func testing_defeatElite() {
        spawnElite(tick: state.tick)
        guard let index = state.enemies.firstIndex(where: { $0.archetype == .improperSearchDaemon && $0.alive }) else {
            return
        }
        state.enemies[index].integrity = 0
        killEnemy(at: index, tick: state.tick)
    }

    /// D-109 tests: the Captain between attacks, with `ticks` of cooldown left.
    mutating func testing_setBossCooldown(_ ticks: Int) {
        guard var runtime = state.bossRuntime else { return }
        runtime.recoveryRemaining = 0
        runtime.telegraphRemaining = 0
        runtime.attackRemaining = 0
        runtime.currentAttack = nil
        runtime.cooldownRemaining = ticks
        state.bossRuntime = runtime
    }

    mutating func testing_defeatBoss() {
        guard let index = state.enemies.firstIndex(where: { $0.archetype == .algorithmicModerate && $0.alive }) else {
            return
        }
        state.enemies[index].integrity = 0
        killEnemy(at: index, tick: state.tick)
    }

    mutating func testing_injectPulseHitting(camera: SelectedCamera) {
        let pos = camera.position.asQ8
        let anchor = camera.targetAnchor
        let dx = anchor.x.raw - pos.x.raw
        let dy = anchor.y.raw - pos.y.raw
        let standOff = VecQ8(
            x: Q8(raw: pos.x.raw + dx + dx / 2),
            y: Q8(raw: pos.y.raw + dy + dy / 2)
        )
        let id = state.allocator.next()
        let projectile = ProjectileBody(
            id: id,
            ownerId: state.player.id,
            kind: .civicPulse,
            position: standOff,
            previous: standOff,
            velocity: .zero,
            radius: Targeting.projectileRadius,
            damage: Targeting.enemyDamage,
            cameraDamage: Targeting.cameraDamage,
            age: 2,
            lifetime: 10,
            distanceTravelledQ8: 0,
            maxTravelQ8: Int64(Targeting.maxTravel) * Q8.scale,
            hitEntityIds: [],
            alive: true
        )
        guard state.civicPool.checkout(projectile) else { return }
        state.projectiles.append(projectile)
    }

    mutating func testing_keepCameras(_ indices: Set<Int>, integrity: Int) {
        for i in state.cameras.indices {
            state.cameras[i].integrity = indices.contains(i) ? integrity : 0
        }
    }

    mutating func testing_relocateCamera(at index: Int, position: VecI, headingMilli: Int) {
        guard state.cameras.indices.contains(index) else { return }
        guard var socket = state.arena.cameraSockets.first(where: { $0.socketId == state.cameras[index].socketId }) else {
            return
        }
        socket.position = position
        socket.headingMilliDegrees = headingMilli
        let geometry = state.arena.standardCameraGeometry
        state.cameras[index].position = position
        state.cameras[index].headingMilliDegrees = headingMilli
        state.cameras[index].fieldOrigin = CameraPlacement.fieldOrigin(socket: socket, geometry: geometry)
        state.cameras[index].targetAnchor = CameraPlacement.targetAnchor(socket: socket, geometry: geometry)
    }

    mutating func testing_destroyCameras() {
        for i in state.cameras.indices {
            state.cameras[i].integrity = 0
        }
    }

    mutating func testing_destroyCameraAtIndex(_ index: Int) {
        guard state.cameras.indices.contains(index), state.cameras[index].isDamageable else { return }
        state.cameras[index].integrity = 0
        destroyCamera(at: index, projectileKind: .civicPulse, projectile: EntityID(0), tick: state.tick + 1)
    }

    mutating func testing_setExtractionRemaining(_ value: Int) {
        state.extraction.remaining = max(0, value)
    }

    mutating func testing_armExtraction() {
        state.extraction.armed = true
    }

    mutating func testing_setExtractionWasInside(_ value: Bool) {
        state.extraction.wasInside = value
    }

    mutating func testing_setPhasesReached(_ phases: [String]) {
        state.phasesReached = phases
    }

    mutating func testing_setExposure(_ value: Int) {
        state.exposure.exposure = value
        state.exposure.peak = max(state.exposure.peak, value)
        state.exposure.detectionState = DetectionState.projected(value)
    }

    mutating func testing_insertEnemy(_ enemy: EnemyBody) {
        state.enemies.append(enemy)
    }

    mutating func testing_completeCombatGraph() {
        for id in EncounterDirector.encounterOrder {
            var runtime = state.encounters[id] ?? EncounterRuntime(
                id: id,
                activated: true,
                completed: true,
                waveIndex: 0,
                spawnQueue: [],
                nextSpawnTick: 0,
                deferTicks: 0,
                living: 0,
                spawned: state.content.encounters[id]?.totals ?? 0,
                cleanupTick: nil
            )
            runtime.activated = true
            runtime.completed = true
            runtime.spawned = state.content.encounters[id]?.totals ?? runtime.spawned
            state.encounters[id] = runtime
        }
        state.eliteDefeated = true
        state.bossDefeated = true
    }

    mutating func testing_spawnInformant(at position: VecI, integrity: Int? = nil, speed: Int? = nil) {
        testing_spawnStandard(.autonomousInformant, at: position, integrity: integrity, speed: speed)
    }

    /// A standard enemy at `position`, aware unless told otherwise, with its
    /// content statistics. Returns its entity ID.
    @discardableResult
    mutating func testing_spawnStandard(
        _ archetype: ArchetypeID,
        at position: VecI,
        integrity: Int? = nil,
        speed: Int? = nil,
        awareness: EnemyAwareness = .aware,
        nextSpecialTick: UInt64 = 0,
        encounter: String = "test"
    ) -> EntityID {
        let stats = state.content.standardEnemies[archetype]!
        let id = state.allocator.next()
        state.enemies.append(
            EnemyBody(
                id: id,
                archetype: archetype,
                position: position.asQ8,
                velocity: .zero,
                integrity: integrity ?? stats.hp,
                radius: stats.radius,
                speedUnitsPerSecond: speed ?? stats.speed,
                contactDps: stats.contactDps,
                state: .pursue,
                stateTicks: 0,
                spawnTick: state.tick,
                nextSpecialTick: nextSpecialTick,
                lockPosition: nil,
                encounterId: encounter,
                awareness: awareness
            )
        )
        return id
    }

    mutating func testing_setEnemyPosition(_ id: EntityID, _ position: VecI) {
        guard let index = state.enemies.firstIndex(where: { $0.id == id }) else { return }
        state.enemies[index].position = position.asQ8
    }

    mutating func testing_setPlayerPosition(_ position: VecI) {
        state.player.position = position.asQ8
    }

    mutating func testing_activateEncounter(_ id: String, spawnQueue: [ArchetypeID]? = nil) {
        guard var runtime = state.encounters[id] else { return }
        runtime.activated = true
        runtime.completed = false
        runtime.waveIndex = 0
        runtime.deferTicks = 0
        runtime.living = 0
        runtime.spawned = 0
        runtime.queuedReinforcements = 0
        if let queue = spawnQueue {
            runtime.spawnQueue = queue
            runtime.nextSpawnTick = state.tick
        } else if let spec = state.content.encounters[id], let first = spec.waves.first {
            runtime.spawnQueue = flatten(first.members)
            runtime.nextSpawnTick = state.tick
        }
        state.encounters[id] = runtime
    }

    mutating func testing_setEncounterSockets(_ id: String, sockets: [ArenaPoint]) {
        state.arena.enemySpawnSockets[id] = sockets
    }

    mutating func testing_obstructEncounterSockets(_ id: String) {
        guard let sockets = state.arena.enemySpawnSockets[id] else { return }
        for socket in sockets {
            let sid = socket.id ?? "\(socket.x)-\(socket.y)"
            state.arena.permanentSolids.append(
                NamedRect(
                    id: "test-obstruct-\(sid)",
                    name: nil,
                    owner: nil,
                    encounterId: nil,
                    center: VecI(x: socket.x, y: socket.y),
                    halfSize: VecI(x: 48, y: 48),
                    initiallyClosed: nil
                )
            )
        }
    }

    /// Empties the pool `testing_fillCivicPool` filled, so injected pulses can
    /// check out again. Placeholder slots only; no live projectile is touched.
    mutating func testing_emptyCivicPool() {
        state.civicPool = ProjectilePool()
    }

    mutating func testing_fillCivicPool(count: Int) {
        for _ in 0..<count {
            let projectile = ProjectileBody(
                id: state.allocator.next(),
                ownerId: state.player.id,
                kind: .civicPulse,
                position: state.player.position,
                previous: state.player.position,
                velocity: .zero,
                radius: Targeting.projectileRadius,
                damage: Targeting.enemyDamage,
                cameraDamage: Targeting.cameraDamage,
                age: 1,
                lifetime: 10_000,
                distanceTravelledQ8: 0,
                maxTravelQ8: Int64(10_000) * Q8.scale,
                hitEntityIds: [],
                alive: true
            )
            guard state.civicPool.checkout(projectile) else { return }
        }
    }

    /// T705: canonical post-M-A upgrade selection through Extraction success with zero Camera destruction.
    @discardableResult
    mutating func testing_completeRunSuccess(upgrade: UpgradeID) -> TickResult {
        testing_completeEncounter("M-A")
        testing_armUpgradeSelection()
        let selectTick = state.tick + 1
        _ = step(
            command: PlayerCommand(
                tick: selectTick,
                moveX: 0,
                moveY: 0,
                dodgePressed: false,
                upgradeChoiceIndex: upgrade.selectionIndex
            )
        )
        testing_completeCombatGraph()
        _ = step(command: .neutral(tick: state.tick + 1))
        let extract = state.arena.extraction.center
        testing_setPlayerPosition(VecI(x: extract.x, y: extract.y))
        var result = TickResult(tick: state.tick, events: [], digest: state.digest(), outcome: state.outcome)
        let countdown = state.arena.extraction.countdownTicks
        for _ in 0..<countdown {
            result = step(command: .neutral(tick: state.tick + 1))
        }
        return result
    }
}

#if DEBUG
extension Simulation {
    /// DEBUG-only scenario seeding for the runtime's own verification harness.
    ///
    /// The objective graph gates the boss behind the elite, and the elite
    /// behind three encounters, so a late-game presentation path cannot be
    /// reached by playing unless the pilot is good enough to clear them. This
    /// puts the simulation into a named legal state so the *renderer* can be
    /// observed there.
    ///
    /// It seeds authoritative state directly, so a run seeded this way is
    /// evidence about presentation only — never about balance, pacing, or the
    /// acceptance gates, which require an actually-played run. Never compiled
    /// into a release build.
    public mutating func debug_seedScenario(_ scenario: String) -> Bool {
        switch scenario {
        case "elite":
            testing_completeEncounter("M-A")
            testing_completeEncounter("M-B")
            testing_completeEncounter("M-C")
            return true
        case "boss":
            testing_completeMobAndEliteGraph()
            testing_installBoss()
            return true
        case "extraction":
            testing_completeCombatGraph()
            testing_armExtraction()
            return true
        case "cameraKill":
            // D-088 evidence: one Camera, one hit from destruction, in the
            // Player's line of fire, so the weapon's first shots kill it.
            debug_placeCameraInLineOfFire(index: 0)
            return true
        case "blackout":
            // D-088 evidence: seven Cameras already down and the eighth one
            // hit from destruction, so a played kill publishes Network Blackout.
            for index in state.cameras.indices.dropFirst() {
                testing_destroyCameraAtIndex(index)
            }
            // Seeding is not a played tick: drop its events rather than
            // publishing seven destructions on tick 1.
            _ = events.publish()
            debug_placeCameraInLineOfFire(index: 0)
            return true
        default:
            return false
        }
    }

    /// Straight above the spawn the line of fire is clear, so the weapon's
    /// first shot (tick 30) kills the Camera a few ticks later.
    private mutating func debug_placeCameraInLineOfFire(index: Int) {
        guard state.cameras.indices.contains(index) else { return }
        let player = VecI(
            x: state.player.position.x.unitsTruncated,
            y: state.player.position.y.unitsTruncated
        )
        testing_relocateCamera(at: index, position: VecI(x: player.x, y: player.y + 130), headingMilli: 90_000)
        state.cameras[index].integrity = 1
    }
}
#endif
