/// Authoritative tutorial progression and safety-prompt state (`ADR-005`).
///
/// Lives in `World/` so `WorldState` and `Simulation` do not depend upward on
/// `Presentation/HUDLayout`.
public enum TutorialCopy {
    public static let lethalThreat = "LETHAL THREAT"
    public static let lockedExtraction = "DEFEAT THE CURRENT AUTHORITY"
    public static let phoenixStepsOpen = "PHOENIX STEPS OPEN"
    public static let firstEncounterCamera = "MOVE TOWARD A CAMERA TO SHOOT IT • 3 HITS • DESTRUCTION ADDS EXPOSURE"
}

public enum TutorialPhase: Equatable, Sendable {
    case move
    case field
    case contact
    case cameraDamage
    case upgrade
    case complete
}

public struct TutorialState: Equatable, Sendable {
    /// hud-tutorial-001: a card's visual duration is measured per card, so the
    /// counter restarts whenever the phase does.
    public var phase: TutorialPhase {
        didSet { if phase != oldValue { phaseVisibleTicks = 0 } }
    }
    public var displacementUnits: Int
    public var fieldTicks: Int
    public var noContactTicks: Int
    public var cameraEligibleTicks: Int
    public var lockdownPreempts: Bool
    /// D-119. Outranks Lockdown and Extraction. Presentation only: it is not
    /// in the gameplay digest, and setting it does not advance `phase`.
    public var lethalWarningPreempts: Bool
    /// hud-tutorial-001: "Higher safety messages (lethal warning, Lockdown,
    /// Extraction) temporarily replace it without changing tutorial progress."
    public var extractionPreempts: ExtractionPrompt?
    /// Ticks the current card has been presented, capped so the counter cannot
    /// run away on a long phase.
    public private(set) var phaseVisibleTicks: Int

    /// The two Extraction messages the copy table defines.
    public enum ExtractionPrompt: Equatable, Sendable {
        /// Player is in contact with a locked Extraction: show the prerequisite.
        case lockedContact
        /// Extraction is armed and open.
        case armed
    }

    /// hud-tutorial-001: "Each card has a maximum visual duration of 300 ticks,
    /// but its completion condition remains authoritative where specified."
    public static let maxCardTicks = 300

    public init() {
        phase = .move
        displacementUnits = 0
        fieldTicks = 0
        noContactTicks = 0
        cameraEligibleTicks = 0
        lockdownPreempts = false
        lethalWarningPreempts = false
        extractionPreempts = nil
        phaseVisibleTicks = 0
    }

    /// True when `copy` is a safety message rather than a tutorial card.
    public var copyIsSafetyMessage: Bool {
        lethalWarningPreempts || lockdownPreempts || extractionPreempts != nil
    }

    /// Advance the current card's visual duration by one presented tick.
    public mutating func notePresentedTick() {
        if phaseVisibleTicks < Self.maxCardTicks { phaseVisibleTicks += 1 }
    }

    public var copy: String {
        if lethalWarningPreempts { return TutorialCopy.lethalThreat }
        if lockdownPreempts { return "LOCKDOWN" }
        if let extractionPreempts {
            switch extractionPreempts {
            case .lockedContact: return TutorialCopy.lockedExtraction
            case .armed: return TutorialCopy.phoenixStepsOpen
            }
        }
        if phaseVisibleTicks >= Self.maxCardTicks { return "" }
        switch phase {
        case .move: return "MOVE"
        case .field: return "CAMERA FIELDS RAISE EXPOSURE"
        case .contact: return "BREAK LINE OF SIGHT TO RECOVER"
        case .cameraDamage: return TutorialCopy.firstEncounterCamera
        case .upgrade: return "CHOOSE ONE COUNTERMEASURE"
        case .complete: return ""
        }
    }

    public mutating func noteDisplacement(_ units: Int) {
        displacementUnits += max(0, units)
        if phase == .move, displacementUnits >= 96 {
            phase = .field
        }
    }

    public mutating func noteCameraInViewport() {
        guard phase == .field else { return }
        fieldTicks += 1
        if fieldTicks >= 60 { phase = .contact }
    }

    public mutating func noteContact(_ contacting: Bool) {
        if phase == .field, contacting {
            phase = .contact
        }
        if phase == .contact {
            if contacting {
                noContactTicks = 0
            } else {
                noContactTicks += 1
                if noContactTicks >= 30 { phase = .cameraDamage }
            }
        }
    }

    public mutating func noteCameraTargetable() {
        if phase == .contact || phase == .field {
            phase = .cameraDamage
        }
        if phase == .cameraDamage {
            cameraEligibleTicks += 1
            if cameraEligibleTicks >= 300 { phase = .upgrade }
        }
    }

    public mutating func noteCameraImpact() {
        if phase == .cameraDamage { phase = .upgrade }
    }

    public mutating func noteMobAComplete() {
        phase = .upgrade
    }

    public mutating func noteUpgradeSelected() {
        if phase == .upgrade { phase = .complete }
    }
}
