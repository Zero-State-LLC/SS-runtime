import Foundation
import SurveillanceCore

/// Pure domain + presentation-projector run coordinator (`ADR-005`).
/// Owns `Simulation`, `commandLog`, `CourtSnapshot`, and headless projectors;
/// never imports `SpriteKit` or `UIKit`.
final class GameSession {
    private(set) var simulation: Simulation
    /// Exact post-collision travel, presentation-only; whole-unit counters lose slow analog motion.
    private var playerMovedLastStep: Bool?
    private var cameraHUD = CameraHUDProjector()
    private var heatCaption = HeatCaptionProjector()
    /// D-083 heat caption, derived from the tick's events; nil when none shows.
    private(set) var reinforcementCopy: String?
    /// D-101 quiet-approach tag and captions, read from the authoritative latch.
    private var quietApproach = QuietApproachProjector()
    private(set) var quietFrame = QuietApproachProjector.Frame(tagVisible: true, caption: nil)
    private var audioProjector = AudioProjector()
    /// Hurt, stagger, and defeat clips driven by authoritative events.
    private var reactions = (try? ReactionClipTracker.bundled()) ?? .empty
    /// Last tick's audio projection, consumed by the device layer.
    private(set) var audio = AudioProjection.silent
    /// D-094 on-screen caption stack, fed from each tick's captioned cues.
    private(set) var captionBoard = CaptionBoard()
    var audioSettings: PresentationAudioSettings = .enabled
    var receiptMetadata: PresentationReceiptMetadata = .default
    private(set) var cameraHUDProjection = CameraHUDProjection(
        notchesVisible: false,
        notchFilled: [false, false, false],
        tamperVisible: false,
        tamperCopy: ""
    )
    private(set) var terminalReceiptStored = false
    /// D-088: the last step's authoritative events, for the VFX layer. Read
    /// after the step; never fed back.
    private(set) var lastEvents: [AuthoritativeEvent] = []
    /// D-083 reinforcements granted to waves that started in the last tick.
    private(set) var lastHeatReinforcements = 0
    var moveX: Int16 = 0
    var moveY: Int16 = 0
    var dodgePressed = false
    var pendingUpgradeChoice: UInt8?
    /// `run-shell.md` § 10.2: every command that advanced this run, in tick
    /// order, so a successful run can be stored and replayed as the ghost.
    /// Written after each step; never read back into the simulation.
    private(set) var commandLog: [PlayerCommand] = []
    var damageDiagnosticsEnabled = false
    var damageViewCenter: VecQ8?
    private(set) var damageDiagnostics: [DamageDiagnostic] = []
    private(set) var droppedDamageDiagnostics = 0
    private(set) var latestDamageDiagnostics: [DamageDiagnostic] = []
    /// True once a debug scenario has written authoritative state directly.
    /// Such a run cannot be replayed from its commands, so it is never stored
    /// as a best.
    private(set) var scenarioSeeded = false
    /// D-095 medals and D-097/D-098 feel. Fed after each step; never read by
    /// the simulation.
    private(set) var feel = FeelPassPresenter()
    var use25DCameraSpaceFacing = false
    private var playerSettleStartTick: UInt64?
    private var playerSettleDirection: String?
    private var cachedSnapshot: PresentationSnapshot?

    /// `run-shell.md` § 14 (D-107): the authoritative state after the tick the
    /// Captain activated, kept in memory for its seed only and never written
    /// to disk. Rehearse Court resumes from it.
    struct CourtSnapshot {
        let seed: UInt64
        let simulation: Simulation
        let commandLog: [PlayerCommand]
    }
    private(set) var courtSnapshot: CourtSnapshot?
    /// True once the Captain is active in the current run or rehearsal.
    private(set) var courtReached = false
    /// The tick the Court began in the current run or rehearsal.
    private(set) var courtStartTick: UInt64?
    /// § 14.3: a rehearsal is not a run. It is never archived, stored as a
    /// best, or awarded medals.
    private(set) var isRehearsal = false

    init(simulation: Simulation) { self.simulation = simulation }

