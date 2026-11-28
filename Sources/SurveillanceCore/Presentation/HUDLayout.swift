public enum HUDScaleSetting: Int, Equatable, Sendable, CaseIterable, Codable {
    case standard = 1000
    case large = 1150
    case extraLarge = 1300
}

public struct HUDLayoutValidation: Equatable, Sendable {
    public var clippedElements: [String]
    public var controlsMeetTouchTarget: Bool
    public var allInsideSafeCanvas: Bool

    public init(clippedElements: [String], controlsMeetTouchTarget: Bool, allInsideSafeCanvas: Bool) {
        self.clippedElements = clippedElements
        self.controlsMeetTouchTarget = controlsMeetTouchTarget
        self.allInsideSafeCanvas = allInsideSafeCanvas
    }
}

public struct HUDRect: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var meetsTouchTarget: Bool { width >= 44 && height >= 44 }

    public func reflected(acrossX axis: Int = 422) -> HUDRect {
        HUDRect(x: axis * 2 - x, y: y, width: width, height: height)
    }
}

/// hud-tutorial-001 reference canvas. Layout is presentation-only.
public enum HUDLayout {
    public static let referenceWidth = 844
    public static let referenceHeight = 390
    /// plan.md §10 iPhone SE 3rd generation landscape safe canvas.
    public static let seClassSafeWidth = 667
    public static let seClassSafeHeight = 375

    public static func scale(safeWidth: Int, safeHeight: Int) -> Int {
        Int(min(
            IntMath.mulDivHalfAway(Int64(safeWidth), 1000, Int64(referenceWidth)),
            IntMath.mulDivHalfAway(Int64(safeHeight), 1000, Int64(referenceHeight))
        ))
    }

    public static func validate(
        safeWidth: Int,
        safeHeight: Int,
        handedness: Handedness,
        hudScale: HUDScaleSetting
    ) -> HUDLayoutValidation {
        var clipped: [String] = []
        var controlsOk = true
        for (name, rect) in controlRects(handedness: handedness) {
            let mapped = mapControlRect(rect, safeWidth: safeWidth, safeHeight: safeHeight)
            if mapped.x < 0 || mapped.y < 0 ||
                mapped.x + mapped.width > safeWidth ||
                mapped.y + mapped.height > safeHeight
            {
                clipped.append(name)
            }
            if !mapped.meetsTouchTarget {
                controlsOk = false
            }
        }
        return HUDLayoutValidation(
            clippedElements: clipped.sorted(),
            controlsMeetTouchTarget: controlsOk,
            allInsideSafeCanvas: clipped.isEmpty
        )
    }

    public static func informationalScalePermille(safeWidth: Int, safeHeight: Int, hudScale: HUDScaleSetting) -> Int {
        let canvasPermille = scale(safeWidth: safeWidth, safeHeight: safeHeight)
        return Int(IntMath.mulDivHalfAway(Int64(canvasPermille), Int64(hudScale.rawValue), 1000))
    }

    /// hud-tutorial-001: "HUD scale setting multiplies non-control HUD ...;
    /// controls remain at least their baseline size", and "Every interactive
    /// rectangle is at least 44 x 44 points". So a control scales with the
    /// canvas but never below its authored size, and never below the touch
    /// target. It grows about its own centre so the anchor does not drift.
    public static let minimumTouchTargetPoints = 44

    public static func mapControlRect(_ rect: HUDRect, safeWidth: Int, safeHeight: Int) -> HUDRect {
        var mapped = mapReferenceRect(
            rect,
            safeWidth: safeWidth,
            safeHeight: safeHeight,
            hudScale: .standard,
            informational: false
        )
        let baselineWidth = max(rect.width, minimumTouchTargetPoints)
        let baselineHeight = max(rect.height, minimumTouchTargetPoints)
        if mapped.width < baselineWidth {
            mapped.x -= (baselineWidth - mapped.width) / 2
            mapped.width = baselineWidth
        }
        if mapped.height < baselineHeight {
            mapped.y -= (baselineHeight - mapped.height) / 2
            mapped.height = baselineHeight
        }
        if mapped.width > safeWidth { mapped.width = safeWidth }
        if mapped.height > safeHeight { mapped.height = safeHeight }
        if mapped.x + mapped.width > safeWidth { mapped.x = safeWidth - mapped.width }
        if mapped.y + mapped.height > safeHeight { mapped.y = safeHeight - mapped.height }
        if mapped.x < 0 { mapped.x = 0 }
        if mapped.y < 0 { mapped.y = 0 }
        return mapped
    }

