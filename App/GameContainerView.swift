import SpriteKit
import SurveillanceCore
import SwiftUI

/// Hosts the SpriteKit scene and the SwiftUI surfaces over it.
///
/// `plan.md` §Architecture & `run-shell-001` (D-125): dedicated `PauseOverlayView`
/// (`PAUSED`: `RESUME / RESTART / SETTINGS / TITLE`) sits above gameplay while
/// `SettingsView` opens only when explicitly chosen from Title or Pause.
struct GameContainerView: View {
    @StateObject private var store = SettingsStore()
    @State private var showPause = false
    @State private var showSettings = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var started = Self.startsImmediately

    private static var startsImmediately: Bool {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-SSAutopilot") || arguments.contains("-SSSeed")
#else
        return false
#endif
    }
    @State private var scene: GameScene = {
        let scene = GameScene(size: .zero)
        scene.scaleMode = .resizeFill
        return scene
    }()

    private var shouldHoldSimulation: Bool {
        !started || showPause || showSettings
    }

    var body: some View {
        ZStack {
            game
            UpgradeOverlayHost(scene: scene)
            TerminalAccessibilityOverlay(
                model: scene.terminalAccessibility,
                onRestart: { scene.restartRun() },
                onShare: { scene.presentShare() },
                onRehearse: { _ = scene.rehearseCourt() }
            )
            if showPause && started {
                PauseOverlayView(
                    onResume: { showPause = false },
                    onRestart: {
                        showPause = false
                        scene.restartRun()
                    },
                    onSettings: { showSettings = true },
                    onTitle: {
                        showPause = false
                        started = false
                        scene.returnToTitle()
                    }
                )
                .transition(.opacity)
            }
            if !started {
                TitleView(
                    onStart: startDailyRun,
                    onSettings: { showSettings = true }
                )
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(store: store) { showSettings = false }
        }
        .onChange(of: showPause) { _, _ in
            scene.setPaused(shouldHoldSimulation)
        }
        .onChange(of: showSettings) { _, _ in
            scene.setPaused(shouldHoldSimulation)
        }
        .onChange(of: started) { _, _ in
            scene.setPaused(shouldHoldSimulation)
        }
        // `run-shell-001` § 13.1 (D-106 / RS-046): leaving the foreground raises
        // the Pause Overlay (`PAUSED`) and holds zero ticks until RESUME.
        .onChange(of: scenePhase) { _, phase in
            scene.sceneIsActive = (phase == .active)
            guard phase != .active, scene.pausesOnInterruption else { return }
            scene.setPaused(true)
            showPause = true
        }
    }

    private func startDailyRun() {
        guard let run = try? DailyRun(day: DailyRun.Day(utc: Date())) else { return }
        showPause = false
        scene.beginDailyRun(run)
        started = true
    }

    private var game: some View {
        GameplaySurface(scene: scene, started: started, pausePresented: showPause)
            .ignoresSafeArea()
            .accessibilityLabel("Surveillance Survivor gameplay")
            .onAppear {
                scene.sceneIsActive = (scenePhase == .active)
                scene.apply(settings: store.settings)
                scene.setPaused(shouldHoldSimulation)
                scene.onPauseRequested = { showPause = true }
            }
            .onChange(of: store.settings) { _, settings in
                scene.apply(settings: settings)
            }
    }
}

private struct UpgradeOverlayHost: View {
    let scene: GameScene
    @ObservedObject var model: UpgradeSelectionModel
    init(scene: GameScene) {
        self.scene = scene
        self.model = scene.upgradeSelection
    }
    var body: some View {
        UpgradeSelectionView(model: model, onChoose: { scene.chooseUpgrade($0) })
    }
}

private struct GameplaySurface: View {
    let scene: GameScene
    let started: Bool
    let pausePresented: Bool
    @ObservedObject var selection: UpgradeSelectionModel
    @ObservedObject var terminal: TerminalAccessibilityModel
    init(scene: GameScene, started: Bool, pausePresented: Bool) {
        self.scene = scene
        self.started = started
        self.pausePresented = pausePresented
        self.selection = scene.upgradeSelection
        self.terminal = scene.terminalAccessibility
    }
    var body: some View {
        SpriteView(scene: scene, preferredFramesPerSecond: 60)
            .accessibilityHidden(!started || pausePresented || selection.isPresented || terminal.surface != nil)
            .allowsHitTesting(started && !pausePresented && !selection.isPresented)
    }
}
