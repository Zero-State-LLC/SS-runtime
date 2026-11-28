/// Gate C frame-time and stability thresholds from acceptance.md (D-012: 60 Hz target).
public enum PerformanceThresholds {
    public static let frameTimeP50Ms = 16.67
    /// D-126 / Gate C: 17.0 ms accommodates sub-millisecond 60 Hz CADisplayLink
    /// jitter (16.68–16.95 ms) while catching real frame drops (> 17 ms).
    public static let frameTimeP95Ms = 17.0
    public static let frameTimeP99Ms = 25.0
    public static let frameTimeWorstMs = 50.0
    public static let sustainedPresentationFloorFps = 55
    public static let targetPresentationFps = 60

    /// D-021 ceilings are pending device profiling (T406). Core enforces known simulation bounds.
    public static let civicPoolCapacity = Targeting.activeCeiling
    public static let maxCameraCount = 8
}
