extension Simulation {
    mutating func fireCivicPulseIfNeeded(tick: UInt64, solids: [(id: String, box: AABB)]) {
        guard tick >= Targeting.firstOpportunity, tick % UInt64(Targeting.cadence) == 0 else { return }
        guard state.civicPool.liveCount < Targeting.activeCeiling else { return }
        guard let target = Targeting.select(
            player: state.player,
            enemies: state.enemies,
            cameras: state.cameras,
            solids: solids,
            unawarePatrolRange: state.content.patrol.sightUnits
        ) else { return }

        if state.cameras.contains(where: { $0.entityId == target.0 && $0.isDamageable }) {
            state.tutorial.noteCameraTargetable()
        }

        let targetVelocity: VecQ8
        if let enemy = state.enemies.first(where: { $0.id == target.0 }) {
            targetVelocity = enemy.velocity
        } else {
            targetVelocity = .zero
        }
        let velocity = Targeting.aimVelocity(from: state.player.position, to: target.1, targetVelocity: targetVelocity)
        let id = state.allocator.next()
        let projectile = ProjectileBody(
            id: id,
            ownerId: state.player.id,
            kind: .civicPulse,
            position: state.player.position + velocity,
            previous: state.player.position,
            velocity: velocity,
            radius: Targeting.projectileRadius,
            damage: Targeting.enemyDamage,
            cameraDamage: Targeting.cameraDamage,
            age: 1,
            lifetime: Targeting.projectileLifetime,
            distanceTravelledQ8: IntMath.isqrt(velocity.lengthSquaredRaw),
            maxTravelQ8: Int64(Targeting.maxTravel) * Q8.scale,
            hitEntityIds: [],
            alive: true,
            targetCameraId: state.cameras.contains { $0.entityId == target.0 } ? target.0 : nil
        )
        guard state.civicPool.checkout(projectile) else { return }
        state.projectiles.append(projectile)
        events.emit(
            tick: tick,
            phase: 7,
            type: .weaponFired,
            primary: id,
            secondary: target.0,
            payload: [
                "weaponId": .string("civicPulse"),
                "targetEntityId": .string(target.0.decimalString)
            ]
        )
        combatFeedback.shot = .init(projectile: id, origin: state.player.position, velocity: velocity)
        state.lastPulseTick = tick
    }

    mutating func moveProjectilesAndCollectHits(tick: UInt64) {
        // Compact projectiles retired on earlier ticks before advancing live ones,
        // keeping post-step inspection of just-retired bolts intact while bounding array size.
        state.projectiles.removeAll { !$0.alive }
        for i in state.projectiles.indices where state.projectiles[i].alive {
            if state.projectiles[i].age > 1 {
                state.projectiles[i].previous = state.projectiles[i].position
                state.projectiles[i].position = state.projectiles[i].position + state.projectiles[i].velocity
                state.projectiles[i].distanceTravelledQ8 += IntMath.isqrt(state.projectiles[i].velocity.lengthSquaredRaw)
            }
            state.projectiles[i].age += 1
            let pos = state.projectiles[i].position
            if pos.x.raw < 0 || pos.y.raw < 0
                || pos.x.raw > Int64(state.arena.boundsUnits.maxX) * Q8.scale
                || pos.y.raw > Int64(state.arena.boundsUnits.maxY) * Q8.scale
                || state.projectiles[i].age > state.projectiles[i].lifetime
                || state.projectiles[i].distanceTravelledQ8 > state.projectiles[i].maxTravelQ8
            {
                retireProjectile(at: i)
            }
        }
        _ = tick
    }

