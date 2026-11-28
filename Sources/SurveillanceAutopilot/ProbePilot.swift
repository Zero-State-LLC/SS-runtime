import Foundation
import SurveillanceCore

/// Scripted pilot for the T305 pacing probes, T901 long-replay evidence, and
/// DEBUG `-SSAutopilot run` harness (`ADR-004`).
///
/// Consumes only the public `SurveillanceCore` API (`PresentationSnapshot`,
/// `ArenaManifest`, `ArenaReachability`, `Collision`, `Movement`, `Targeting`,
/// `PatrolSystem`, `CombatContent`, `ExposureState`) and never mutates state.
public struct ProbePilot {
    public struct Profile: Sendable {
        /// How the pilot treats Cameras (D-082, D-083).
        public enum CameraStyle: Sendable {
            /// Ignores Cameras: the T305 policy.
            case indifferent
            /// Routes around Camera fields where a path exists, never walks
            /// at a Camera the weapon would then choose, and breaks line of
            /// sight to recover Exposure before the next wave can start.
            case stealth
            /// Walks at every Camera it passes with a clear line, so the
            /// weapon chooses and destroys it.
            case loud
        }

        public var name: String
        /// The pilot decides from the snapshot this many ticks old.
        public var perceptionDelayTicks: Int
        public var usesDodge: Bool
        public var cameraStyle: CameraStyle

        public init(
            name: String,
            perceptionDelayTicks: Int,
            usesDodge: Bool,
            cameraStyle: CameraStyle = .indifferent
        ) {
            self.name = name
            self.perceptionDelayTicks = perceptionDelayTicks
            self.usesDodge = usesDodge
            self.cameraStyle = cameraStyle
        }

        /// Perfect route knowledge, zero reaction latency, Dodge on close contact.
        public static let competent = Profile(name: "competent", perceptionDelayTicks: 0, usesDodge: true)

        /// Same route knowledge, 250 ms (15-tick) perception latency, never dodges.
        public static let firstRun = Profile(name: "firstRun", perceptionDelayTicks: 15, usesDodge: false)

        /// `competent`, played as a careful run.
        public static let stealth = Profile(name: "stealth", perceptionDelayTicks: 0, usesDodge: true, cameraStyle: .stealth)

        /// `competent`, played as a loud run.
        public static let loud = Profile(name: "loud", perceptionDelayTicks: 0, usesDodge: true, cameraStyle: .loud)
    }

    public struct Command: Equatable, Sendable {
        public var moveX: Int16
        public var moveY: Int16
        public var dodge: Bool

        public init(moveX: Int16 = 0, moveY: Int16 = 0, dodge: Bool = false) {
            self.moveX = moveX
            self.moveY = moveY
            self.dodge = dodge
        }
    }

    public let profile: Profile
    private let arena: ArenaManifest
    private let bounds: AABB

    /// Three simulated minutes on one objective node counts as a stall.
    public static let objectiveTimeoutTicks = 60 * 180
    private var ticksOnObjective = 0
    private var lastObjective: CombatAuthorityNode?
    public var stalled: Bool { ticksOnObjective >= Self.objectiveTimeoutTicks }

    private static let step = ArenaReachability.gridStep
    /// Player radius plus a margin, so paths do not graze corners.
    private static let clearance = 22
    private static let kiteRange = 180
    private static let woundedKiteRange = 300
    private static let woundedIntegrity = 45
    private static let arrivalRadius = 40
    private static let heavyMargin = 100
    private static let fireRange = Targeting.civicPulseRange - 24
    private static let patrolFireRange = CombatContent.bundled().patrol.sightUnits - 16
    private static let replanTicks = 30
    private static let fieldStepCost = 12
    private static let stealthStandoff = CombatContent.bundled().awareness.sightRangeUnits + 32
    private static let wideCone: PatrolSpec = {
        var spec = CombatContent.bundled().patrol
        spec.sightUnits += 48
        spec.sightHalfAngleMilliDegrees = 60_000
        return spec
    }()
    private static let loudReach = 360

    private let cols: Int
    private let rows: Int
    private var walkable: [Bool] = []
    private var walkableSolids: [AABB] = []

