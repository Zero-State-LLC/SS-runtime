public enum BossPhase: String, Equatable, Sendable {
    case publicSafety
    case civilLiberties
    case temporarySafeguard
    case independentReview

    public static let receiptOrder: [BossPhase] = [
        .publicSafety,
        .civilLiberties,
        .temporarySafeguard,
        .independentReview
    ]

    public static func canonicalPhasesReached(_ visited: [String]) -> [String] {
        let seen = Set(visited)
        return receiptOrder.map(\.rawValue).filter { seen.contains($0) }
    }

    public var sequence: [BossAttackID] {
        CombatContent.bundled().bossSpec.phases[self]?.sequence ?? []
    }
}

public enum BossAttackID: String, Equatable, Sendable {
    case safetyRationale
    case narrowTailoring
    case temporaryOrder
    case independentReview
}

public struct BossRuntime: Equatable, Sendable {
    public var phase: BossPhase
    public var sequenceIndex: Int
    public var recoveryRemaining: Int
    public var telegraphRemaining: Int
    public var attackRemaining: Int
    public var cooldownRemaining: Int
    public var currentAttack: BossAttackID?
    public var emitterIndex: Int
    public var lockedHeadingMilli: Int?
    public var fieldRemaining: Int
    public var activeEmitter: CaptainEmitter?
    /// The health bands from content (`boss.phases[].minHp`, bosses.md).
    public var bands: BossPhaseBands
    /// Authoritative Captain phase and attack parameters (`boss`, `ADR-001`).
    public var spec: BossSpec

    public var currentPhaseSpec: BossPhaseSpec {
        spec.phases[phase]!
    }

    public var observationNumerator: Int { currentPhaseSpec.observation.numerator }
    public var speedNumerator: Int { currentPhaseSpec.speed.numerator }
    public var contactNumerator: Int { currentPhaseSpec.contact.numerator }
    public var orbitNumerator: Int { currentPhaseSpec.orbit.numerator }

    public init(
        phase: BossPhase = .publicSafety,
        bands: BossPhaseBands,
        spec: BossSpec = CombatContent.bundled().bossSpec
    ) {
        self.phase = phase
        self.bands = bands
        self.spec = spec
        sequenceIndex = 0
        recoveryRemaining = spec.initialDelay
        telegraphRemaining = 0
        attackRemaining = 0
        cooldownRemaining = 0
        currentAttack = nil
        emitterIndex = 0
        lockedHeadingMilli = nil
        fieldRemaining = 0
        activeEmitter = nil
    }

    public mutating func syncPhase(hp: Int) -> (before: BossPhase, after: BossPhase)? {
        let before = phase
        let next = bands.phase(hp: hp)
        guard next != before else { return nil }
        phase = next
        sequenceIndex = 0
        recoveryRemaining = spec.transitionRecovery
        telegraphRemaining = 0
        attackRemaining = 0
        cooldownRemaining = 0
        currentAttack = nil
        lockedHeadingMilli = nil
        fieldRemaining = 0
        activeEmitter = nil
        return (before, next)
    }

    public mutating func retireField() {
        fieldRemaining = 0
        activeEmitter = nil
        currentAttack = nil
        telegraphRemaining = 0
        attackRemaining = 0
    }
}