    public static func mapReferenceRect(
        _ rect: HUDRect,
        safeWidth: Int,
        safeHeight: Int,
        hudScale: HUDScaleSetting,
        informational: Bool
    ) -> HUDRect {
        let canvasPermille = scale(safeWidth: safeWidth, safeHeight: safeHeight)
        let elementPermille = informational
            ? Int(IntMath.mulDivHalfAway(Int64(canvasPermille), Int64(hudScale.rawValue), 1000))
            : canvasPermille
        let canvasW = Int(IntMath.mulDivHalfAway(Int64(referenceWidth), Int64(canvasPermille), 1000))
        let canvasH = Int(IntMath.mulDivHalfAway(Int64(referenceHeight), Int64(canvasPermille), 1000))
        let offsetX = (safeWidth - canvasW) / 2
        let offsetY = (safeHeight - canvasH) / 2
        return HUDRect(
            x: offsetX + scaledCoordinate(rect.x, permille: elementPermille),
            y: offsetY + scaledCoordinate(rect.y, permille: elementPermille),
            width: scaledCoordinate(rect.width, permille: elementPermille),
            height: scaledCoordinate(rect.height, permille: elementPermille)
        )
    }

    private static func scaledCoordinate(_ value: Int, permille: Int) -> Int {
        Int(IntMath.mulDivHalfAway(Int64(value), Int64(permille), 1000))
    }

    private static func controlRects(handedness: Handedness) -> [(String, HUDRect)] {
        [
            ("stick", stick(handedness: handedness)),
            ("dodge", dodge(handedness: handedness)),
            ("pause", pause())
        ]
    }

    public static func stick(handedness: Handedness) -> HUDRect {
        reflect(HUDRect(x: 104, y: 286, width: 144, height: 144), handedness)
    }

    public static func dodge(handedness: Handedness) -> HUDRect {
        reflect(HUDRect(x: 760, y: 286, width: 88, height: 88), handedness)
    }

    public static func pause() -> HUDRect { HUDRect(x: 806, y: 36, width: 44, height: 44) }
    public static func playerIntegrity() -> HUDRect { HUDRect(x: 24, y: 24, width: 220, height: 20) }
    public static func exposureBar() -> HUDRect { HUDRect(x: 422, y: 26, width: 300, height: 24) }
    public static func detectionLabel() -> HUDRect { HUDRect(x: 422, y: 54, width: 180, height: 24) }
    public static func combatObjective() -> HUDRect { HUDRect(x: 24, y: 58, width: 300, height: 48) }
    public static func cameraObjective() -> HUDRect { HUDRect(x: 24, y: 110, width: 180, height: 28) }
    public static func bossIntegrity() -> HUDRect { HUDRect(x: 422, y: 82, width: 360, height: 24) }
    public static func extractionCountdown() -> HUDRect { HUDRect(x: 422, y: 134, width: 220, height: 56) }
    public static func upgradeBadge() -> HUDRect { HUDRect(x: 760, y: 88, width: 64, height: 64) }
    public static func tutorialCard() -> HUDRect { HUDRect(x: 422, y: 318, width: 520, height: 56) }
    public static func tamperSpike() -> HUDRect { HUDRect(x: 642, y: 26, width: 120, height: 24) }

    public static let tamperCopy = "+\(ExposureState.tamperSpike) TAMPER"