    mutating func resolveDamage(tick: UInt64, solids: [(id: String, box: AABB)]) -> Set<EntityID> {
        // Ordering lives in `DamageHit` so CB-005 through CB-007 can be tested
        // as the rule. `isCamera` was carried on every hit and read by nothing —
        // the loop below dispatches by looking the target up in `enemies` and
        // then `cameras` — so it is gone rather than left to mislead.
        var hits: [DamageHit] = []
        for (pIndex, projectile) in state.projectiles.enumerated() where projectile.alive {
            var wallT: Int64?
            // D-085: a shot at a Camera is not stopped by that Camera's own mount.
            let ownMount = projectile.targetCameraId.flatMap { id in
                state.cameras.first { $0.entityId == id }?.mountSolidId
            }
            for solid in solids where solid.id != ownMount {
                if let entry = Collision.segmentEntryTime(projectile.previous, projectile.position, box: solid.box) {
                    wallT = min(wallT ?? entry, entry)
                }
            }
            if let wallT {
                hits.append(DamageHit(t: wallT, target: EntityID(0), projectile: projectile.id, isWall: true, index: pIndex))
            }
            if projectile.kind == .civicPulse || projectile.kind == .ricochet {
                for enemy in state.enemies where enemy.alive && !projectile.hitEntityIds.contains(enemy.id) {
                    if let t = Collision.sweepCircleTime(
                        from: projectile.previous,
                        to: projectile.position,
                        radius: projectile.radius,
                        target: enemy.position,
                        targetRadius: enemy.radius
                    ) {
                        hits.append(DamageHit(t: t, target: enemy.id, projectile: projectile.id, isWall: false, index: pIndex))
                    }
                }
                for camera in state.cameras where camera.isDamageable && !projectile.hitEntityIds.contains(camera.entityId) {
                    if let t = Collision.sweepCircleTime(
                        from: projectile.previous,
                        to: projectile.position,
                        radius: projectile.radius,
                        target: camera.targetAnchor,
                        targetRadius: camera.hitRadius
                    ) {
                        hits.append(DamageHit(t: t, target: camera.entityId, projectile: projectile.id, isWall: false, index: pIndex))
                    }
                }
            } else if projectile.kind == .sutroBolt || projectile.kind == .bossBolt {
                if let t = Collision.sweepCircleTime(
                    from: projectile.previous,
                    to: projectile.position,
                    radius: projectile.radius,
                    target: state.player.position,
                    targetRadius: PlayerBody.radiusUnits
                ) {
                    hits.append(DamageHit(t: t, target: state.player.id, projectile: projectile.id, isWall: false, index: pIndex))
                }
            }
        }

        hits = DamageHit.ordered(hits)

        var consumed = Set<EntityID>()
        var destroyed = Set<EntityID>()
        var ricochetFrom: [(ProjectileBody, VecQ8, EntityID)] = []

        for hit in hits {
            guard state.projectiles[hit.index].alive, !consumed.contains(hit.projectile) else { continue }
            if hit.isWall {
                retireProjectile(at: hit.index)
                consumed.insert(hit.projectile)
                continue
            }
            if hit.target == state.player.id {
                let projectile = state.projectiles[hit.index]
                applyPlayerDamage(hit.projectile, amount: projectile.damage, tick: tick,
                                  kind: "projectile", owner: projectile.ownerId, sourcePosition: projectile.previous)
                retireProjectile(at: hit.index)
                consumed.insert(hit.projectile)
                continue
            }
            if let eIndex = state.enemies.firstIndex(where: { $0.id == hit.target }) {
                guard state.enemies[eIndex].alive else { continue }
                // D-089 ambush: the first damage to an unaware enemy, in this
                // ordered collection, is multiplied; it is then `struck`, so
                // later hits this tick are normal.
                let dealt = AwarenessSystem.hitDamage(
                    base: state.projectiles[hit.index].damage,
                    awareness: &state.enemies[eIndex].awareness,
                    multiplier: state.content.awareness.ambushDamageMultiplier
                )
                let amount = min(dealt.amount, state.enemies[eIndex].integrity)
                state.enemies[eIndex].integrity -= amount
                state.combat.damageDealt += amount
                events.emit(
                    tick: tick,
                    phase: 9,
                    type: .projectileHit,
                    primary: hit.projectile,
                    secondary: hit.target,
                    payload: [
                        "projectileId": .string(hit.projectile.decimalString),
                        "targetEntityId": .string(hit.target.decimalString),
                        "appliedDamage": .integer(Int64(amount)),
                        "impactXQ8": .integer(state.enemies[eIndex].position.x.raw),
                        "impactYQ8": .integer(state.enemies[eIndex].position.y.raw),
                        "projectileKind": .string(state.projectiles[hit.index].kind == .ricochet ? "ricochet" : "civicPulse")
                    ]
                )
                events.emit(
                    tick: tick,
                    phase: 9,
                    type: .entityDamaged,
                    primary: hit.target,
                    payload: [
                        "entityId": .string(hit.target.decimalString),
                        "amount": .integer(Int64(amount)),
                        "remainingIntegrity": .integer(Int64(state.enemies[eIndex].integrity))
                    ]
                )
                state.projectiles[hit.index].hitEntityIds.append(hit.target)
                let defeated = state.enemies[eIndex].integrity <= 0
                if defeated {
                    killEnemy(at: eIndex, tick: tick)
                }
                // D-113: an enemy hit continues only when it defeats the enemy.
                if state.upgrade.ricochetPulse && state.projectiles[hit.index].kind == .civicPulse
                    && (defeated || !Targeting.ricochetContinuationRequiresEnemyKill) {
                    ricochetFrom.append((state.projectiles[hit.index], state.enemies[eIndex].position, hit.target))
                    consumed.insert(hit.projectile)
                    continue
                }
                retireProjectile(at: hit.index)
                consumed.insert(hit.projectile)
                continue
            }
            if let cIndex = state.cameras.firstIndex(where: { $0.entityId == hit.target }) {
                guard state.cameras[cIndex].isDamageable else {
                    retireProjectile(at: hit.index)
                    consumed.insert(hit.projectile)
                    continue
                }
                let before = state.cameras[cIndex].integrity
                state.cameras[cIndex].integrity -= 1
                state.tutorial.noteCameraImpact()
                events.emit(
                    tick: tick,
                    phase: 9,
                    type: .cameraIntegrityChanged,
                    primary: hit.target,
                    payload: [
                        "cameraId": .string(hit.target.decimalString),
                        "before": .integer(Int64(before)),
                        "after": .integer(Int64(state.cameras[cIndex].integrity))
                    ]
                )
                events.emit(
                    tick: tick,
                    phase: 9,
                    type: .projectileHit,
                    primary: hit.projectile,
                    secondary: hit.target,
                    payload: [
                        "projectileId": .string(hit.projectile.decimalString),
                        "targetEntityId": .string(hit.target.decimalString),
                        "appliedDamage": .integer(1),
                        "impactXQ8": .integer(state.cameras[cIndex].targetAnchor.x.raw),
                        "impactYQ8": .integer(state.cameras[cIndex].targetAnchor.y.raw),
                        "projectileKind": .string(state.projectiles[hit.index].kind == .ricochet ? "ricochet" : "civicPulse")
                    ]
                )
                // camera-destruction.md §7 / upgrades.md: one projectile damages a Camera at most once.
                state.projectiles[hit.index].hitEntityIds.append(hit.target)
                if state.cameras[cIndex].integrity == 0 {
                    destroyed.insert(hit.target)
                    destroyCamera(
                        at: cIndex,
                        projectileKind: state.projectiles[hit.index].kind,
                        projectile: hit.projectile,
                        tick: tick
                    )
                }
                if state.upgrade.ricochetPulse && state.projectiles[hit.index].kind == .civicPulse {
                    ricochetFrom.append((state.projectiles[hit.index], state.cameras[cIndex].targetAnchor, hit.target))
                    consumed.insert(hit.projectile)
                    continue
                }
                retireProjectile(at: hit.index)
                consumed.insert(hit.projectile)
            }
        }

        for (source, origin, excluded) in ricochetFrom {
            spawnRicochet(from: source, origin: origin, excluding: excluded, tick: tick, solids: solids)
        }
        // upgrades.md: continuation resolves after the first hit in the same damage phase.
        if !ricochetFrom.isEmpty {
            destroyed.formUnion(resolveDamage(tick: tick, solids: state.liveSolids))
        }
        return destroyed
    }