    init(seed: UInt64 = 1) {
        do {
            simulation = try Simulation.make(seed: seed)
        } catch {
            preconditionFailure("Bundled simulation init failed: \(error)")
        }
    }

    /// Test-only controlled mutation boundary that invalidates `cachedSnapshot`.
    func withMutableSimulation<T>(_ body: (inout Simulation) throws -> T) rethrows -> T {
        defer { cachedSnapshot = nil }
        return try body(&simulation)
    }

#if DEBUG
    // Opt-in coarse diagnostics only. No clocks or sample accumulation when disabled.
    var benchmarkStepTimingEnabled = false
    private(set) var benchmarkStepTimings: [String: Double] = [:]
#endif

    func step() {
#if DEBUG
        var stageStart = benchmarkStepTimingEnabled ? CFAbsoluteTimeGetCurrent() : 0
        var stageTimes: [String: Double] = [:]
        func markStage(_ name: String) {
            guard benchmarkStepTimingEnabled else { return }
            let now = CFAbsoluteTimeGetCurrent()
            stageTimes[name] = now - stageStart
            stageStart = now
        }
        defer { if benchmarkStepTimingEnabled { benchmarkStepTimings = stageTimes } }
#endif
        let tick = simulation.state.tick + 1
        let diagnosticBefore = damageDiagnosticsEnabled ? simulation.state : nil
        let enemiesBefore = simulation.state.enemies
        let playerPositionBefore = simulation.state.player.position
        feel.willStep(simulation.state)
        let result: TickResult
        var command: PlayerCommand?
        if simulation.state.upgrade.pending {
            if let choice = pendingUpgradeChoice {
                command = PlayerCommand(
                    tick: tick,
                    moveX: 0,
                    moveY: 0,
                    dodgePressed: false,
                    upgradeChoiceIndex: choice
                )
                pendingUpgradeChoice = nil
            }
        } else {
            command = PlayerCommand(
                tick: tick,
                moveX: moveX,
                moveY: moveY,
                dodgePressed: dodgePressed
            )
        }
#if DEBUG
        markStage("commandAndFeelBefore")
#endif
        result = simulation.step(command: command)
#if DEBUG
        markStage("simulation")
#endif
        if simulation.state.tick == tick {
            let movedNow = simulation.state.player.position != playerPositionBefore
            let wasMoving = playerMovedLastStep == true
            playerMovedLastStep = movedNow
            let dir = use25DCameraSpaceFacing
                ? ClipFrameLibrary.cameraSpaceDirection(forFacing: simulation.state.player.facing)
                : ClipFrameLibrary.direction(forFacing: simulation.state.player.facing)
            if wasMoving && !movedNow {
                playerSettleStartTick = simulation.state.tick
                playerSettleDirection = dir
            } else if movedNow || simulation.state.player.dodgeActiveRemaining > 0 || simulation.state.outcome.isTerminal {
                playerSettleStartTick = nil
                playerSettleDirection = nil
            }
        }
        lastEvents = result.events
        latestDamageDiagnostics = diagnosticBefore.map {
            DamageDiagnostic.capture(before: $0, after: simulation.state, events: result.events)
        } ?? []
        for index in latestDamageDiagnostics.indices {
            latestDamageDiagnostics[index].viewCenterBefore = damageViewCenter.map(DamageDiagnostic.Point.init)
        }
        damageDiagnostics.append(contentsOf: latestDamageDiagnostics)
        if damageDiagnostics.count > 512 {
            let excess = damageDiagnostics.count - 512
            droppedDamageDiagnostics += excess
            damageDiagnostics.removeFirst(excess)
        }
        // Log only a command the simulation consumed: one that advanced the
        // tick. A held upgrade gate and a finished run do not advance.
        if let command, simulation.state.tick == tick {
            commandLog.append(command)
        }
        // § 14.2: the Captain is installed on the tick `bossActivated` is
        // emitted, so the first step with a boss runtime is that tick.
        if !courtReached, simulation.state.bossRuntime != nil {
            courtReached = true
            courtStartTick = simulation.state.tick
            if !isRehearsal {
                courtSnapshot = CourtSnapshot(seed: simulation.state.seed, simulation: simulation, commandLog: commandLog)
            }
        }
#if DEBUG
        markStage("diagnosticsAndCommandLog")
#endif
        let reactionDirection = use25DCameraSpaceFacing
            ? ClipFrameLibrary.cameraSpaceDirection(forFacing: simulation.state.player.facing)
            : ClipFrameLibrary.direction(forFacing: simulation.state.player.facing)
        let enemyDirection: (VecQ8) -> String = { velocity in
            if self.use25DCameraSpaceFacing {
                return ClipFrameLibrary.cameraSpaceDirection(forFacing: velocity)
            }
            return ActorClipProjection.direction(for: velocity)
        }
        reactions.ingest(result, previousEnemies: enemiesBefore, currentEnemies: simulation.state.enemies,
                         playerDirection: reactionDirection, enemyDirection: enemyDirection)
#if DEBUG
        markStage("reactions")
#endif
        applyCameraHUD(result)
        lastHeatReinforcements = HeatCaptionProjector.reinforcements(
            events: result.events,
            detection: simulation.state.exposure.detectionState,
            heat: simulation.state.content.heat,
            signalJammer: simulation.state.upgrade.signalJammer
        )
        reinforcementCopy = heatCaption.project(
            tick: result.tick,
            events: result.events,
            detection: simulation.state.exposure.detectionState,
            heat: simulation.state.content.heat,
            signalJammer: simulation.state.upgrade.signalJammer
        )
        quietFrame = quietApproach.project(tick: result.tick, events: result.events, state: simulation.state)
        feel.didStep(events: result.events, enemiesBefore: enemiesBefore, state: simulation.state)
#if DEBUG
        markStage("hudCaptionsQuietFeel")
#endif
        applyAudio(result)
        audio = feel.decorate(audio)
        captionBoard.ingest(tick: result.tick, cues: audio.captionCues)
#if DEBUG
        markStage("audioAndCaptionBoard")
#endif
        cachedSnapshot = nil
        persistTerminalReceiptIfNeeded()
#if DEBUG
        markStage("terminalReceipt")
#endif
    }