    /// hud-tutorial.md § Exposure presentation, Tamper floor (D-110): where
    /// the floor marker sits on the 0–1000 bar. Nil while no Camera is down.
    public static func tamperFloor(camerasDestroyed: Int) -> Int? {
        guard camerasDestroyed > 0 else { return nil }
        return min(1000, ExposureState.tamperFloorPerCamera * camerasDestroyed)
    }
    public static let integrityNotchCount = 3
    public static let integrityNotchPersistTicks: UInt64 = 90
    public static let firstEncounterCameraCopy = TutorialCopy.firstEncounterCamera

    public static func integrityNotchFilled(integrity: Int, index: Int) -> Bool {
        index >= 0 && index < integrityNotchCount && index < max(0, integrity)
    }

    public static func extractionSeconds(_ remainingTicks: Int) -> Int {
        remainingTicks <= 0 ? 0 : (remainingTicks + 59) / 60
    }

    public static let cameraObjectiveTotal = CameraObjectiveRules.total
    public static let networkBlackoutAccolade = CameraObjectiveRules.networkBlackoutAccolade

    public static func cameraObjectiveVisible(destroyed: Int, damaged: Bool, pinned: Bool = false) -> Bool {
        pinned || damaged || destroyed > 0
    }

    public static func cameraObjectiveCopy(destroyed: Int, complete: Bool) -> String {
        complete ? networkBlackoutAccolade : "CAM \(destroyed)/\(cameraObjectiveTotal)"
    }

    /// Terminal surface geometry, in safe-rectangle points.
    ///
    /// Not part of the `hud-tutorial-001` layout table: that table describes HUD
    /// elements present during play, and this is a shell surface shown once the
    /// run is over. It is centred on the safe rectangle rather than authored on
    /// the 844x390 reference canvas, matching the upgrade overlay.
    public static func terminalPanel(safeWidth: Int, safeHeight: Int) -> HUDRect {
        HUDRect(
            x: safeWidth / 2 - terminalPanelWidth / 2,
            y: safeHeight / 2 - terminalPanelHeight / 2,
            width: terminalPanelWidth,
            height: terminalPanelHeight
        )
    }

    /// The restart control: the only thing on screen that restarts a run.
    ///
    /// Sized at or above `minimumTouchTargetPoints` in both axes — if this rect
    /// were wrong the player would be stranded on the terminal surface with no
    /// way out, so its geometry is pinned by tests.
    public static func terminalRestart(safeWidth: Int, safeHeight: Int) -> HUDRect {
        let panel = terminalPanel(safeWidth: safeWidth, safeHeight: safeHeight)
        return HUDRect(
            x: panel.x + panel.width / 2 - terminalButtonWidth / 2,
            y: panel.y + panel.height - terminalButtonHeight - terminalButtonInset,
            width: terminalButtonWidth,
            height: terminalButtonHeight
        )
    }

    /// `run-shell.md` § 4 / § 11: the Share control, beside Restart.
    ///
    /// Restart stays the primary control and stays centred on the safe
    /// rectangle; Share takes the space to its right on the same row. Neither
    /// moves with handedness. Sized at or above `minimumTouchTargetPoints`.
    public static func terminalShare(safeWidth: Int, safeHeight: Int) -> HUDRect {
        let panel = terminalPanel(safeWidth: safeWidth, safeHeight: safeHeight)
        let restart = terminalRestart(safeWidth: safeWidth, safeHeight: safeHeight)
        return HUDRect(
            x: restart.x + restart.width + terminalButtonGap,
            y: restart.y,
            width: panel.x + panel.width - terminalButtonInset - (restart.x + restart.width + terminalButtonGap),
            height: terminalButtonHeight
        )
    }

    /// `run-shell.md` § 14 (D-107): Rehearse Court, the secondary control that
    /// mirrors Share on the left of Restart. Same row, same height, at or above
    /// `minimumTouchTargetPoints`; it never moves with handedness.
    public static func terminalRehearse(safeWidth: Int, safeHeight: Int) -> HUDRect {
        let panel = terminalPanel(safeWidth: safeWidth, safeHeight: safeHeight)
        let restart = terminalRestart(safeWidth: safeWidth, safeHeight: safeHeight)
        let x = panel.x + terminalButtonInset
        return HUDRect(
            x: x,
            y: restart.y,
            width: restart.x - terminalButtonGap - x,
            height: terminalButtonHeight
        )
    }