    mutating func spawnRicochet(
        from source: ProjectileBody,
        origin: VecQ8,
        excluding: EntityID,
        tick: UInt64,
        solids: [(id: String, box: AABB)]
    ) {
        guard let next = Targeting.ricochetTarget(
            origin: origin,
            excluding: excluding,
            enemies: state.enemies,
            cameras: state.cameras,
            solids: solids
        ) else {
            if let index = state.projectiles.firstIndex(where: { $0.id == source.id }) {
                retireProjectile(at: index)
            }
            return
        }
        var hitEntityIds = source.hitEntityIds
        if !hitEntityIds.contains(excluding) {
            hitEntityIds.append(excluding)
        }
        let range = Int64(Targeting.ricochetRange) * Q8.scale
        let velocity = Targeting.direct(from: origin, to: next.1, speed: Int64(Targeting.projectileSpeedPerTick) * Q8.scale)
        let ricochet = ProjectileBody(
            id: source.id,
            ownerId: source.ownerId,
            kind: .ricochet,
            position: next.1,
            previous: origin,
            velocity: velocity,
            radius: source.radius,
            damage: source.damage,
            cameraDamage: source.cameraDamage,
            age: 1,
            lifetime: Targeting.projectileLifetime,
            distanceTravelledQ8: 0,
            maxTravelQ8: range,
            hitEntityIds: hitEntityIds,
            alive: true,
            targetCameraId: state.cameras.contains { $0.entityId == next.0 } ? next.0 : nil
        )
        if let index = state.projectiles.firstIndex(where: { $0.id == source.id }) {
            state.projectiles[index] = ricochet
            state.civicPool.replace(id: source.id, with: ricochet)
        } else if state.civicPool.checkout(ricochet) {
            state.projectiles.append(ricochet)
        }
        _ = tick
    }