    private struct LiveCamera {
        var id: EntityID
        var origin: VecQ8
        var anchor: VecQ8
        var headingMilli: Int
        var halfFieldMilli: Int
        var range: Int
        var mountId: String
    }
    private var liveCameras: [LiveCamera] = []
    private var inField: [Bool] = []
    private var fieldKey: [EntityID] = []
    private var fieldSolids: [AABB] = []
    private var solidPairs: [(id: String, box: AABB)] = []
    private var huntCache: (target: VecI, goal: VecI)?
    private var detourStuckTicks = 0
    private var detourOverrideTicks = 0
    private var lastDetourPosition: VecI?
    private var huntTicks = 0
    private var ambushCache: (key: [VecI], goal: VecI?)?
    private var ambushTicks = 0

    private var hazards: [(center: VecI, radius: Int)] = []
    private var path: [VecI] = []
    private var pathGoal: VecI?
    private var ticksSincePlan = 0
    private var orbitSign = 1
    private var lastPosition: VecI?
    private var stuckTicks = 0
    private var rockAnchor: VecI?
    private var rockTicks = 0
    private var closeInTicks = 0
    private var lastCommandMoved = false
    private static let rockRadius = 16
    private static let rockLimit = 240
    private static let closeInDuration = 120

    public init(profile: Profile, arena: ArenaManifest) {
        self.profile = profile
        self.arena = arena
        bounds = arena.boundsUnits.aabb
        cols = (bounds.maxX - bounds.minX) / Self.step + 1
        rows = (bounds.maxY - bounds.minY) / Self.step + 1
    }

    // MARK: - Decision

    public mutating func command(_ snapshot: PresentationSnapshot) -> Command {
        let command = steer(snapshot)
        lastCommandMoved = command.moveX != 0 || command.moveY != 0
        return command
    }

    private mutating func steer(_ snapshot: PresentationSnapshot) -> Command {
        let command = decide(snapshot)
        guard profile.cameraStyle == .stealth, snapshot.detection != .lockdown else { return command }
        if detourOverrideTicks > 0 {
            detourOverrideTicks -= 1
            return command
        }
        let filtered = withoutChosenCamera(command, snapshot: snapshot)
        let position = VecI(x: snapshot.player.x, y: snapshot.player.y)
        if filtered.moveX != command.moveX || filtered.moveY != command.moveY {
            if let anchor = lastDetourPosition, distance(anchor, position) < 12 {
                detourStuckTicks += 1
            } else {
                detourStuckTicks = 0
                lastDetourPosition = position
            }
            if detourStuckTicks >= 15 {
                detourStuckTicks = 0
                detourOverrideTicks = 60
                return command
            }
        } else if let anchor = lastDetourPosition, distance(anchor, position) >= 12 {
            detourStuckTicks = 0
            lastDetourPosition = position
        }
        return filtered
    }

