/// D-128: Stage A pre-release / TestFlight qualification (`SA-001`–`SA-006`).
/// Separates emulated, cross-ISA, scripted-pacing, and visual-plate readiness
/// from Stage B (`ExpansionGateDecision`), which requires physical D-020 hardware
/// and external human playtesters.
public enum StageADecision: String, Equatable, Sendable {
    case qualified = "STAGE_A_QUALIFIED"
    case failed = "STAGE_A_FAILED"
    case pending = "STAGE_A_PENDING"
}

public enum StageACheckStatus: String, Equatable, Sendable {
    case passed = "passed"
    case failed = "failed"
    case pending = "pending"
}

public struct StageAInputs: Equatable, Sendable {
    /// SA-001: automated core, receipt-v2 (`F-018`), and shipping PNG deduplication.
    public var sa001AutomatedAndBundle: StageACheckStatus
    /// SA-002: `arm64` Darwin + `x86_64` Linux deterministic replay parity.
    public var sa002CrossISAReplayParity: StageACheckStatus
    /// SA-003: 4-profile iOS Simulator matrix (`SE 3rd gen`, `floor`, `standard`, `Pro 60 Hz`).
    public var sa003SimulatorMatrix: StageACheckStatus
    /// SA-004: scripted `ss-rules-015` bot pacing median in `5.0...8.0` minutes (`nil` = pending).
    public var competentWinningMedianMinutes: Double?
    /// SA-005 (technical): whole-scene native, 50%, grayscale, and deuteranopia plates exported.
    public var sa005WholeScenePlatesExported: StageACheckStatus
    /// SA-005 (owner): explicit owner visual acceptance against `street-corner-approved-concept.png`.
    public var sa005OwnerVisualAcceptance: StageACheckStatus
    /// SA-006: open severity-1 and severity-2 defect counts (`DefectRegistry`).
    public var openSeverityOneDefects: Int
    public var openSeverityTwoDefects: Int

    public init(
        sa001AutomatedAndBundle: StageACheckStatus = .pending,
        sa002CrossISAReplayParity: StageACheckStatus = .pending,
        sa003SimulatorMatrix: StageACheckStatus = .pending,
        competentWinningMedianMinutes: Double? = nil,
        sa005WholeScenePlatesExported: StageACheckStatus = .pending,
        sa005OwnerVisualAcceptance: StageACheckStatus = .pending,
        openSeverityOneDefects: Int = DefectRegistry.openSeverityOneDefects,
        openSeverityTwoDefects: Int = DefectRegistry.openSeverityTwoDefects
    ) {
        self.sa001AutomatedAndBundle = sa001AutomatedAndBundle
        self.sa002CrossISAReplayParity = sa002CrossISAReplayParity
        self.sa003SimulatorMatrix = sa003SimulatorMatrix
        self.competentWinningMedianMinutes = competentWinningMedianMinutes
        self.sa005WholeScenePlatesExported = sa005WholeScenePlatesExported
        self.sa005OwnerVisualAcceptance = sa005OwnerVisualAcceptance
        self.openSeverityOneDefects = openSeverityOneDefects
        self.openSeverityTwoDefects = openSeverityTwoDefects
    }

    public var sa004ScriptedPacing: StageACheckStatus {
        guard let median = competentWinningMedianMinutes else { return .pending }
        guard median.isFinite else { return .failed }
        return (5.0...8.0).contains(median) ? .passed : .failed
    }
}

public struct StageAQualificationReport: Equatable, Sendable {
    public var schemaVersion: String
    public var specificationCommit: String
    public var identity: ReplayIdentity
    public var decision: StageADecision
    public var inputs: StageAInputs

    public init(
        schemaVersion: String = "stage-a-qualification-001",
        specificationCommit: String = ContractVersions.specificationCommit,
        identity: ReplayIdentity = .current,
        decision: StageADecision,
        inputs: StageAInputs
    ) {
        self.schemaVersion = schemaVersion
        self.specificationCommit = specificationCommit
        self.identity = identity
        self.decision = decision
        self.inputs = inputs
    }

    public func canonical() -> CanonicalJSON {
        let medianMilliseconds: CanonicalJSON = inputs.competentWinningMedianMinutes.map {
            .integer(Int64(($0 * 60_000.0).rounded()))
        } ?? .null
        return .object([
            "schemaVersion": .string(schemaVersion),
            "specificationCommit": .string(specificationCommit),
            "identity": .object([
                "rulesetVersion": .string(identity.rulesetVersion),
                "contentVersion": .string(identity.contentVersion),
                "arenaVersion": .string(identity.arenaVersion),
                "replaySchemaVersion": .string(identity.replaySchemaVersion)
            ]),
            "decision": .string(decision.rawValue),
            "checks": .object([
                "SA-001": .string(inputs.sa001AutomatedAndBundle.rawValue),
                "SA-002": .string(inputs.sa002CrossISAReplayParity.rawValue),
                "SA-003": .string(inputs.sa003SimulatorMatrix.rawValue),
                "SA-004": .string(inputs.sa004ScriptedPacing.rawValue),
                "SA-005-plates": .string(inputs.sa005WholeScenePlatesExported.rawValue),
                "SA-005-owner": .string(inputs.sa005OwnerVisualAcceptance.rawValue)
            ]),
            "competentWinningMedianMs": medianMilliseconds,
            "openSeverityOneDefects": .integer(Int64(inputs.openSeverityOneDefects)),
            "openSeverityTwoDefects": .integer(Int64(inputs.openSeverityTwoDefects))
        ])
    }
}

public enum StageAQualificationEvaluator {
    public static func evaluate(_ inputs: StageAInputs) -> StageADecision {
        if inputs.openSeverityOneDefects > 0 || inputs.openSeverityTwoDefects > 0 {
            return .failed
        }
        let statuses: [StageACheckStatus] = [
            inputs.sa001AutomatedAndBundle,
            inputs.sa002CrossISAReplayParity,
            inputs.sa003SimulatorMatrix,
            inputs.sa004ScriptedPacing,
            inputs.sa005WholeScenePlatesExported,
            inputs.sa005OwnerVisualAcceptance
        ]
        if statuses.contains(.failed) {
            return .failed
        }
        if statuses.contains(.pending) {
            return .pending
        }
        return .qualified
    }

    public static func report(_ inputs: StageAInputs) -> StageAQualificationReport {
        StageAQualificationReport(decision: evaluate(inputs), inputs: inputs)
    }
}