    private func persistTerminalReceiptIfNeeded() {
        guard !terminalReceiptStored, simulation.state.outcome.isTerminal else { return }
        if (try? ReceiptStore.persistTerminalReceipt(
            for: simulation.state,
            presentation: receiptMetadata
        )) != nil {
            terminalReceiptStored = true
        }
    }

    func restartRun(seed: UInt64 = 1) {
        do {
            simulation = try Simulation.make(seed: seed)
        } catch {
            preconditionFailure("Bundled simulation init failed: \(error)")
        }
        commandLog = []
        if courtSnapshot?.seed != seed { courtSnapshot = nil }
        isRehearsal = false
        courtReached = false
        courtStartTick = nil
        resetPresentation()
    }

    /// § 14.2: resume from the Court snapshot. False when there is none.
    @discardableResult
    func beginRehearsal() -> Bool {
        guard let snapshot = courtSnapshot else { return false }
        simulation = snapshot.simulation
        commandLog = snapshot.commandLog
        isRehearsal = true
        courtReached = true
        courtStartTick = simulation.state.tick
        resetPresentation()
        // § 14.3: never archived. The receipt guard reads this flag.
        terminalReceiptStored = true
        feel.observe(simulation.state)
        return true
    }

    /// Everything a new run or a rehearsal starts without: presentation
    /// projectors, diagnostics and held input. Authoritative state is set by
    /// the caller.
    private func resetPresentation() {
        cachedSnapshot = nil
        playerMovedLastStep = nil
        playerSettleStartTick = nil
        playerSettleDirection = nil
        damageDiagnostics = []
        latestDamageDiagnostics = []
        droppedDamageDiagnostics = 0
        lastEvents = []
        scenarioSeeded = false
        terminalReceiptStored = false
        audioProjector.reset()
        captionBoard.reset()
        heatCaption.reset()
        reinforcementCopy = nil
        quietApproach.reset()
        quietFrame = QuietApproachProjector.Frame(tagVisible: true, caption: nil)
        feel.reset()
        reactions.reset()
        audio = AudioProjection.silent
        pendingUpgradeChoice = nil
        moveX = 0
        moveY = 0
        dodgePressed = false
    }