    private mutating func decide(_ snapshot: PresentationSnapshot) -> Command {
        if snapshot.objectiveNode != lastObjective {
            lastObjective = snapshot.objectiveNode
            ticksOnObjective = 0
        } else {
            ticksOnObjective += 1
        }
        if snapshot.solids != walkableSolids { rebuildGrid(snapshot.solids) }
        solidPairs = Array(zip(snapshot.solidIds, snapshot.solids)).map { (id: $0.0, box: $0.1) }
        refreshCameras(snapshot)

        let position = VecI(x: snapshot.player.x, y: snapshot.player.y)
        hazards = snapshot.mines.map { (VecI(x: $0.x, y: $0.y), $0.radius + PlayerBody.radiusUnits + 8) }
        if let last = lastPosition, distance(last, position) <= 2 { stuckTicks += 1 } else { stuckTicks = 0 }
        lastPosition = position
        if stuckTicks > 20 {
            path = []
            orbitSign = -orbitSign
            stuckTicks = 0
        }

        if let anchor = rockAnchor, distance(anchor, position) < Self.rockRadius, !snapshot.enemies.isEmpty, lastCommandMoved {
            rockTicks += 1
        } else {
            rockAnchor = position
            rockTicks = 0
        }
        if rockTicks > Self.rockLimit {
            rockTicks = 0
            closeInTicks = Self.closeInDuration
        }

        let objective = destination(for: snapshot)
        let holdingExtraction = snapshot.extractionArmed && arena.extraction.aabb.contains(position)
        let solids = Array(zip(snapshot.solidIds, snapshot.solids)).map { (id: $0.0, box: $0.1) }
        cones = snapshot.patrolCones
        let allContacts = snapshot.enemies.map { enemy -> (point: VecI, d: Int, clear: Bool, unaware: Bool, reach: Int) in
            let point = VecI(x: enemy.x, y: enemy.y)
            let clear = Self.clearShot(from: position, to: point, solids: solids)
            let heavy = enemy.role == "improperSearchDaemon" || enemy.role == "algorithmicModerate"
            let reach = enemy.unaware && isPatrolMember(point) ? Self.patrolFireRange : Self.fireRange
            return (point, distance(position, point) - (heavy ? Self.heavyMargin : 0), clear, enemy.unaware, reach)
        }
        let contacts = profile.cameraStyle == .stealth
            ? allContacts.filter { !($0.unaware && isPatrolMember($0.point)) }
            : allContacts
        let nearest = contacts.min { $0.d < $1.d }
        let threats = profile.cameraStyle == .stealth ? contacts.filter { !$0.unaware } : contacts
        let nearestClear = threats.filter(\.clear).min { $0.d < $1.d }
        let hasShot = contacts.contains { $0.clear && $0.d <= $0.reach }
        let kiteRange = snapshot.playerIntegrity <= Self.woundedIntegrity
            ? Self.woundedKiteRange
            : Self.kiteRange

        if let mine = hazards.first(where: { distance($0.center, position) < $0.radius }), !holdingExtraction {
            return escape(from: position, hazard: mine.center)
        }
        if let evade = evasion(position: position, snapshot: snapshot), !holdingExtraction {
            var command = steerOpen(from: position, along: (evade.x, evade.y))
            command.dodge = profile.usesDodge && evade.urgent
            return command
        }
        if snapshot.extractionArmed {
            if holdingExtraction { return Command() }
            return navigate(from: position, to: arena.extraction.center)
        }
        if let threat = nearestClear, threat.d < kiteRange {
            var command = flee(from: position, threat: threat.point, toward: objective)
            command.dodge = profile.usesDodge && threat.d < kiteRange / 2
            return command
        }
        if closeInTicks > 0, let target = nearest {
            closeInTicks -= 1
            if target.d > Targeting.closeEnemyRange { return navigate(from: position, to: target.point) }
        }
        if profile.cameraStyle == .loud, let camera = cameraToDestroy(from: position) {
            return vector(dx: camera.x - position.x, dy: camera.y - position.y)
        }
        if profile.cameraStyle == .stealth, contacts.isEmpty, snapshot.detection != .hidden,
           snapshot.detection != .lockdown,
           snapshot.exposure > Self.hideAbove(camerasDestroyed: snapshot.camerasDestroyed)
        {
            return hide(from: position)
        }
        if profile.cameraStyle == .stealth, contacts.contains(where: \.unaware) {
            let seen = contacts.contains { contact in
                contact.unaware && !isPatrolMember(contact.point) && contact.clear && contact.d <= Self.stealthStandoff
            } || inCone(position)
            if !seen, hasShot { return Command() }
            if let spot = ambushPosition(from: position, snapshot: snapshot, solids: solids) {
                return navigate(from: position, to: spot)
            }
        }
        if let nearest {
            if !hasShot {
                return navigate(from: position, to: firingPosition(from: position, at: nearest.point, reach: nearest.reach) ?? nearest.point)
            }
            return orbit(position: position, around: (nearestClear ?? nearest).point)
        }
        if distance(position, objective) > Self.arrivalRadius {
            return navigate(from: position, to: objective)
        }
        return Command()
    }

    private func destination(for snapshot: PresentationSnapshot) -> VecI {
        if snapshot.extractionArmed { return arena.extraction.center }
        let triggerId: String
        switch snapshot.objectiveNode {
        case .mobA: triggerId = "trigger-M-A"
        case .mobB: triggerId = "trigger-M-B"
        case .mobC: triggerId = "trigger-M-C"
        case .improperSearchDaemon: triggerId = "trigger-elite"
        case .algorithmicModerate: triggerId = "trigger-boss"
        case .extraction: return arena.extraction.center
        }
        return arena.encounterTriggers.first { $0.id == triggerId }?.center ?? arena.extraction.center
    }

    // MARK: - Movement primitives

    private func flee(from position: VecI, threat: VecI, toward objective: VecI) -> Command {
        var best: (score: Double, dx: Int, dy: Int)?
        for (dx, dy) in Self.headings {
            let probe = VecI(x: position.x + dx * 3, y: position.y + dy * 3)
            guard isOpen(probe) else { continue }
            let away = Double(distance(probe, threat))
            let toward = -Double(distance(probe, objective)) * 0.1
            let score = away + toward
            if best == nil || score > best!.score { best = (score, dx, dy) }
        }
        guard let best else { return vector(dx: position.x - threat.x, dy: position.y - threat.y) }
        return vector(dx: best.dx, dy: best.dy)
    }