    mutating func retireProjectile(at index: Int) {
        guard state.projectiles.indices.contains(index), state.projectiles[index].alive else { return }
        let projectile = state.projectiles[index]
        state.projectiles[index].alive = false
        if projectile.kind == .civicPulse || projectile.kind == .ricochet {
            state.civicPool.release(id: projectile.id)
        }
    }

    mutating func destroyCamera(
        at index: Int,
        projectileKind: ProjectileKind,
        projectile: EntityID,
        tick: UInt64
    ) {
        let camera = state.cameras[index]
        let before = state.exposure.exposure
        let source = projectileKind == .ricochet ? "ricochet" : "baseProjectile"
        events.emit(
            tick: tick,
            phase: 10,
            type: .cameraDestroyed,
            primary: camera.entityId,
            payload: [
                "cameraId": .string(camera.entityId.decimalString),
                "socketId": .string(camera.socketId),
                "projectileId": .string(projectile.decimalString),
                "wasDetecting": .bool(camera.wasDetecting)
            ]
        )
        state.destructions.append(
            CameraDestructionRecord(
                cameraId: camera.entityId,
                tick: tick,
                housingFamily: camera.housingFamily,
                wasDetectingPlayer: camera.wasDetecting,
                source: source,
                exposureBefore: before,
                exposureAfter: min(1000, before + ExposureState.tamperSpike),
                triggeredLockdown: before + ExposureState.tamperSpike >= 1000 && !state.exposure.lockdownEntered
            )
        )
        if state.destructions.count == CameraObjectiveRules.total && !state.networkBlackout {
            state.networkBlackout = true
            events.emit(
                tick: tick,
                phase: 10,
                type: .allCamerasDestroyed,
                payload: [
                    "destroyedCount": .integer(Int64(CameraObjectiveRules.total)),
                    "totalCount": .integer(Int64(CameraObjectiveRules.total))
                ]
            )
        }
    }

    mutating func killEnemy(at index: Int, tick: UInt64) {
        let enemy = state.enemies[index]
        events.emit(
            tick: tick,
            phase: 10,
            type: .entityDied,
            primary: enemy.id,
            payload: [
                "entityId": .string(enemy.id.decimalString),
                "archetypeId": .string(enemy.archetype.rawValue)
            ]
        )
        state.combat.defeatsByArchetype[enemy.archetype.rawValue, default: 0] += 1
        if let encounter = state.encounters[enemy.encounterId] {
            var updated = encounter
            updated.living = max(0, updated.living - 1)
            state.encounters[enemy.encounterId] = updated
        }
        if enemy.archetype == .improperSearchDaemon {
            state.eliteDefeated = true
            state.eliteGateOpenTick = tick + 60
            // D-109: Lockdown was M-C's climax; the Court starts live at 700.
            state.exposure.releaseForCourt()
            events.emit(
                tick: tick,
                phase: 16,
                type: .eliteDefeated,
                payload: ["eliteId": .string(enemy.archetype.rawValue)]
            )
        }
        if enemy.archetype == .algorithmicModerate {
            state.bossDefeated = true
            state.bossRuntime?.retireField()
            BossSystem.retireBossProjectiles(&state.projectiles)
            events.emit(
                tick: tick,
                phase: 16,
                type: .bossDefeated,
                payload: ["bossId": .string(enemy.archetype.rawValue)]
            )
            if let gate = state.gates.firstIndex(where: { $0.id == "gate-boss-extraction" }) {
                state.gates[gate].closed = false
            }
        }
    }