    /// audio-haptics-001: presentation projects authoritative events and never
    /// feeds anything back into the simulation.
    private func applyAudio(_ result: TickResult) {
        audio = audioProjector.project(
            tick: result.tick,
            events: result.events,
            world: AudioWorldQuery.from(simulation.state),
            settings: audioSettings,
            lethalWarning: simulation.state.tutorial.lethalWarningPreempts
        )
    }

    private func applyCameraHUD(_ result: TickResult) {
        let state = simulation.state
        let selected = Targeting.select(
            player: state.player,
            enemies: state.enemies,
            cameras: state.cameras,
            solids: state.liveSolids,
            unawarePatrolRange: state.content.patrol.sightUnits
        )
        var query = CameraHUDQuery.none
        if let selected, let camera = state.cameras.first(where: { $0.entityId == selected.0 }) {
            query = CameraHUDQuery(
                targetIntegrity: camera.integrity,
                damageable: camera.isDamageable,
                targeted: true,
                inRange: true,
                damaged: camera.integrity < 3
            )
        }
        cameraHUDProjection = cameraHUD.project(tick: result.tick, events: result.events, query: query)
    }

#if DEBUG
    func seedScenario(_ scenario: String) -> Bool {
        let seeded = simulation.debug_seedScenario(scenario)
        if seeded {
            cachedSnapshot = nil
            scenarioSeeded = true
            playerMovedLastStep = nil
            feel.observe(simulation.state)
        }
        return seeded
    }
#endif

    var snapshot: PresentationSnapshot {
        var aliveEnemies = 0
        for enemy in simulation.state.enemies where enemy.alive {
            aliveEnemies += 1
        }
        if let cachedSnapshot,
           cachedSnapshot.tick == simulation.state.tick,
           cachedSnapshot.outcome == simulation.state.outcome,
           cachedSnapshot.upgradePending == simulation.state.upgrade.pending,
           cachedSnapshot.playerIntegrity == simulation.state.player.integrity,
           cachedSnapshot.enemies.count == aliveEnemies,
           cachedSnapshot.camerasDestroyed == simulation.state.destructions.count
        {
            return cachedSnapshot
        }
        var built = PresentationSnapshot(simulation.state)
        if use25DCameraSpaceFacing {
            let pDir = ClipFrameLibrary.cameraSpaceDirection(forFacing: simulation.state.player.facing)
            built.playerDirection = pDir
            built.player.direction = pDir
            var velocityById: [EntityID: VecQ8] = [:]
            velocityById.reserveCapacity(aliveEnemies)
            for enemy in simulation.state.enemies where enemy.alive {
                velocityById[enemy.id] = enemy.velocity
            }
            for idx in built.enemies.indices {
                if let vel = velocityById[built.enemies[idx].id] {
                    built.enemies[idx].direction = ClipFrameLibrary.cameraSpaceDirection(forFacing: vel)
                }
            }
        }
        if let moved = playerMovedLastStep,
           built.playerClipId == "player_idle" || built.playerClipId == "player_move" {
            built.playerClipId = moved ? "player_move" : "player_idle"
        }
        built.combatFeedback = simulation.combatFeedback
        reactions.apply(to: &built)
        // D-125: play `player_settle` for its authored 0.375s (23-tick) window
        // on move -> idle transition in 2.5D play when no hurt reaction overrides it.
        if use25DCameraSpaceFacing,
           built.playerClipId == "player_idle",
           built.playerReactionClipId == nil,
           let settleStart = playerSettleStartTick,
           built.tick >= settleStart,
           built.tick - settleStart < 23
        {
            let dir = playerSettleDirection ?? built.playerDirection
            built.playerReactionClipId = "player_settle"
            built.playerReactionOccurrence = ClipOccurrence(direction: dir, startTick: settleStart)
        }
        cachedSnapshot = built
        return built
    }
}