    private func evasion(position: VecI, snapshot: PresentationSnapshot) -> (x: Double, y: Double, urgent: Bool)? {
        var ex = 0.0
        var ey = 0.0
        var urgent = false
        let px = Double(position.x)
        let py = Double(position.y)
        let body = Double(PlayerBody.radiusUnits + 10)
        for shape in snapshot.telegraphs where shape.kind != .emitterField {
            let unit = Cordic.headingUnit(milliDegrees: shape.headingMilli)
            let ul = (Double(unit.x) * Double(unit.x) + Double(unit.y) * Double(unit.y)).squareRoot()
            guard ul > 0 else { continue }
            let hx = Double(unit.x) / ul
            let hy = Double(unit.y) / ul
            let rx = px - Double(shape.x)
            let ry = py - Double(shape.y)
            let along = rx * hx + ry * hy
            let across = -rx * hy + ry * hx
            guard along > -body, along < Double(shape.rangeUnits) + body else { continue }
            let halfWidth: Double
            if shape.kind == .lane {
                halfWidth = Double(shape.widthUnits) / 2
            } else {
                let half = Double(shape.halfAngleMilli) / 1000 * .pi / 180
                halfWidth = max(0, along) * tan(min(half, 1.4))
            }
            guard abs(across) < halfWidth + body else { continue }
            let side = across >= 0 ? 1.0 : -1.0
            ex += -hy * side
            ey += hx * side
            if shape.remainingTicks <= 3 { urgent = true }
        }
        for shot in snapshot.projectiles where shot.hostile {
            let vx = Double(shot.x - shot.previousX)
            let vy = Double(shot.y - shot.previousY)
            let speedSq = vx * vx + vy * vy
            guard speedSq > 0 else { continue }
            let rx = px - Double(shot.x)
            let ry = py - Double(shot.y)
            let t = (rx * vx + ry * vy) / speedSq
            guard t >= 0, t <= 40 else { continue }
            let mx = rx - vx * t
            let my = ry - vy * t
            let miss = (mx * mx + my * my).squareRoot()
            guard miss < Double(shot.radius) + body else { continue }
            let speed = speedSq.squareRoot()
            let cross = rx * vy - ry * vx
            let side = cross >= 0 ? 1.0 : -1.0
            ex += vy / speed * side
            ey += -vx / speed * side
            if t <= 6 { urgent = true }
        }
        if ex == 0, ey == 0 { return nil }
        return (ex, ey, urgent)
    }

    private func steerOpen(from position: VecI, along direction: (x: Double, y: Double)) -> Command {
        var best: (score: Double, dx: Int, dy: Int)?
        for (dx, dy) in Self.headings {
            let probe = VecI(x: position.x + dx * 3, y: position.y + dy * 3)
            guard isOpen(probe) else { continue }
            let score = Double(dx) * direction.x + Double(dy) * direction.y
            if best == nil || score > best!.score { best = (score, dx, dy) }
        }
        guard let best else { return Command() }
        return vector(dx: best.dx, dy: best.dy)
    }

    private func escape(from position: VecI, hazard: VecI) -> Command {
        var best: (d: Int, dx: Int, dy: Int)?
        for (dx, dy) in Self.headings {
            let probe = VecI(x: position.x + dx * 2, y: position.y + dy * 2)
            guard ArenaReachability.isWalkable(
                probe, radius: PlayerBody.radiusUnits, bounds: bounds, solids: walkableSolids
            ) else { continue }
            let d = distance(probe, hazard)
            if best == nil || d > best!.d { best = (d, dx, dy) }
        }
        guard let best else { return vector(dx: position.x - hazard.x, dy: position.y - hazard.y) }
        return vector(dx: best.dx, dy: best.dy)
    }

    private mutating func orbit(position: VecI, around point: VecI) -> Command {
        for _ in 0..<2 {
            let dx = -(position.y - point.y) * orbitSign
            let dy = (position.x - point.x) * orbitSign
            let magnitude = max(1, Int((Double(dx * dx + dy * dy)).squareRoot()))
            let probe = VecI(x: position.x + dx * 24 / magnitude, y: position.y + dy * 24 / magnitude)
            if isOpen(probe) { return vector(dx: dx, dy: dy) }
            orbitSign = -orbitSign
        }
        return Command()
    }