    /// `run-shell.md` § 5 / § 14: rehearsal outcome copy. Nil for a live run.
    public static func terminalRehearsalCopy(for outcome: RunOutcome) -> String? {
        switch outcome {
        case .success: return "REHEARSAL COMPLETE"
        case .failure: return "REHEARSAL DOWN"
        case .invalid: return "RUN INVALID"
        case .playing, .upgradeSelectionPending: return nil
        }
    }

    public static let rehearseControlCopy = "REHEARSE COURT"

    /// `run-shell.md` § 5 (D-120). The labels already on the title and the results control.
    public static let startControlCopy = "START"
    public static let settingsControlCopy = "SETTINGS"
    public static let restartControlCopy = "RESTART"
    public static let pauseTitleCopy = "PAUSED"
    public static let resumeControlCopy = "RESUME"
    public static let titleControlCopy = "TITLE"

    /// Vertical centre of the outcome title, in safe-rectangle points.
    public static func terminalTitleCentreY(safeWidth: Int, safeHeight: Int) -> Int {
        terminalPanel(safeWidth: safeWidth, safeHeight: safeHeight).y + 34
    }

    /// Vertical centre of run card row `index` (§ 11), in safe-rectangle points.
    public static func terminalCardRowCentreY(_ index: Int, safeWidth: Int, safeHeight: Int) -> Int {
        terminalPanel(safeWidth: safeWidth, safeHeight: safeHeight).y + 68 + index * terminalCardRowHeight
    }

    /// Room for every § 11 row (date, time, cameras, peak detection, ghost)
    /// and the § 12 medals row.
    public static let terminalCardRowCapacity = 6
    public static let terminalCardRowHeight = 20
    public static let terminalCardInset = 48

    public static let terminalPanelWidth = 460
    public static let terminalPanelHeight = 262
    public static let terminalButtonWidth = 200
    public static let terminalButtonHeight = 52
    static let terminalButtonInset = 20
    static let terminalButtonGap = 12

    /// Copy for a finished run.
    ///
    /// audio-haptics-001 already names these outcomes for its accessibility
    /// captions ("Run complete", "Player down"); these reuse those words rather
    /// than inventing terminal copy. hud-tutorial-001: copy is uppercase in
    /// visual presentation and sentence case for VoiceOver.
    ///
    /// Returns nil for a live run, so the surface cannot appear mid-run.
    public static func terminalCopy(for outcome: RunOutcome) -> String? {
        switch outcome {
        case .success: return "RUN COMPLETE"
        case .failure: return "PLAYER DOWN"
        case .invalid: return "RUN INVALID"
        case .playing, .upgradeSelectionPending: return nil
        }
    }

    public static let lockedExtractionCopy = TutorialCopy.lockedExtraction
    public static let phoenixStepsOpenCopy = TutorialCopy.phoenixStepsOpen

    /// hud-tutorial-001 §Exact copy: current graph node, locked Extraction contact, or armed Extraction.
    public static func combatObjectiveCopy(
        node: CombatAuthorityNode,
        extractionArmed: Bool,
        insideLockedExtraction: Bool
    ) -> String {
        if extractionArmed { return phoenixStepsOpenCopy }
        if insideLockedExtraction { return lockedExtractionCopy }
        switch node {
        case .mobA: return "MOB ENCOUNTER A"
        case .mobB: return "MOB ENCOUNTER B"
        case .mobC: return "MOB ENCOUNTER C"
        case .improperSearchDaemon: return "IMPROPER SEARCH DAEMON"
        case .algorithmicModerate: return "ALGORITHMIC MODERATE"
        case .extraction: return phoenixStepsOpenCopy
        }
    }

    private static func reflect(_ rect: HUDRect, _ handedness: Handedness) -> HUDRect {
        handedness == .left ? rect.reflected() : rect
    }
}