public enum BossSystem {
    public static func step(
        boss: inout EnemyBody,
        runtime: inout BossRuntime,
        player: PlayerBody,
        tick: UInt64,
        emitters: [CaptainEmitter],
        solids: [(id: String, box: AABB)],
        allocator: inout EntityAllocator,
        projectiles: inout [ProjectileBody],
        exposurePulse: inout Int?,
        playerDamage: inout Int,
        events: inout EventBuffer,
        baseSpeed: Int,
        baseContact: Int,
        bounds: AABB,
        courtLockdown: Bool = false
    ) {
        if let transition = runtime.syncPhase(hp: boss.integrity), boss.alive {
            retireBossProjectiles(&projectiles)
            events.emit(
                tick: tick,
                phase: 16,
                type: .bossPhaseChanged,
                primary: boss.id,
                payload: [
                    "before": .string(transition.before.rawValue),
                    "after": .string(transition.after.rawValue),
                    "remainingIntegrity": .integer(Int64(boss.integrity))
                ]
            )
        }

        applyLocomotion(boss: &boss, runtime: runtime, player: player, baseSpeed: baseSpeed, bounds: bounds, solids: solids)
        boss.contactDps = runtime.currentPhaseSpec.contact.scale(baseContact)

        let tempOrder = runtime.spec.attacks.temporaryOrder
        if runtime.fieldRemaining > 0 {
            runtime.fieldRemaining -= 1
            if runtime.fieldRemaining % tempOrder.pulseInterval == 0,
               let emitter = runtime.activeEmitter,
               playerInField(emitter, player: player, solids: solids)
            {
                exposurePulse = tempOrder.exposure
            }
            if runtime.fieldRemaining == 0 {
                runtime.activeEmitter = nil
            }
        }

        if runtime.recoveryRemaining > 0 {
            runtime.recoveryRemaining -= 1
            return
        }
        if runtime.attackRemaining > 0 {
            runtime.attackRemaining -= 1
            if runtime.attackRemaining == 0 {
                runtime.currentAttack = nil
            }
        }
        if runtime.telegraphRemaining > 0 {
            runtime.telegraphRemaining -= 1
            if runtime.telegraphRemaining == 0, let attack = runtime.currentAttack {
                resolve(
                    attack,
                    boss: boss,
                    runtime: &runtime,
                    player: player,
                    emitters: emitters,
                    solids: solids,
                    allocator: &allocator,
                    projectiles: &projectiles,
                    exposurePulse: &exposurePulse,
                    playerDamage: &playerDamage
                )
                events.emit(
                    tick: tick,
                    phase: 16,
                    type: .bossAttackStarted,
                    primary: boss.id,
                    payload: [
                        "attackId": .string(attack.rawValue),
                        "phaseId": .string(runtime.phase.rawValue)
                    ]
                )
            }
            return
        }
        if runtime.cooldownRemaining > 0 {
            // bosses.md § Court Lockdown (D-109): while Lockdown holds in the
            // Court the cooldown counts down faster. Telegraphs are unchanged.
            let step = courtLockdown ? Self.courtLockdownCooldownStep : 1
            runtime.cooldownRemaining = max(0, runtime.cooldownRemaining - step)
            return
        }
        let sequence = runtime.currentPhaseSpec.sequence
        let attack = sequence[runtime.sequenceIndex % sequence.count]
        runtime.currentAttack = attack
        runtime.sequenceIndex += 1
        let attacks = runtime.spec.attacks
        switch attack {
        case .safetyRationale:
            runtime.telegraphRemaining = attacks.safetyRationale.telegraph
        case .narrowTailoring:
            runtime.telegraphRemaining = attacks.narrowTailoring.telegraph
        case .temporaryOrder:
            runtime.telegraphRemaining = attacks.temporaryOrder.telegraph
        case .independentReview:
            runtime.telegraphRemaining = attacks.independentReview.telegraph
        }
    }

    /// bosses.md § Court Lockdown (D-109).
    public static let courtLockdownCooldownStep = 2

    public static func observationAmount(base: Int, numerator: Int, signalJammer: Bool) -> Int {
        observationAmount(
            base: base,
            ratio: BossRatio(numerator: numerator, denominator: 100),
            signalJammer: signalJammer
        )
    }

    public static func observationAmount(base: Int, ratio: BossRatio, signalJammer: Bool) -> Int {
        var amount = Int64(ratio.scale(base))
        if signalJammer {
            amount = IntMath.divHalfAway(
                amount * Int64(ExposureState.jammerPulseRatio.numerator),
                Int64(ExposureState.jammerPulseRatio.denominator)
            )
        }
        return Int(amount)
    }