    // MARK: - Patrol cones (stealth, D-091)

    private var cones: [PatrolCone] = []

    private func isPatrolMember(_ point: VecI) -> Bool {
        cones.contains { $0.x == point.x && $0.y == point.y }
    }

    private func inCone(_ p: VecI) -> Bool {
        let q = p.asQ8
        return cones.contains { cone in
            let origin = VecI(x: cone.x, y: cone.y).asQ8
            return PatrolSystem.inCone(origin: origin, facing: cone.facing, point: q, spec: Self.wideCone)
                && Collision.lineOfFireClear(from: origin, to: q, solids: solidPairs)
        }
    }

    private func avoidingCones(_ command: Command, from position: VecI) -> Command {
        guard profile.cameraStyle == .stealth, !cones.isEmpty, command.moveX != 0 || command.moveY != 0 else {
            return command
        }
        let scale = 12.0 / 32_767.0
        let next = VecI(
            x: position.x + Int((Double(command.moveX) * scale).rounded()),
            y: position.y + Int((Double(command.moveY) * scale).rounded())
        )
        if !inCone(next) { return command }
        if !inCone(position) { return Command(dodge: command.dodge) }
        for (dx, dy) in Self.headings {
            let probe = VecI(x: position.x + dx * 2, y: position.y + dy * 2)
            if isOpen(probe), !inCone(probe) { return vector(dx: dx, dy: dy) }
        }
        return command
    }

    private mutating func navigate(from position: VecI, to goal: VecI) -> Command {
        ticksSincePlan += 1
        if pathGoal.map({ distance($0, goal) > Self.step * 2 }) ?? true
            || path.isEmpty
            || ticksSincePlan >= Self.replanTicks
        {
            path = plan(from: position, to: goal)
            pathGoal = goal
            ticksSincePlan = 0
        }
        while let first = path.first, distance(first, position) <= Self.step, path.count > 1 {
            path.removeFirst()
        }
        guard let waypoint = path.first else {
            return avoidingCones(vector(dx: goal.x - position.x, dy: goal.y - position.y), from: position)
        }
        return avoidingCones(vector(dx: waypoint.x - position.x, dy: waypoint.y - position.y), from: position)
    }

    public static func clearShot(from a: VecI, to b: VecI, solids: [(id: String, box: AABB)]) -> Bool {
        for (dx, dy) in [(0, 0), (2, 2), (-2, 2), (2, -2), (-2, -2)] {
            let from = VecI(x: a.x + dx, y: a.y + dy).asQ8
            let to = VecI(x: b.x - dx, y: b.y + dy).asQ8
            if !Collision.lineOfFireClear(from: from, to: to, solids: solids) { return false }
        }
        return true
    }