    /// Every Player Integrity loss, from any source, lands here: contact,
    /// hostile bolts, mines, the Daemon query, and the Captain's attacks.
    ///
    /// D-090 (`player-controller.md` § Damage response): the loss is scaled
    /// by `player.damageTakenPercent` through an exact remainder in
    /// hundredths, so over a run exactly that percentage lands with no
    /// rounding drift. A loss that removes no whole point publishes nothing.
    mutating func applyPlayerDamage(
        _ source: EntityID, amount: Int, tick: UInt64, kind: String = "attack",
        owner: EntityID? = nil, sourcePosition: VecQ8? = nil, contributors: [EntityID]? = nil
    ) {
        let removed = Self.scaleDamageTaken(
            amount,
            percent: state.content.player.damageTakenPercent,
            remainder: &state.player.damageRemainderHundredths
        )
        guard removed > 0 else { return }
        let applied = min(removed, state.player.integrity)
        guard applied > 0 else { return }
        let origin = sourcePosition ?? state.enemies.first(where: { $0.id == source })?.position
        state.player.integrity -= applied
        state.player.damageTaken += applied
        events.emit(
            tick: tick,
            phase: 12,
            type: .playerDamaged,
            primary: state.player.id,
            secondary: source,
            payload: [
                "amount": .integer(Int64(applied)),
                "remainingIntegrity": .integer(Int64(state.player.integrity)),
                "sourceEntityId": .string(source.decimalString),
                "damageKind": .string(kind),
                "ownerEntityId": .string((owner ?? source).decimalString),
                "impactXQ8": .integer(state.player.position.x.raw),
                "impactYQ8": .integer(state.player.position.y.raw),
                "sourceXQ8": origin.map { .integer($0.x.raw) } ?? .null,
                "sourceYQ8": origin.map { .integer($0.y.raw) } ?? .null,
                "contributors": .array((contributors ?? [source]).map { .string($0.decimalString) })
            ]
        )
        if state.player.integrity <= 0 {
            fail(.playerDeath, tick: tick)
        }
    }

    /// `amount × percent` hundredths are added to `remainder`; the whole
    /// points are removed and returned, and the rest (0...99) is carried.
    static func scaleDamageTaken(_ amount: Int, percent: Int, remainder: inout Int) -> Int {
        let hundredths = remainder + max(0, amount) * percent
        remainder = hundredths % 100
        return hundredths / 100
    }

    mutating func resolvePlayerDeathAndContact(tick: UInt64) {
        let applied = EnemySystem.topContactThreats(
            enemies: state.enemies,
            playerPosition: state.player.position
        )
        var dps = 0
        for threat in applied { dps += threat.dps }
        state.player.contactAccumulator += dps
        let points = state.player.contactAccumulator / 60
        state.player.contactAccumulator %= 60
        if points > 0 {
            applyPlayerDamage(applied.first?.id ?? state.player.id, amount: points, tick: tick,
                              kind: "contact", contributors: applied.map(\.id))
        }
        if state.player.integrity <= 0 && state.outcome != .failure && state.outcome != .invalid {
            fail(.playerDeath, tick: tick)
        }

        for i in state.mines.indices {
            state.mines[i].armRemaining = max(0, state.mines[i].armRemaining - 1)
            state.mines[i].lifeRemaining -= 1
        }
        var remainingMines: [MineBody] = []
        for mine in state.mines where mine.lifeRemaining > 0 {
            if mine.armed {
                let r = Int64(mine.radius) * Q8.scale
                if state.player.position.distanceSquared(to: mine.position) <= r * r {
                    applyPlayerDamage(mine.id, amount: mine.damage, tick: tick,
                                      kind: "mine", owner: mine.ownerId, sourcePosition: mine.position)
                    continue
                }
            }
            remainingMines.append(mine)
        }
        state.mines = remainingMines
    }
}
