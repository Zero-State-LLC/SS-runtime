import SpriteKit
import SurveillanceCore
import UIKit
import os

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
        simulation = try! Simulation.make(seed: seed)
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
        reactions.ingest(result, previousEnemies: enemiesBefore, currentEnemies: simulation.state.enemies,
                         playerDirection: reactionDirection)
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
        if (try? ReceiptStore.persistTerminalReceipt(for: simulation.state)) != nil {
            terminalReceiptStored = true
        }
    }

    func restartRun(seed: UInt64 = 1) {
        simulation = try! Simulation.make(seed: seed)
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

final class GameScene: SKScene {
    let session: GameSession
    override init(size: CGSize) {
        session = GameSession()
        super.init(size: size)
    }
    init(size: CGSize, session: GameSession) {
        self.session = session
        super.init(size: size)
    }
    required init?(coder: NSCoder) {
        session = GameSession()
        super.init(coder: coder)
    }
    let upgradeSelection = UpgradeSelectionModel()
    /// F-007: the results surface, for SwiftUI's accessible controls.
    let terminalAccessibility = TerminalAccessibilityModel()
    /// hud-tutorial.md / F-013: what VoiceOver announces during play.
    private var spokenHUD = SpokenHUD()
    private let combatFeedbackRenderer = CombatFeedbackRenderer()
    private let instrumentation = RunInstrumentation()
    private let deviceRunTracker = DeviceRunTracker()
    private var terminalEvidenceStored = false
    private var d021CeilingExported = false
    nonisolated(unsafe) private var memoryWarningObserver: NSObjectProtocol?
    nonisolated(unsafe) private var ghostLoadTask: Task<Void, Never>?
    private let renderer = WorldRenderer()

    deinit {
        if let observer = memoryWarningObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        ghostLoadTask?.cancel()
    }
#if DEBUG
    private var isLegacyBenchmarkMode = false

    private func enterLegacyBenchmarkUnprojectedMode() {
        guard !isLegacyBenchmarkMode else { return }
        isLegacyBenchmarkMode = true
        worldScaleNode.yScale = 1.0
        worldRotateNode.zRotation = 0
        renderer.is25DProjected = false
        vfx.is25DProjected = false
        session.use25DCameraSpaceFacing = false
        controller.rotatesTo25DWorld = false
        renderer.reset()
    }

    /// Optional evidence sink; no recording or allocation in ordinary play.
    var benchmarkPlaybackObserver: ((TimeInterval, PresentationSnapshot, VecQ8,
        WorldRenderer.PlayerPlaybackObservation, CGPoint) -> Void)?

    /// BP-007 review parameter; ordinary frame callbacks retain the baseline.
    func refreshBenchmarkOutlines(samplingScale: Int) {
        renderer.syncOutlines(samplingScale: samplingScale, force: true)
    }
    func setBenchmarkFieldContrast(_ style: WorldRenderer.BenchmarkFieldContrast) {
        enterLegacyBenchmarkUnprojectedMode()
        renderer.benchmarkFieldContrast = style
    }

    /// Refresh the shipping presentation without advancing authoritative gameplay.
    func redrawBenchmarkPresentation() { redraw() }

    /// Project this tick's events into the hit VFX without stepping.
    /// `update()` is the only other caller of `vfx.ingest`, and it also steps.
    func ingestBenchmarkEvents() {
        guard !session.lastEvents.isEmpty else { return }
        vfx.ingest(
            tick: session.simulation.state.tick,
            events: session.lastEvents,
            snapshot: session.snapshot,
            heatReinforcements: session.lastHeatReinforcements
        )
    }

    /// Re-present the same authoritative snapshot for a paused visual comparison.
    func refreshBenchmarkPresentation(reducedMotion: Bool) {
        renderer.render(session.snapshot, reducedMotion: reducedMotion)
    }

    /// Install a complete review family once; use the same camera playback policy.
    func installBenchmarkCameraFrames(_ frames: [String: [SKTexture]]) -> Bool {
        enterLegacyBenchmarkUnprojectedMode()
        return renderer.installBenchmarkCameraFrames(frames)
    }

    /// Composition fixture only: no mutation of the simulation or collision map.
    func renderBenchmark(snapshot: PresentationSnapshot, art: BenchmarkReviewArt, center: CGPoint) {
        enterLegacyBenchmarkUnprojectedMode()
        renderer.installBenchmarkArt(art)
        renderer.render(snapshot, reducedMotion: true)
        cameraNode.position = center
        introOverlay.node.isHidden = true
        hud.render(snapshot, cameraHUD: session.cameraHUDProjection, paused: false)
    }
#endif

    /// D-088: effects, hit-stop, and shake. Presentation only.
    private let vfx = VFXRenderer()
    private let worldScaleNode = SKNode()
    private let worldRotateNode = SKNode()
    private let cameraNode = SKCameraNode()
    private var cameraFollow = CameraFollow()
    private var lastDisplayTime: TimeInterval?
    private var displayDelta: TimeInterval = 1.0 / 60
    private var stepAccumulator: TimeInterval = 0
    private let qaEnabled = ProcessInfo.processInfo.arguments.contains("-SSQA")
    private var qaFrames = 0
    private static let qaLog = Logger(subsystem: "com.zer0state.surveillancesurvivor", category: "device-qa")
    private let hud = HUDRenderer()
    /// D-094 Lockdown tint: world layer only, under the HUD.
    private let lockdownTint = LockdownTintLayer()
    /// D-096 court light and boss telegraph countdown rings.
    let court = BossCourtRenderer()
    private let soundEngine = AudioEngine()
    private var controller = TouchController()
    private var projector: HUDProjector?
    var controlLayout: ControlLayout? { hud.controlLayout }
    /// player-controller-001 PC-008: pause creates no simulation ticks.
    private var runPaused = false
    /// Tracks SwiftUI `scenePhase == .active` so an interruption during the D-098
    /// intro automatically raises Pause when the intro finishes (`ADR-002`).
    var sceneIsActive = true
    private struct IdleDrawKey: Equatable {
        var tick: UInt64
        var outcome: RunOutcome
        var upgradePending: Bool
        var runCardPresent: Bool
        var sizeWidth: Int
        var sizeHeight: Int
    }
    private var idleDrawKey: IdleDrawKey?
    /// Raised when the player presses Pause; SwiftUI owns the surface itself.
    var onPauseRequested: (() -> Void)?
    private var settings: PresentationSettings = .defaults
    /// `run-shell.md` § 10.1: the Daily Run this scene is playing. Nil only for
    /// a debug harness run that skipped the title.
    private var dailyRun: DailyRun?
    /// `run-shell.md` § 10.2: the ghost. Presentation only — it owns its own
    /// simulation and nothing flows from it into `session`.
    private var ghost: GhostRun?
    /// Bumped on every run start, so a ghost verified in the background for an
    /// earlier run is never attached to a later one.
    private var ghostGeneration = 0
    /// `run-shell.md` § 11: built once, when the run reaches a terminal outcome.
    private var runCard: RunCard?
    /// The terminal card shown, if any (tests and evidence).
    var currentRunCard: RunCard? { runCard }
    /// `run-shell.md` § 14.1: whether this terminal surface offers Rehearse Court.
    var rehearsalOffered: Bool { hud.rehearsalAvailable }
    /// D-098 intro beat; non-nil and unfinished means no tick may run.
    private(set) var intro: IntroSequence?
    private let introOverlay = IntroOverlay()
    /// D-097 near-miss cone edges, drawn beside the cones.
    private let nearMissEdges = NearMissEdgeLayer()
    /// D-099 world grade, ground only.
    private let gradeLayer = DailyGradeLayer()
    /// D-099 today's look, set with the Daily Run.
    private(set) var flavour: DailyFlavour?
    /// Display frames drawn, for the near-miss pulse. Presentation clock only.
    private var presentationFrame: UInt64 = 0
    /// The live run's tick, for intro evidence and tests.
    var currentTick: UInt64 { session.simulation.state.tick }
#if DEBUG
    /// `-SSHoldIntro <frame>`: hold the intro at that frame for a screenshot.
    private var introHoldFrame: Int?
    private var feelHoldArmed = false
    private var feelHoldSeen = 0
    private var quietLostLogged = false
    private var nearMissLogged = false
#endif
#if DEBUG
    private var autopilot: DebugAutopilot?
    private var frameLogTick: UInt64 = 0
    /// The `--console-pty` stream drops on long runs; the unified log survives,
    /// so a full playthrough stays observable after the pipe closes.
    private static let autopilotLog = Logger(
        subsystem: "com.zer0state.surveillancesurvivor",
        category: "autopilot"
    )
#endif

    override func didMove(to view: SKView) {
        session.damageDiagnosticsEnabled = qaEnabled
        session.use25DCameraSpaceFacing = true
        renderer.is25DProjected = true
        vfx.is25DProjected = true
        controller.rotatesTo25DWorld = true
        AtlasCatalog.shared.preloadIfNeeded()

        backgroundColor = .init(red: 0.055, green: 0.075, blue: 0.10, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.ignoresSiblingOrder = true
        scaleMode = .resizeFill
        updateViewportAndHUD(for: view)

        worldScaleNode.yScale = WorldProjection.groundYScale
        worldRotateNode.zRotation = WorldProjection.groundRotationRadians
        if worldScaleNode.parent == nil { addChild(worldScaleNode) }
        if worldRotateNode.parent == nil { worldScaleNode.addChild(worldRotateNode) }

        if renderer.root.parent == nil { worldRotateNode.addChild(renderer.root) }
        if combatFeedbackRenderer.root.parent == nil { renderer.root.addChild(combatFeedbackRenderer.root) }
        if cameraNode.parent == nil { addChild(cameraNode) }
        camera = cameraNode
        if lockdownTint.node.parent == nil { cameraNode.addChild(lockdownTint.node) }
        if court.lightNode.parent == nil { cameraNode.addChild(court.lightNode) }
        if court.ringLayer.parent == nil { renderer.root.addChild(court.ringLayer) }
        if gradeLayer.node.parent == nil { renderer.root.addChild(gradeLayer.node) }
        if nearMissEdges.node.parent == nil { renderer.root.addChild(nearMissEdges.node) }
        if introOverlay.node.parent == nil { cameraNode.addChild(introOverlay.node) }
        vfx.install(in: worldRotateNode, camera: cameraNode, worldRoot: worldScaleNode)
        hud.root.zPosition = 1000
        if hud.root.parent == nil { cameraNode.addChild(hud.root) }
        view.isMultipleTouchEnabled = true
        if memoryWarningObserver == nil {
            memoryWarningObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.didReceiveMemoryWarningNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.instrumentation.noteMemoryWarning()
                }
            }
        }
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        // `-SSMute` silences a harness run. Verification launches the app dozens
        // of times, and a simulator has no volume control of its own.
        if let flag = arguments.firstIndex(of: "-SSHoldIntro"),
           arguments.index(after: flag) < arguments.endIndex
        {
            introHoldFrame = Int(arguments[arguments.index(after: flag)])
        }
        if arguments.contains("-SSMute") {
            session.audioSettings = PresentationAudioSettings(
                effectsEnabled: false,
                hapticsEnabled: false,
                musicEnabled: false
            )
            soundEngine.settings = session.audioSettings
            soundEngine.mix = AudioEngine.Mix(master: 0, music: 0, effects: 0, haptics: 0)
        }
        // `-SSDaily` plays today's Daily Run seed in a harness run that skips
        // the title, so the Daily Run surfaces can be observed under the pilot.
        if arguments.contains("-SSDaily"), let run = try? DailyRun(day: DailyRun.Day(utc: Date())) {
            beginDailyRun(run)
        }
        autopilot = DebugAutopilot.fromLaunchArguments(arguments, arena: session.simulation.state.arena)
        configureVFXEvidence(arguments)
        // `-SSSeed <scenario>` puts the simulation into a named legal late-game
        // state so the renderer can be observed there. Presentation evidence
        // only: a seeded run says nothing about balance or the acceptance gates.
        if let seedFlag = arguments.firstIndex(of: "-SSSeed"),
           arguments.index(after: seedFlag) < arguments.endIndex
        {
            let scenario = arguments[arguments.index(after: seedFlag)]
            let seeded = session.seedScenario(scenario)
            Self.autopilotLog.notice("seed \(scenario, privacy: .public) -> \(seeded, privacy: .public)")
        }
#endif
        soundEngine.preloadEffects()
        updateViewportAndHUD(for: view)
        redraw()
    }

    override func willMove(from view: SKView) {
        if let observer = memoryWarningObserver {
            NotificationCenter.default.removeObserver(observer)
            memoryWarningObserver = nil
        }
        ghostLoadTask?.cancel()
        ghostLoadTask = nil
        super.willMove(from: view)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if let view { updateViewportAndHUD(for: view) }
    }

    /// Full-bleed `.resizeFill` framing `PresentationCamera.visibleWidth` (704)
    /// world units horizontally while mapping HUD elements cleanly inside safe area.
    private func updateViewportAndHUD(for view: SKView) {
        let viewBounds = view.bounds.size
        let targetSize = viewBounds.width > 0 && viewBounds.height > 0
            ? viewBounds
            : CGSize(width: CGFloat(PresentationCamera.visibleWidth), height: CGFloat(PresentationCamera.visibleHeight))
        if size != targetSize {
            size = targetSize
        }
        let worldScale = CGFloat(PresentationCamera.visibleWidth) / max(1, targetSize.width)
        cameraNode.setScale(worldScale)
        configureHUD(for: view, worldScale: worldScale, viewBounds: targetSize)
    }

    /// Rebuilds the HUD projection whenever the safe rectangle can have changed.
    private func configureHUD(for view: SKView, worldScale: CGFloat? = nil, viewBounds: CGSize? = nil) {
        let bounds = viewBounds ?? (view.bounds.width > 0 && view.bounds.height > 0
            ? view.bounds.size
            : CGSize(width: CGFloat(PresentationCamera.visibleWidth), height: CGFloat(PresentationCamera.visibleHeight)))
        let scale = worldScale ?? (CGFloat(PresentationCamera.visibleWidth) / max(1, bounds.width))
        let cameraVisibleSize = CGSize(
            width: CGFloat(PresentationCamera.visibleWidth),
            height: bounds.height * scale
        )
        let insets = view.safeAreaInsets
        let projector = HUDProjector(
            viewSize: bounds,
            safeInsets: EdgeInsetsPoints(
                top: insets.top,
                left: insets.left,
                bottom: insets.bottom,
                right: insets.right
            ),
            sceneSize: cameraVisibleSize
        )
        self.projector = projector
        idleDrawKey = nil
        renderer.outlineWidthUnits = 1 / projector.pointsPerSceneUnit
        hud.configure(
            projector: projector,
            handedness: settings.handedness,
            hudScale: settings.hudScale
        )
    }

    /// Local setting; excluded from replay authority.
    private var hudScaleSetting: HUDScaleSetting { settings.hudScale }

    /// Applies presentation settings. Nothing here reaches the simulation:
    /// ER-007 requires the digest and receipt to be unchanged by a settings
    /// change, and none of these values is a simulation input.
    func apply(settings: PresentationSettings) {
        let wasGhostEnabled = self.settings.ghostEnabled
        self.settings = settings
        idleDrawKey = nil
        session.audioSettings = settings.audio
        soundEngine.settings = settings.audio
        vfx.settings = settings.vfx
        soundEngine.mix = AudioEngine.Mix(
            master: Float(settings.mix.master) / 100,
            music: Float(settings.mix.music) / 100,
            effects: Float(settings.mix.effects) / 100,
            haptics: Float(settings.mix.haptics) / 100
        )
        hud.pinCameraCounter = settings.pinCameraCounter
        hud.tutorialsEnabled = settings.tutorialsEnabled
        if let view { configureHUD(for: view) }
        // § 10.2: the ghost can be turned off, and back on, from Settings.
        // Only a change to the toggle itself touches it, so moving a slider
        // never restarts a verification in flight.
        if settings.ghostEnabled != wasGhostEnabled {
            if settings.ghostEnabled {
                if !session.simulation.isTerminal { loadGhost() }
            } else {
                ghostLoadTask?.cancel()
                ghostLoadTask = nil
                ghost = nil
                ghostGeneration += 1
            }
        }
    }

    /// `run-shell.md` § 13.1 (D-106): whether leaving the foreground must raise
    /// Pause. Only a run that is ticking: the title, the terminal surface, the
    /// intro and the upgrade selection advance no tick, so they stay as they are.
    var pausesOnInterruption: Bool {
        !runPaused && intro == nil && session.simulation.state.outcome == .playing
    }

    func setPaused(_ paused: Bool) {
        runPaused = paused
        vfx.setRunPaused(paused)
        soundEngine.setSuspended(paused)
        instrumentation.frameTimes.noteDiscontinuity()
        idleDrawKey = nil
        lastDisplayTime = nil
        stepAccumulator = 0
        // Input must not survive a pause boundary.
        //
        // Pause is reached by tapping the Pause control while the other hand may
        // still be holding the stick, and SwiftUI then covers the scene — so the
        // scene is not guaranteed to receive `touchesEnded` for that held touch.
        // Without this the run resumes walking with no finger down, a buffered
        // Dodge fires on the first tick back, and `stickTouch` stays bound to a
        // token that can never end, which makes `began` refuse every future
        // stick press for the rest of the run.
        controller.reset()
    }

    override func update(_ currentTime: TimeInterval) {
        guard !runPaused else { return }
        let firstCallback = lastDisplayTime == nil
        let rawDelta = lastDisplayTime.map { max(0, currentTime - $0) } ?? (1.0 / 60.0)
        lastDisplayTime = currentTime
        displayDelta = min(rawDelta, 1.0 / 30.0)
        // D-088 hit-stop: a frozen frame neither steps the simulation nor
        // redraws the world. No tick, no command, so no digest change.
        if vfx.consumeHitStopFrame() {
            instrumentation.frameTimes.recordFrame(timestamp: currentTime)
            cameraNode.position = vfx.frozenCameraPosition()
            return
        }
        // D-098 intro beat: frames pass, ticks do not. No command is sampled
        // and the simulation is not stepped until it finishes or is skipped.
        if advanceIntroIfRunning() {
            instrumentation.frameTimes.recordFrame(timestamp: currentTime)
            return
        }
        // ADR-002: if the app left the foreground during the intro (where
        // `pausesOnInterruption` is false per RS-028), pause on the exact frame
        // the intro completes before tick 1 can advance.
        if !sceneIsActive, session.simulation.state.outcome == .playing {
            setPaused(true)
            onPauseRequested?()
            return
        }

#if DEBUG
        let hasAutopilot = autopilot != nil
#else
        let hasAutopilot = false
#endif
        let atIdleGate = session.simulation.isTerminal
            || (session.simulation.state.upgrade.pending && session.pendingUpgradeChoice == nil && !hasAutopilot)
        if atIdleGate {
            stepAccumulator = 0
            instrumentation.frameTimes.noteDiscontinuity()
            if session.simulation.isTerminal {
                finishRunIfNeeded()
                persistDeviceEvidenceIfNeeded()
            }
            let key = currentIdleDrawKey()
            if idleDrawKey != key {
                idleDrawKey = key
                redraw()
            }
            return
        }
        idleDrawKey = nil
        instrumentation.frameTimes.recordFrame(timestamp: currentTime)
        if qaEnabled {
            qaFrames += 1
            if qaFrames % 300 == 0 {
                let summary = instrumentation.frameTimes.summarize()
                Self.qaLog.notice("QA device=\(DeviceTelemetrySample.hardwareModel, privacy: .public) tick=\(self.currentTick, privacy: .public) n=\(summary.sampleCount, privacy: .public) p50=\(summary.p50Ms, privacy: .public) p95=\(summary.p95Ms, privacy: .public) p99=\(summary.p99Ms, privacy: .public) worst=\(summary.worstMs, privacy: .public)")
            }
        }

        let tickDuration: TimeInterval = 1.0 / 60.0
        let stepsToRun: Int
        if firstCallback || rawDelta >= 0.25 {
            stepAccumulator = 0
            stepsToRun = 1
        } else {
            stepAccumulator = min(stepAccumulator + rawDelta, tickDuration * 2.5)
            var count = 0
            while stepAccumulator + 1e-6 >= tickDuration, count < 2 {
                stepAccumulator = max(0, stepAccumulator - tickDuration)
                count += 1
            }
            stepsToRun = count
        }

        for _ in 0..<stepsToRun {
            stepAuthoritativeTick()
            if session.simulation.isTerminal || session.simulation.state.upgrade.pending {
                stepAccumulator = 0
                break
            }
        }
        redraw()
        if session.simulation.isTerminal || session.simulation.state.upgrade.pending {
            idleDrawKey = currentIdleDrawKey()
        }
#if DEBUG
        if session.simulation.state.tick % 600 == 0, session.simulation.state.tick != frameLogTick {
            frameLogTick = session.simulation.state.tick
            let frames = instrumentation.frameTimes.summarize()
            Self.autopilotLog.notice(
                "frames tick=\(self.session.simulation.state.tick, privacy: .public) n=\(frames.sampleCount, privacy: .public) p50=\(frames.p50Ms, privacy: .public) p95=\(frames.p95Ms, privacy: .public) p99=\(frames.p99Ms, privacy: .public) worst=\(frames.worstMs, privacy: .public) vfxLive=\(self.vfx.liveEffectCount, privacy: .public) frozen=\(self.vfx.frozenFrames, privacy: .public) freezes=\(self.vfx.freezes, privacy: .public)"
            )
        }
#endif
    }

    private func currentIdleDrawKey() -> IdleDrawKey {
        IdleDrawKey(
            tick: session.simulation.state.tick,
            outcome: session.simulation.state.outcome,
            upgradePending: session.simulation.state.upgrade.pending,
            runCardPresent: runCard != nil,
            sizeWidth: Int(size.width.rounded()),
            sizeHeight: Int(size.height.rounded())
        )
    }

    private func stepAuthoritativeTick() {
#if DEBUG
        if autopilot != nil {
            let snapshot = session.snapshot
            if snapshot.upgradePending {
                chooseUpgrade(autopilot!.upgradeChoice.selectionIndex)
            }
            let steer = autopilot!.command(snapshot)
            session.moveX = steer.moveX
            session.moveY = steer.moveY
            session.dodgePressed = steer.dodge
            if snapshot.tick % 60 == 0 {
                let line = """
                    tick=\(snapshot.tick) \
                    player=\(snapshot.player.x),\(snapshot.player.y) \
                    hp=\(snapshot.playerIntegrity) exposure=\(snapshot.exposure) \
                    detection=\(snapshot.detection.rawValue) \
                    enemies=\(snapshot.enemies.count) shots=\(snapshot.projectiles.count) \
                    telegraphs=\(snapshot.telegraphs.count) boss=\(snapshot.boss?.integrity ?? -1) \
                    node=\(snapshot.objectiveNode.rawValue) upgrade=\(snapshot.upgrade?.rawValue ?? "-") \
                    armed=\(snapshot.extractionArmed) outcome=\(snapshot.outcome.rawValue) \
                    music=\(soundEngine.musicState.rawValue) \
                    sprites=\(renderer.spriteCoverage.backed)/\(renderer.spriteCoverage.total) \
                    gates=\(snapshot.solidIds.filter { snapshot.gateIds.contains($0) }.joined(separator: ",")) \
                    pilot=[\(autopilot!.lastDecision)]
                    """
                Self.autopilotLog.notice("\(line, privacy: .public)")
            }
            if autopilot!.stalled {
                Self.autopilotLog.error("stalled on node \(snapshot.objectiveNode.rawValue, privacy: .public)")
            }
        } else {
            applyController()
        }
#else
        applyController()
#endif
        if qaEnabled {
            session.damageViewCenter = VecQ8(
                x: Q8(raw: Int64((cameraNode.position.x * CGFloat(Q8.scale)).rounded())),
                y: Q8(raw: Int64((cameraNode.position.y * CGFloat(Q8.scale)).rounded())))
        }
        session.step()
        if qaEnabled {
            for hit in session.latestDamageDiagnostics {
                if let data = try? JSONEncoder().encode(hit), let line = String(data: data, encoding: .utf8) {
                    Self.qaLog.notice("QA_DAMAGE \(line, privacy: .public)")
                }
            }
        }
        vfx.takedown(targets: session.feel.lastTakedowns)
#if DEBUG
        noteFeelEvidence()
#endif
        if !session.lastEvents.isEmpty {
            vfx.ingest(
                tick: session.simulation.state.tick,
                events: session.lastEvents,
                snapshot: session.snapshot,
                heatReinforcements: session.lastHeatReinforcements
            )
        }
        ghost?.advance(to: session.simulation.state.tick)
        finishRunIfNeeded()
        soundEngine.apply(session.audio)
        instrumentation.recordSimulation(session.simulation.state)
        persistDeviceEvidenceIfNeeded()
    }

    /// Outlines follow the frame each animation action just chose.
    override func didEvaluateActions() {
        super.didEvaluateActions()
#if DEBUG
        renderer.syncOutlines(force: isLegacyBenchmarkMode)
#else
        renderer.syncOutlines()
#endif
#if DEBUG
        if let observer = benchmarkPlaybackObserver,
           let observed = renderer.observePlayerPlayback() {
            observer(lastDisplayTime ?? 0, session.snapshot,
                session.simulation.state.player.position, observed, cameraNode.position)
        }
#endif
    }

    private func applyController() {
        let command = controller.takeCommand()
        session.moveX = command.moveX
        session.moveY = command.moveY
        session.dodgePressed = command.dodgePressed
    }

    /// Once per run, at its real end. `upgradeSelectionPending` is not an end
    /// (`RunOutcome.isTerminal`): treating "not playing" as over recorded the
    /// upgrade gate as the run's outcome, so the T905 consecutive-run count
    /// reset every run and the QA damage export stopped at M-A.
    nonisolated static func recordsTerminalEvidence(outcome: RunOutcome, alreadyStored: Bool) -> Bool {
        !alreadyStored && outcome.isTerminal
    }

    private func persistDeviceEvidenceIfNeeded() {
        let outcome = session.simulation.state.outcome
        guard Self.recordsTerminalEvidence(outcome: outcome, alreadyStored: terminalEvidenceStored) else { return }
        terminalEvidenceStored = true
        deviceRunTracker.noteTerminalOutcome(outcome)
        // Evidence is the operator's QA tool (T905/T907, `-SSQA`). A player's
        // run end does not write files or profile anything.
        guard qaEnabled else { return }
        let report = DamageDiagnosticRun(seed: session.simulation.state.seed,
            device: DeviceTelemetrySample.hardwareModel, droppedRecords: session.droppedDamageDiagnostics,
            damage: session.damageDiagnostics, commands: session.commandLog.map(DamageDiagnosticRun.Command.init))
        do {
            let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                       appropriateFor: nil, create: true)
            let url = directory.appendingPathComponent("SS-damage-QA-latest.json")
            try JSONEncoder().encode(report).write(to: url, options: .atomic)
            Self.qaLog.notice("QA_DAMAGE_EXPORT \(url.lastPathComponent, privacy: .public)")
        } catch {
            Self.qaLog.error("QA_DAMAGE_EXPORT failed: \(String(describing: error), privacy: .public)")
        }
        let snapshot = instrumentation.evidence()
        let atlasBytes = AtlasCatalog.shared.estimatedResidentBytes
        let deviceEvidence = snapshot.makeDeviceRunEvidence(
            deviceClass: DeviceTelemetrySample.hardwareModel,
            consecutiveCompleteRuns: deviceRunTracker.consecutiveCompleteRuns,
            atlasMemoryBytes: atlasBytes > 0 ? UInt64(atlasBytes) : nil
        )
        do {
            _ = try ReleaseEvidenceStore.exportDeviceRunEvidence(deviceEvidence)
        } catch {
            Self.qaLog.error("QA_DEVICE_EVIDENCE_EXPORT failed: \(String(describing: error), privacy: .public)")
        }
        guard deviceRunTracker.consecutiveCompleteRuns >= 3, !d021CeilingExported else { return }
        d021CeilingExported = true
        // D-021 profiling simulates the peak-density scenarios, the replay
        // matrix and complete runs. It runs off the main thread once upon
        // reaching the 3-run streak so the terminal surface stays responsive.
        Task.detached(priority: .utility) {
            do {
                let simulationCeilings = try D021CeilingEvaluator.profileAndMeasure()
                guard let settled = deviceEvidence.settledD021Ceilings(from: simulationCeilings) else { return }
                _ = try ReleaseEvidenceStore.exportReleaseCandidateWithBundledPlaytests(
                    deviceEvidence: [deviceEvidence],
                    d021DeviceProfiling: settled
                )
            } catch {
                Self.qaLog.error("QA_RC_EVIDENCE_EXPORT failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// `run-shell.md` § 8 Start: begins the Daily Run the title computed.
    func beginDailyRun(_ run: DailyRun) {
        dailyRun = run
        let look = DailyFlavour(day: run.day)
        flavour = look
        renderer.fogDensity = CGFloat(look.fogMultiplier)
        restartRun(seed: run.seed)
        gradeLayer.apply(look.grade, arena: session.simulation.state.arena.boundsUnits.aabb)
        startIntro()
    }

    /// D-098: "After Start, a 2-second intro plays before the first tick."
    private func startIntro() {
        intro = IntroSequence(
            cameraIds: session.simulation.state.cameras.map(\.entityId),
            reducedMotion: settings.vfx.reducedMotion
        )
        redraw()
    }

    /// Advances the intro one display frame. True while it is still running,
    /// meaning this frame must not step the simulation.
    private func advanceIntroIfRunning() -> Bool {
#if DEBUG
        let hold = introHoldFrame
#else
        let hold: Int? = nil
#endif
        let wasRunning = intro != nil
        let frame = Self.introFrame(&intro, holdAt: hold)
        for id in frame.chirps {
            soundEngine.playPresentationCue(.presentation(audioId: IntroSequence.chirpCueId, sourceEntityId: id))
        }
#if DEBUG
        if let current = intro, current.frame == 1 || current.isFinished, !frame.held {
            Self.autopilotLog.notice("intro frame=\(current.frame, privacy: .public) finished=\(current.isFinished, privacy: .public) tick=\(self.session.simulation.state.tick, privacy: .public)")
        }
#endif
        if wasRunning { redraw() }
        return !frame.mayStep
    }

    /// One display frame of the D-098 intro gate, apart from the scene so it
    /// can be tested against a real session: while the intro runs, the frame
    /// advances it and the simulation may not step; on the first frame after
    /// it ends (or is skipped) the intro is cleared and stepping resumes.
    struct IntroFrame: Equatable {
        var mayStep: Bool
        var chirps: [EntityID]
        var held = false
    }

    nonisolated static func introFrame(_ intro: inout IntroSequence?, holdAt hold: Int? = nil) -> IntroFrame {
        guard var current = intro else { return IntroFrame(mayStep: true, chirps: []) }
        guard !current.isFinished else {
            intro = nil
            return IntroFrame(mayStep: true, chirps: [])
        }
        if let hold, current.frame >= hold {
            return IntroFrame(mayStep: false, chirps: [], held: true)
        }
        let chirps = current.advance()
        intro = current
        return IntroFrame(mayStep: false, chirps: chirps)
    }

    /// D-098: any touch skips the intro.
    @discardableResult
    func skipIntroIfRunning() -> Bool {
        guard var current = intro, !current.isFinished else { return false }
        current.skip()
        intro = current
        return true
    }

    /// § 10.2 / § 11 bookkeeping for a run that just ended: build the run card
    /// against the best stored *before* this run, then store this run if it
    /// beats that best. Presentation and local storage only.
    private func finishRunIfNeeded() {
        let state = session.simulation.state
        guard state.outcome.isTerminal, runCard == nil else { return }
        // § 14.1: offered after any failure in which the Captain was active.
        hud.rehearsalAvailable = state.outcome == .failure && session.courtReached && session.courtSnapshot != nil
        // § 14.3: a rehearsal is not a run. No best, no ghost, no medals.
        if session.isRehearsal {
            let card = RunCard(rehearsalCourtTicks: state.tick - (session.courtStartTick ?? state.tick))
            runCard = card
            hud.runCard = card
            return
        }
        var bestTicks: UInt64?
        if let dailyRun,
           let stored = GhostStore.load(seed: dailyRun.seed),
           stored.identity == state.identity
        {
            bestTicks = stored.ticks
        }
        let storesBest = dailyRun != nil && !session.scenarioSeeded
        if storesBest, let record = GhostRecord(successfulRun: state, commands: session.commandLog) {
            GhostStore.storeIfBest(record)
        }
        // § 12: medals from this run's own events and terminal state, stored
        // beside the day's best under the same rule (a debug-seeded run is
        // never stored, so it never claims `NEW`).
        let medals = session.feel.earnedMedals(state)
        var newMedals: Set<Medal> = []
        if storesBest, let dailyRun {
            newMedals = MedalStore.record(earned: medals, seed: dailyRun.seed)
        }
        let card = RunCard(
            state: state,
            dateLabel: dailyRun?.day.label,
            bestTicks: bestTicks,
            storesBest: storesBest,
            medals: medals,
            newMedals: newMedals
        )
#if DEBUG
        Self.autopilotLog.notice("run card outcome=\(state.outcome.rawValue, privacy: .public) medals=\(medals.map(\.name).joined(separator: ","), privacy: .public) new=\(newMedals.map(\.name).sorted().joined(separator: ","), privacy: .public) takedowns=\(self.session.feel.takedowns.total, privacy: .public)")
#endif
        runCard = card
        hud.runCard = card
    }

    /// Loads today's best and verifies it off the main thread: a full replay
    /// is thousands of ticks. The ghost catches up to the live tick on attach.
    private func loadGhost() {
        ghostLoadTask?.cancel()
        ghostLoadTask = nil
        ghost = nil
        ghostGeneration += 1
        guard settings.ghostEnabled,
              let dailyRun,
              let record = GhostStore.load(seed: dailyRun.seed)
        else { return }
        let generation = ghostGeneration
        let seed = dailyRun.seed
        ghostLoadTask = Task.detached(priority: .utility) { [weak self] in
            guard !Task.isCancelled else { return }
            let verified = GhostRun(record: record, liveIdentity: .current, liveSeed: seed)
            guard !Task.isCancelled else { return }
            await self?.attachGhost(verified, generation: generation)
        }
    }

    private func attachGhost(_ verified: GhostRun?, generation: Int) {
        guard generation == ghostGeneration, settings.ghostEnabled, var verified else { return }
        verified.advance(to: session.simulation.state.tick)
        ghost = verified
    }

    func restartRun(seed: UInt64? = nil) {
        let nextSeed = seed ?? session.simulation.state.seed
        session.restartRun(seed: nextSeed)
        resetForNewSimulation()
        loadGhost()
        terminalEvidenceStored = false
        redraw()
    }

    /// `run-shell-001` TITLE from Pause: exits the Daily Run cleanly without
    /// spawning background ghost verification while parked on `TitleView`.
    func returnToTitle() {
        ghostLoadTask?.cancel()
        ghostLoadTask = nil
        dailyRun = nil
        flavour = nil
        ghost = nil
        ghostGeneration += 1
        session.restartRun(seed: 1)
        resetForNewSimulation()
        terminalEvidenceStored = false
        redraw()
    }

    /// `run-shell.md` § 14 (D-107): resume from the Court snapshot. No intro,
    /// no ghost, input cleared. A rehearsal is not a run, so it is not counted
    /// as device-run evidence either.
    @discardableResult
    func rehearseCourt() -> Bool {
        guard session.beginRehearsal() else { return false }
        resetForNewSimulation()
        ghostLoadTask?.cancel()
        ghostLoadTask = nil
        ghost = nil
        ghostGeneration += 1
        terminalEvidenceStored = true
        redraw()
        return true
    }

    /// Presentation state shared by Restart and Rehearse Court.
    private func resetForNewSimulation() {
        idleDrawKey = nil
        spokenHUD.reset()
        runCard = nil
        hud.runCard = nil
        hud.rehearsalAvailable = false
        soundEngine.reset()
        renderer.reset()
        combatFeedbackRenderer.reset()
        cameraFollow.reset()
        lastDisplayTime = nil
        stepAccumulator = 0
        lockdownTint.reset()
        court.reset()
        vfx.reset()
        nearMissEdges.reset()
        // Restart is not Start: the intro plays only after Start (D-098).
        intro = nil
        instrumentation.reset()
        // `GameSession.restartRun` zeroes the session's command, but the
        // controller holds its own copy and `applyController` overwrites the
        // session from it on the very next tick. A player who was holding the
        // stick when the run ended would otherwise carry that heading — and
        // that dead `stickTouch` binding — straight into the new run.
        controller.reset()
    }

    /// Sole UI selection boundary: accepts once, with neutral movement.
    @discardableResult
    func chooseUpgrade(_ index: UInt8) -> Bool {
        guard session.simulation.state.upgrade.pending,
              session.pendingUpgradeChoice == nil,
              upgradeSelection.submit(index) else { return false }
        clearGameplayInput()
        idleDrawKey = nil
        session.pendingUpgradeChoice = index
        return true
    }

    private func clearGameplayInput() {
        controller.reset()
        session.moveX = 0
        session.moveY = 0
        session.dodgePressed = false
    }

    // MARK: - Input

    private func token(_ touch: UITouch) -> TouchController.TouchToken {
        TouchController.TouchToken(id: ObjectIdentifier(touch))
    }

    /// Touch position in safe-rectangle point space.
    private func points(_ touch: UITouch) -> CGPoint? {
        guard let projector else { return nil }
        return projector.points(fromScenePoint: touch.location(in: cameraNode))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let point = points(touch) else { continue }
            if beginTouch(token: token(touch), atPoints: point) { return }
        }
    }

    /// The production point-space boundary also exercised by PC-009 tests.
    /// True consumes the remainder of a touch batch (intro or terminal action).
    @discardableResult
    func beginTouch(token: TouchController.TouchToken, atPoints point: CGPoint) -> Bool {
        guard let projector else { return false }
        if skipIntroIfRunning() { return true }
        let snap = session.snapshot
        if snap.outcome.isTerminal {
            if hud.terminalRestartHit(atPoints: point, projector: projector) {
                restartRun()
            } else if hud.terminalRehearseHit(atPoints: point, projector: projector) {
                rehearseCourt()
            } else if hud.terminalShareHit(atPoints: point, projector: projector) {
                presentShare()
            }
            return true
        }
        // SwiftUI owns the protected selection surface. World taps are inert.
        if snap.upgradePending || runPaused { return true }
        if controller.began(token: token, atPoints: point, layout: hud.controlLayout ?? .empty) == .pause {
            onPauseRequested?()
            return true
        }
        return false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let point = points(touch) else { continue }
            moveTouch(token: token(touch), toPoints: point)
        }
    }

    func moveTouch(token: TouchController.TouchToken, toPoints point: CGPoint) {
        guard !session.simulation.state.upgrade.pending, !runPaused else { return }
        guard let layout = hud.controlLayout else { return }
        controller.moved(token: token, toPoints: point, layout: layout)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { endTouch(token: token(touch)) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { endTouch(token: token(touch)) }
    }

    func endTouch(token: TouchController.TouchToken) {
        controller.ended(token: token)
    }

    /// F-007: what the drawn results surface says and where its controls are,
    /// or nil while there is none. The same copy and rects the HUD draws.
    private func terminalSurface(_ snap: PresentationSnapshot) -> TerminalAccessibilitySurface? {
        guard let projector, let runCard else { return nil }
        guard let title = runCard.isRehearsal
            ? HUDLayout.terminalRehearsalCopy(for: snap.outcome)
            : HUDLayout.terminalCopy(for: snap.outcome)
        else { return nil }
        return TerminalAccessibilitySurface(
            title: title,
            rows: runCard.rows,
            summary: TerminalSpeech.summary(title: title, card: runCard),
            spokenRows: TerminalSpeech.rows(runCard),
            panel: hud.terminalPanelRect(projector: projector),
            restart: hud.terminalRestartRect(projector: projector),
            share: runCard.isRehearsal ? nil : hud.terminalShareRect(projector: projector),
            rehearse: hud.rehearsalAvailable ? hud.terminalRehearseRect(projector: projector) : nil
        )
    }

    /// § 11 Share: the system share sheet contains only the run card copy.
    func presentShare() {
        guard let text = runCard?.shareText,
              let view,
              var presenter = view.window?.rootViewController
        else { return }
        while let next = presenter.presentedViewController { presenter = next }
        guard !(presenter is UIActivityViewController) else { return }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        }
        presenter.present(sheet, animated: true)
    }

    /// The ghost as the renderer draws it, or nil when there is none to draw.
    private func ghostPresentation(liveTick: UInt64) -> WorldRenderer.Ghost? {
        guard let ghost else { return nil }
        let fade = ghost.fade(liveTick: liveTick, reducedMotion: settings.vfx.reducedMotion)
        guard fade > 0 else { return nil }
        let position = ghost.exactPlayerPosition
        return WorldRenderer.Ghost(
            position: CGPoint(
                x: CGFloat(position.x.raw) / CGFloat(Q8.scale),
                y: CGFloat(position.y.raw) / CGFloat(Q8.scale)
            ),
            fade: CGFloat(fade)
        )
    }

#if DEBUG
    /// `-SSHoldOnFeel <takedown|nearMiss|quietLost>:<frames>[:<nth>]` freezes the
    /// view that many frames after the first takedown, the first lit near-miss
    /// edge, or the D-101 `QUIET APPROACH LOST` caption, so a screenshot can
    /// catch it. Evidence harness only; all three are logged.
    private func noteFeelEvidence() {
        let feel = session.feel
        let tick = session.simulation.state.tick
        if !feel.lastTakedowns.isEmpty {
            Self.autopilotLog.notice("takedown tick=\(tick, privacy: .public) ids=\(feel.lastTakedowns.map(\.decimalString).joined(separator: ","), privacy: .public) streak=\(feel.takedowns.streak, privacy: .public)")
        }
        if !feel.nearMiss.isEmpty, !nearMissLogged {
            nearMissLogged = true
            Self.autopilotLog.notice("near miss tick=\(tick, privacy: .public) ids=\(feel.nearMiss.map(\.decimalString).joined(separator: ","), privacy: .public)")
        }
        let quietLost = session.quietFrame.caption == QuietApproachProjector.lostCopy
        if quietLost, !quietLostLogged {
            quietLostLogged = true
            Self.autopilotLog.notice("quiet approach lost tick=\(tick, privacy: .public) state=\(self.session.simulation.state.exposure.detectionState.rawValue, privacy: .public)")
        }
        guard !feelHoldArmed,
              let flag = ProcessInfo.processInfo.arguments.firstIndex(of: "-SSHoldOnFeel"),
              flag + 1 < ProcessInfo.processInfo.arguments.count
        else { return }
        let parts = ProcessInfo.processInfo.arguments[flag + 1].split(separator: ":")
        let kind = parts.first.map(String.init) ?? ""
        let frames = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        let hit = (kind == "takedown" && !feel.lastTakedowns.isEmpty)
            || (kind == "nearMiss" && !feel.nearMiss.isEmpty)
            || (kind == "quietLost" && quietLost)
        guard hit else { return }
        // An optional third part holds on the Nth occurrence instead.
        feelHoldSeen += 1
        let nth = parts.count > 2 ? Int(parts[2]) ?? 1 : 1
        guard feelHoldSeen >= nth else { return }
        feelHoldArmed = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, frames)) * 16_666_667)
            self?.view?.isPaused = true
            Self.autopilotLog.notice("feel hold kind=\(kind, privacy: .public) after \(frames, privacy: .public) frames")
        }
    }

    /// `-SSHoldOnVFX <recipeId>:<frames>` freezes the view that many frames
    /// after the named recipe is first drawn, so a screenshot can catch an
    /// effect mid-flight. Evidence harness only; every drawn recipe is logged.
    private func configureVFXEvidence(_ arguments: [String]) {
        var hold: (recipe: String, frames: Int)?
        if let flag = arguments.firstIndex(of: "-SSHoldOnVFX"), arguments.index(after: flag) < arguments.endIndex {
            let parts = arguments[arguments.index(after: flag)].split(separator: ":")
            if let recipe = parts.first {
                hold = (String(recipe), parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
            }
        }
        vfx.onAdmit = { [weak self] presentation in
            let tick = self?.session.simulation.state.tick ?? 0
            Self.autopilotLog.notice(
                "vfx tick=\(tick, privacy: .public) recipe=\(presentation.recipeId, privacy: .public) language=\(presentation.language, privacy: .public) hitStopMs=\(presentation.hitStopMs, privacy: .public) shake=\(presentation.screenShake, privacy: .public)"
            )
            guard let hold, presentation.recipeId == hold.recipe else { return }
            let frames = max(0, hold.frames)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(frames) * 16_666_667)
                self?.view?.isPaused = true
                Self.autopilotLog.notice("vfx hold recipe=\(hold.recipe, privacy: .public) after \(frames, privacy: .public) frames")
            }
        }
    }