    public static func independentReviewLanes(toPlayerMilli: Int, laneCount: Int = 6) -> [Int] {
        let count = max(2, laneCount)
        let stepMilli = 360_000 / count
        var lanes = (0..<count).map { MilliDeg.normalize($0 * stepMilli) }
        let nearest = lanes.enumerated().min { lhs, rhs in
            let ld = MilliDeg.absDelta(lhs.element, toPlayerMilli)
            let rd = MilliDeg.absDelta(rhs.element, toPlayerMilli)
            if ld != rd { return ld < rd }
            return lhs.offset < rhs.offset
        }!.offset
        lanes.remove(at: nearest)
        return lanes
    }

    public static func playerInField(
        _ emitter: CaptainEmitter,
        player: PlayerBody,
        solids: [(id: String, box: AABB)]
    ) -> Bool {
        Collision.pointInCone(
            origin: emitter.position.asQ8,
            point: player.position,
            headingMilli: emitter.headingMilliDegrees,
            halfFieldMilli: emitter.fieldAngleMilliDegrees / 2,
            rangeUnits: emitter.rangeUnits
        ) && Collision.lineOfFireClear(from: emitter.position.asQ8, to: player.position, solids: solids)
    }

    public static func retireBossProjectiles(_ projectiles: inout [ProjectileBody]) {
        for i in projectiles.indices where projectiles[i].kind == .bossBolt {
            projectiles[i].alive = false
        }
    }

    /// Canonical velocity vector for a boss bolt fired along `headingMilli` at `speed` units/s.
    public static func boltVelocity(headingMilli: Int, speed: Int) -> VecQ8 {
        let unit = Cordic.headingUnit(milliDegrees: headingMilli)
        let speedQ8 = Steering.speedQ8(speed)
        return VecQ8(
            x: Q8(raw: IntMath.mulDivHalfAway(Int64(unit.x), speedQ8, Int64(Cordic.q15))),
            y: Q8(raw: IntMath.mulDivHalfAway(Int64(unit.y), speedQ8, Int64(Cordic.q15)))
        )
    }

    private static func applyLocomotion(
        boss: inout EnemyBody,
        runtime: BossRuntime,
        player: PlayerBody,
        baseSpeed: Int,
        bounds: AABB,
        solids: [(id: String, box: AABB)]
    ) {
        let phaseSpec = runtime.currentPhaseSpec
        let speedUnits = phaseSpec.speed.scale(baseSpeed)
        let speed = Steering.speedQ8(speedUnits)
        // D-118: without a body-clear line to the Player, the Captain follows
        // the shortest clear path round the solids, and drops its orbit while
        // it does.
        let (target, routing) = CaptainPath.approach(
            from: boss.position, to: player.position, radius: boss.radius, bounds: bounds, solids: solids
        )
        let dx = target.x.raw - boss.position.x.raw
        let dy = target.y.raw - boss.position.y.raw
        let mag = IntMath.isqrt(dx * dx + dy * dy)
        if mag == 0 {
            boss.velocity = .zero
            return
        }
        var cx = IntMath.mulDivHalfAway(dx, Q8.scale, mag)
        var cy = IntMath.mulDivHalfAway(dy, Q8.scale, mag)
        let orbit = routing ? 0 : phaseSpec.orbit.numerator
        if orbit != 0 {
            let even = boss.id.raw.isMultiple(of: 2)
            var px = even ? cy : 0 &- cy
            var py = even ? 0 &- cx : cx
            if orbit < 0 {
                px = 0 &- px
                py = 0 &- py
            }
            let ratio = Int64(orbit < 0 ? -orbit : orbit)
            let denom = Int64(phaseSpec.orbit.denominator)
            cx += IntMath.divHalfAway(px * ratio, denom)
            cy += IntMath.divHalfAway(py * ratio, denom)
        }
        let combined = IntMath.isqrt(cx * cx + cy * cy)
        if combined == 0 {
            boss.velocity = .zero
            return
        }
        boss.velocity = VecQ8(
            x: Q8(raw: IntMath.mulDivHalfAway(cx, speed, combined)),
            y: Q8(raw: IntMath.mulDivHalfAway(cy, speed, combined))
        )
    }

