public enum HUDScaleSetting: Int, Equatable, Sendable, CaseIterable, Codable {
    case standard = 1000
    case large = 1150
    case extraLarge = 1300
}

/// The presentation facts a receipt may declare, per ER-007 (`ADR-005`).
/// Defined in `Events/` alongside `RunReceipt` so `Events/` never depends upward
/// on `Presentation/`. Deliberately excludes mix levels.
public struct PresentationReceiptMetadata: Equatable, Sendable, Codable {
    public var tutorialsEnabled: Bool
    public var hudScale: HUDScaleSetting
    public var handedness: Handedness
    public var reducedMotion: Bool
    public var reducedFlash: Bool
    public var reducedSensory: Bool

    public init(
        tutorialsEnabled: Bool = true,
        hudScale: HUDScaleSetting = .standard,
        handedness: Handedness = .right,
        reducedMotion: Bool = false,
        reducedFlash: Bool = false,
        reducedSensory: Bool = false
    ) {
        self.tutorialsEnabled = tutorialsEnabled
        self.hudScale = hudScale
        self.handedness = handedness
        self.reducedMotion = reducedMotion
        self.reducedFlash = reducedFlash
        self.reducedSensory = reducedSensory
    }

    public static let `default` = PresentationReceiptMetadata()

    public var canonical: CanonicalJSON {
        .object([
            "tutorialsEnabled": .bool(tutorialsEnabled),
            "hudScale": .integer(Int64(hudScale.rawValue)),
            "handedness": .string(handedness.rawValue),
            "reducedMotion": .bool(reducedMotion),
            "reducedFlash": .bool(reducedFlash),
            "reducedSensory": .bool(reducedSensory)
        ])
    }
}