    private mutating func firingPosition(from position: VecI, at target: VecI, reach: Int = fireRange) -> VecI? {
        huntTicks += 1
        if let cached = huntCache, distance(cached.target, target) <= Self.step * 2, huntTicks < Self.replanTicks {
            return cached.goal
        }
        huntTicks = 0
        guard let s = nearestWalkable(position) else { return nil }
        var seen = Array(repeating: false, count: cols * rows)
        seen[s] = true
        var queue = [s]
        var head = 0
        let preferUnseen = profile.cameraStyle == .stealth && inField.count == cols * rows
        var goal: VecI?
        var fallback: VecI?
        var fallbackAt = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            let p = point(current % cols, current / cols)
            let d = distance(p, target)
            if d <= reach, d >= min(Self.kiteRange, reach / 2),
               Self.clearShot(from: p, to: target, solids: solidPairs)
            {
                if !preferUnseen || !inField[current] {
                    goal = p
                    break
                }
                if fallback == nil {
                    fallback = p
                    fallbackAt = head
                }
            }
            if fallback != nil, head - fallbackAt > 400 { break }
            for n in neighbours(current) where !seen[n] {
                seen[n] = true
                queue.append(n)
            }
        }
        goal = goal ?? fallback
        huntCache = goal.map { (target: target, goal: $0) }
        return goal
    }

    private mutating func ambushPosition(
        from position: VecI,
        snapshot: PresentationSnapshot,
        solids: [(id: String, box: AABB)]
    ) -> VecI? {
        let targets = snapshot.enemies.filter { !($0.unaware && isPatrolMember(VecI(x: $0.x, y: $0.y))) }
        let enemies = targets.map { VecI(x: $0.x, y: $0.y) }
        let reaches = targets.map { _ in Self.fireRange }
        let unaware = snapshot.enemies.filter { $0.unaware && !isPatrolMember(VecI(x: $0.x, y: $0.y)) }
            .map { VecI(x: $0.x, y: $0.y) }
        let key = enemies.map { VecI(x: $0.x / Self.step, y: $0.y / Self.step) }
        ambushTicks += 1
        if let cached = ambushCache, cached.key == key, ambushTicks < Self.replanTicks {
            return cached.goal
        }
        ambushTicks = 0
        guard let s = nearestWalkable(position) else { return nil }
        var seen = Array(repeating: false, count: cols * rows)
        seen[s] = true
        var queue = [s]
        var head = 0
        let preferUnseen = inField.count == cols * rows
        var goal: VecI?
        var fallback: VecI?
        while head < queue.count, head < 6_000 {
            let current = queue[head]
            head += 1
            let p = point(current % cols, current / cols)
            let hidden = !unaware.contains { u in
                distance(p, u) <= Self.stealthStandoff && Collision.lineOfFireClear(from: p.asQ8, to: u.asQ8, solids: solids)
            } && !inCone(p)
            if hidden, enemies.indices.contains(where: { distance(p, enemies[$0]) <= reaches[$0] && Self.clearShot(from: p, to: enemies[$0], solids: solids) }) {
                if !preferUnseen || !inField[current] {
                    goal = p
                    break
                }
                if fallback == nil { fallback = p }
            }
            for n in neighbours(current) where !seen[n] {
                seen[n] = true
                queue.append(n)
            }
        }
        goal = goal ?? fallback
        ambushCache = (key: key, goal: goal)
        return goal
    }

    // MARK: - Cameras (stealth and loud)

    private mutating func refreshCameras(_ snapshot: PresentationSnapshot) {
        guard profile.cameraStyle != .indifferent else { return }
        liveCameras = snapshot.cameras.filter { $0.integrity > 0 }.compactMap { sprite in
            guard let socket = arena.cameraSockets.first(where: {
                $0.position.x == sprite.x && $0.position.y == sprite.y && $0.headingMilliDegrees == sprite.headingMilli
            }) else { return nil }
            return LiveCamera(
                id: sprite.id,
                origin: CameraPlacement.fieldOrigin(socket: socket, geometry: arena.standardCameraGeometry),
                anchor: CameraPlacement.targetAnchor(socket: socket, geometry: arena.standardCameraGeometry),
                headingMilli: sprite.headingMilli,
                halfFieldMilli: sprite.fieldAngleMilli / 2,
                range: sprite.range,
                mountId: SelectedCamera.mountSolidPrefix + socket.socketId
            )
        }
        guard profile.cameraStyle == .stealth else { return }
        let key = liveCameras.map(\.id)
        guard key != fieldKey || walkableSolids != fieldSolids else { return }
        fieldKey = key
        fieldSolids = walkableSolids
        inField = Array(repeating: false, count: cols * rows)
        for gy in 0..<rows {
            for gx in 0..<cols where walkable[gy * cols + gx] {
                inField[gy * cols + gx] = seen(point(gx, gy))
            }
        }
    }

    private func seen(_ p: VecI) -> Bool {
        let q = p.asQ8
        return liveCameras.contains { camera in
            Collision.pointInCone(
                origin: camera.origin,
                point: q,
                headingMilli: camera.headingMilli,
                halfFieldMilli: camera.halfFieldMilli,
                rangeUnits: camera.range
            ) && Collision.lineOfFireClear(from: camera.origin, to: q, solids: solidPairs)
        }
    }

    private func shotClear(from q: VecQ8, to camera: LiveCamera) -> Bool {
        !solidPairs.contains { $0.id != camera.mountId && Collision.segmentIntersects(q, camera.anchor, box: $0.box) }
    }

    private func cameraToDestroy(from position: VecI) -> VecI? {
        let q = position.asQ8
        let reach = Int64(Self.loudReach) * Q8.scale
        return liveCameras
            .filter {
                q.distanceSquared(to: $0.anchor) <= reach * reach
                    && shotClear(from: q, to: $0)
            }
            .min { q.distanceSquared(to: $0.anchor) < q.distanceSquared(to: $1.anchor) }
            .map { VecI(x: $0.anchor.x.unitsTruncated, y: $0.anchor.y.unitsTruncated) }
    }

    public static func hideAbove(camerasDestroyed: Int) -> Int {
        let floor = ExposureState.tamperFloorPerCamera * camerasDestroyed
        if floor < 200 { return floor }
        if floor < 450 { return max(floor + 24, 400) }
        return Int.max
    }

    private mutating func hide(from position: VecI) -> Command {
        let (cx, cy) = cell(position)
        if !inField[cy * cols + cx], !seen(position) { return Command() }
        guard let s = nearestWalkable(position) else { return Command() }
        var parent = Array(repeating: -1, count: cols * rows)
        parent[s] = s
        var queue = [s]
        var head = 0
        var goal: Int?
        while head < queue.count {
            let current = queue[head]
            head += 1
            if !inField[current], !inHazard(point(current % cols, current / cols)) {
                goal = current
                break
            }
            for n in neighbours(current) where parent[n] == -1 {
                parent[n] = current
                queue.append(n)
            }
        }
        guard let goal else { return Command() }
        return navigate(from: position, to: point(goal % cols, goal / cols))
    }

    private func withoutChosenCamera(_ command: Command, snapshot: PresentationSnapshot) -> Command {
        guard command.moveX != 0 || command.moveY != 0 else { return command }
        let position = VecI(x: snapshot.player.x, y: snapshot.player.y)
        let close = Int64(Targeting.closeEnemyRange)
        let enemyClose = snapshot.enemies.contains {
            let dx = Int64($0.x - position.x)
            let dy = Int64($0.y - position.y)
            return dx * dx + dy * dy <= close * close
        }
        if enemyClose || !choosesCamera(command, at: position) { return command }
        let want = (x: Double(command.moveX), y: Double(command.moveY))
        var best: (score: Double, command: Command)?
        for (dx, dy) in Self.headings {
            let candidate = vector(dx: dx, dy: dy)
            let probe = VecI(x: position.x + dx * 3, y: position.y + dy * 3)
            guard ArenaReachability.isWalkable(
                probe, radius: PlayerBody.radiusUnits, bounds: bounds, solids: walkableSolids
            ), !choosesCamera(candidate, at: position) else { continue }
            let score = Double(dx) * want.x + Double(dy) * want.y
            if best == nil || score > best!.score { best = (score, candidate) }
        }
        guard let best, best.score > 0 else { return Command(dodge: command.dodge) }
        var result = best.command
        result.dodge = command.dodge
        return result
    }

    private func choosesCamera(_ command: Command, at position: VecI) -> Bool {
        let velocity = Movement.displacement(
            from: PlayerCommand(tick: 1, moveX: command.moveX, moveY: command.moveY, dodgePressed: false),
            dodgeActive: false,
            ghostStep: false
        )
        let q = position.asQ8
        return liveCameras.contains { camera in
            Targeting.isChosen(velocity: velocity, from: q, to: camera.anchor)
                && Targeting.inRange(q.distanceSquared(to: camera.anchor))
                && shotClear(from: q, to: camera)
        }
    }

    // MARK: - Grid

    private static let headings = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
        .map { (dx: $0.0 * 8, dy: $0.1 * 8) }

    private mutating func rebuildGrid(_ solids: [AABB]) {
        walkableSolids = solids
        walkable = Array(repeating: false, count: cols * rows)
        for gy in 0..<rows {
            for gx in 0..<cols {
                walkable[gy * cols + gx] = ArenaReachability.isWalkable(
                    point(gx, gy), radius: Self.clearance, bounds: bounds, solids: solids
                )
            }
        }
    }

    private func point(_ gx: Int, _ gy: Int) -> VecI {
        VecI(x: bounds.minX + gx * Self.step, y: bounds.minY + gy * Self.step)
    }

    private func cell(_ p: VecI) -> (Int, Int) {
        let gx = min(max((p.x - bounds.minX + Self.step / 2) / Self.step, 0), cols - 1)
        let gy = min(max((p.y - bounds.minY + Self.step / 2) / Self.step, 0), rows - 1)
        return (gx, gy)
    }

    private func isOpen(_ p: VecI) -> Bool {
        ArenaReachability.isWalkable(p, radius: PlayerBody.radiusUnits, bounds: bounds, solids: walkableSolids)
            && !inHazard(p)
    }

    private func inHazard(_ p: VecI) -> Bool {
        hazards.contains { distance($0.center, p) < $0.radius }
    }

    private func nearestWalkable(_ p: VecI) -> Int? {
        let (cx, cy) = cell(p)
        for r in 0..<8 {
            var best: (clear: Bool, d: Int, index: Int)?
            for gy in max(0, cy - r)...min(rows - 1, cy + r) {
                for gx in max(0, cx - r)...min(cols - 1, cx + r) where walkable[gy * cols + gx] {
                    let q = point(gx, gy)
                    let clear = solidPairs.isEmpty
                        || Collision.lineOfFireClear(from: p.asQ8, to: q.asQ8, solids: solidPairs)
                    let candidate = (clear: clear, d: distance(p, q), index: gy * cols + gx)
                    if let current = best {
                        if (candidate.clear && !current.clear)
                            || (candidate.clear == current.clear && candidate.d < current.d)
                        {
                            best = candidate
                        }
                    } else {
                        best = candidate
                    }
                }
            }
            if let best { return best.index }
        }
        return nil
    }

    private func neighbours(_ current: Int) -> [Int] {
        let cx = current % cols
        let cy = current / cols
        var result: [Int] = []
        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)] {
            let nx = cx + dx
            let ny = cy + dy
            guard nx >= 0, ny >= 0, nx < cols, ny < rows else { continue }
            let n = ny * cols + nx
            guard walkable[n], !inHazard(point(nx, ny)) else { continue }
            if dx != 0, dy != 0, !walkable[cy * cols + nx] || !walkable[ny * cols + cx] { continue }
            result.append(n)
        }
        return result
    }

    private func plan(from start: VecI, to goal: VecI) -> [VecI] {
        guard let s = nearestWalkable(start), let g = nearestWalkable(goal) else { return [] }
        let avoid = profile.cameraStyle == .stealth && inField.count == cols * rows
        if !avoid { return breadthFirst(from: s, to: g) }
        var parent = Array(repeating: -1, count: cols * rows)
        var cost = Array(repeating: Int.max, count: cols * rows)
        parent[s] = s
        cost[s] = 0
        var buckets: [[Int]] = [[s]]
        var d = 0
        search: while d < buckets.count {
            var i = 0
            while i < buckets[d].count {
                let current = buckets[d][i]
                i += 1
                if cost[current] != d { continue }
                if current == g { break search }
                for n in neighbours(current) {
                    let step = avoid && inField[n] ? Self.fieldStepCost : 1
                    let next = d + step
                    guard next < cost[n] else { continue }
                    cost[n] = next
                    parent[n] = current
                    while buckets.count <= next { buckets.append([]) }
                    buckets[next].append(n)
                }
            }
            d += 1
        }
        guard parent[g] != -1 else { return [] }
        var cells: [Int] = []
        var c = g
        while c != s {
            cells.append(c)
            c = parent[c]
        }
        return cells.reversed().map { point($0 % cols, $0 / cols) }
    }

    private func breadthFirst(from s: Int, to g: Int) -> [VecI] {
        var parent = Array(repeating: -1, count: cols * rows)
        parent[s] = s
        var queue = [s]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            if current == g { break }
            for n in neighbours(current) where parent[n] == -1 {
                parent[n] = current
                queue.append(n)
            }
        }
        guard parent[g] != -1 else { return [] }
        var cells: [Int] = []
        var c = g
        while c != s {
            cells.append(c)
            c = parent[c]
        }
        return cells.reversed().map { point($0 % cols, $0 / cols) }
    }

    // MARK: - Math

    private func distance(_ a: VecI, _ b: VecI) -> Int {
        let dx = Double(a.x - b.x)
        let dy = Double(a.y - b.y)
        return Int((dx * dx + dy * dy).squareRoot())
    }

    private func vector(dx: Int, dy: Int) -> Command {
        let magnitude = (Double(dx) * Double(dx) + Double(dy) * Double(dy)).squareRoot()
        guard magnitude > 0 else { return Command() }
        let scale = 32_767.0 / magnitude
        return Command(
            moveX: Int16(max(-32_767, min(32_767, (Double(dx) * scale).rounded()))),
            moveY: Int16(max(-32_767, min(32_767, (Double(dy) * scale).rounded()))),
            dodge: false
        )
    }
}