    private static func resolve(
        _ attack: BossAttackID,
        boss: EnemyBody,
        runtime: inout BossRuntime,
        player: PlayerBody,
        emitters: [CaptainEmitter],
        solids: [(id: String, box: AABB)],
        allocator: inout EntityAllocator,
        projectiles: inout [ProjectileBody],
        exposurePulse: inout Int?,
        playerDamage: inout Int
    ) {
        let attacks = runtime.spec.attacks
        switch attack {
        case .safetyRationale:
            let spec = attacks.safetyRationale
            let heading = Cordic.atan2Milli(
                y: player.position.y.raw - boss.position.y.raw,
                x: player.position.x.raw - boss.position.x.raw
            )
            runtime.lockedHeadingMilli = heading
            runtime.cooldownRemaining = spec.cooldown
            if Collision.pointInCone(
                origin: boss.position,
                point: player.position,
                headingMilli: heading,
                halfFieldMilli: spec.halfAngleMilli,
                rangeUnits: spec.range
            ) && Collision.lineOfFireClear(from: boss.position, to: player.position, solids: solids) {
                playerDamage = spec.damage
            }
        case .narrowTailoring:
            let spec = attacks.narrowTailoring
            let heading = Cordic.atan2Milli(
                y: player.position.y.raw - boss.position.y.raw,
                x: player.position.x.raw - boss.position.x.raw
            )
            for offset in spec.angles {
                fire(
                    from: boss.position,
                    headingMilli: MilliDeg.normalize(heading + offset),
                    speed: spec.speed,
                    radius: spec.radius,
                    lifetime: spec.lifetime,
                    damage: spec.damage,
                    owner: boss.id,
                    allocator: &allocator,
                    projectiles: &projectiles
                )
            }
            runtime.cooldownRemaining = spec.cooldown
        case .temporaryOrder:
            let spec = attacks.temporaryOrder
            if !emitters.isEmpty {
                let emitter = emitters[runtime.emitterIndex % emitters.count]
                runtime.emitterIndex = (runtime.emitterIndex + 1) % emitters.count
                runtime.activeEmitter = emitter
                runtime.fieldRemaining = spec.active
            }
            runtime.cooldownRemaining = spec.cooldown
        case .independentReview:
            let spec = attacks.independentReview
            let toPlayer = Cordic.atan2Milli(
                y: player.position.y.raw - boss.position.y.raw,
                x: player.position.x.raw - boss.position.x.raw
            )
            for lane in independentReviewLanes(toPlayerMilli: toPlayer, laneCount: spec.lanes) {
                fire(
                    from: boss.position,
                    headingMilli: lane,
                    speed: spec.speed,
                    radius: spec.radius,
                    lifetime: spec.lifetime,
                    damage: spec.damage,
                    owner: boss.id,
                    allocator: &allocator,
                    projectiles: &projectiles
                )
            }
            runtime.cooldownRemaining = spec.cooldown
        }
    }

    private static func fire(
        from: VecQ8,
        headingMilli: Int,
        speed: Int,
        radius: Int,
        lifetime: Int,
        damage: Int,
        owner: EntityID,
        allocator: inout EntityAllocator,
        projectiles: inout [ProjectileBody]
    ) {
        let velocity = boltVelocity(headingMilli: headingMilli, speed: speed)
        projectiles.append(
            ProjectileBody(
                id: allocator.next(),
                ownerId: owner,
                kind: .bossBolt,
                position: from + velocity,
                previous: from,
                velocity: velocity,
                radius: radius,
                damage: damage,
                cameraDamage: 0,
                age: 1,
                lifetime: lifetime,
                distanceTravelledQ8: IntMath.isqrt(velocity.lengthSquaredRaw),
                maxTravelQ8: Int64(10_000) * Q8.scale,
                hitEntityIds: [],
                alive: true
            )
        )
    }
}