#endif

    private func redraw() {
        presentationFrame &+= 1
        var snap = session.snapshot
        if snap.upgradePending && !upgradeSelection.isPresented { clearGameplayInput() }
        upgradeSelection.synchronize(pending: snap.upgradePending)
        terminalAccessibility.synchronize(terminalSurface(snap))
        // D-098: during the intro a Camera's field is drawn only once it has
        // powered on. Presentation copy of the snapshot; state is untouched.
        if let intro, !intro.isFinished {
            for index in snap.cameras.indices where !intro.isPowered(snap.cameras[index].id) {
                snap.cameras[index].fieldVisible = false
            }
        }
        cameraFollow.update(
            playerX: snap.player.exactX,
            playerY: snap.player.exactY,
            heading: session.simulation.state.player.facing,
            bounds: snap.arenaBounds,
            deltaTime: displayDelta
        )
        let followWorld = CGPoint(x: cameraFollow.x ?? 0, y: cameraFollow.y ?? 0)
        let followScene = renderer.is25DProjected ? WorldProjection.toScreen(followWorld) : followWorld
        cameraNode.position = vfx.cameraPosition(base: followScene)
        nearMissEdges.update(
            snap,
            nearMiss: session.feel.nearMiss,
            frame: presentationFrame,
            reducedMotion: settings.vfx.reducedMotion
        )
        introOverlay.update(intro, dailyLabel: dailyRun?.titleLabel, headline: flavour?.headline)
        hud.objectiveCopy = session.feel.objectiveCopy
        hud.tutorialLine = intro.map { $0.isFinished } == false ? nil : session.feel.tutorialLine
        hud.takedownStreakCopy = session.feel.streakCopy
        renderer.render(
            snap,
            reducedMotion: settings.vfx.reducedMotion,
            ghost: ghostPresentation(liveTick: snap.tick)
        )
        combatFeedbackRenderer.update(snap, events: session.lastEvents, settings: settings.vfx)
        vfx.render(snap)
        lockdownTint.update(snap, settings: settings.vfx)
        court.update(snap, settings: settings.vfx)
        hud.activeStickCentrePoints = controller.activeStickCentre
        hud.knobOffsetPoints = controller.knobOffset
        hud.dodgePressed = controller.dodgeTouch != nil
        hud.captions = session.captionBoard.visible(at: snap.tick, setting: settings.captions)
        hud.reinforcementCopy = session.reinforcementCopy
        hud.quietFrame = session.quietFrame
        hud.render(snap, cameraHUD: session.cameraHUDProjection, paused: runPaused)
        announceForVoiceOver(snap)
    }

    /// Tutorial copy, the heat reinforcement caption and safety captions,
    /// spoken once each as they appear, queued behind whatever VoiceOver is
    /// already saying rather than cutting it off.
    private func announceForVoiceOver(_ snap: PresentationSnapshot) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        let lines = spokenHUD.announcements(
            tutorial: hud.shownTutorialCopy(snap),
            reinforcement: hud.reinforcementCopy,
            captions: hud.captions
        )
        guard !lines.isEmpty else { return }
        let text = NSAttributedString(
            string: lines.joined(separator: " "),
            attributes: [.accessibilitySpeechQueueAnnouncement: true]
        )
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}
