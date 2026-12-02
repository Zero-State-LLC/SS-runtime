import Foundation
import SurveillanceCore

/// T907: persists release-candidate and device-run evidence bundles.
enum ReleaseEvidenceStore {
    private static let subdirectory = "ReleaseEvidence"

    static func directoryURL(baseDirectory: URL? = nil) throws -> URL {
        try AppStorage.subdirectoryURL(subdirectory, baseDirectory: baseDirectory)
    }

    static func exportDeviceRunEvidence(_ evidence: DeviceRunEvidence, baseDirectory: URL? = nil) throws -> URL {
        let directory = try directoryURL(baseDirectory: baseDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let deviceToken = AppStorage.sanitizedFilenameComponent(evidence.deviceClass)
        let filename = "device-run-\(deviceToken)-\(evidence.consecutiveCompleteRuns).json"
        let url = directory.appendingPathComponent(filename)
        let payload = evidence.canonical().serialize()
        try payload.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func exportReleaseCandidateEvidence(
        playtestEvidence: [PlaytestEvidence] = [],
        deviceEvidence: [DeviceRunEvidence] = [],
        d013Settled: Bool = true,
        d021DeviceProfiling: D021Ceilings? = nil,
        baseDirectory: URL? = nil
    ) throws -> URL {
        let directory = try directoryURL(baseDirectory: baseDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let evidence = try ReleaseCandidateEvidenceCollector.collect(
            options: ReleaseCandidateEvidenceCollector.Options(
                playtestEvidence: playtestEvidence,
                deviceEvidence: deviceEvidence,
                d013Settled: d013Settled,
                d021DeviceProfiling: d021DeviceProfiling
            )
        )
        let filename = "release-candidate-\(evidence.peakDensityDigest.prefix(12)).json"
        let url = directory.appendingPathComponent(filename)
        try evidence.canonical().serialize().write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    static func playtestDirectoryURL(baseDirectory: URL? = nil) throws -> URL {
        let directory = try directoryURL(baseDirectory: baseDirectory).appendingPathComponent("PlaytestSessions", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func exportReleaseCandidateWithBundledPlaytests(
        deviceEvidence: [DeviceRunEvidence] = [],
        d013Settled: Bool = true,
        d021DeviceProfiling: D021Ceilings? = nil,
        baseDirectory: URL? = nil
    ) throws -> URL {
        let playtests = try PlaytestEvidenceLoader.loadAll(from: playtestDirectoryURL(baseDirectory: baseDirectory))
        let options = ReleaseCandidateEvidenceCollector.Options(
            playtestEvidence: playtests,
            deviceEvidence: deviceEvidence,
            d013Settled: d013Settled,
            d021DeviceProfiling: d021DeviceProfiling
        )
        let releaseCandidateURL = try exportReleaseCandidateEvidence(
            playtestEvidence: playtests,
            deviceEvidence: deviceEvidence,
            d013Settled: d013Settled,
            d021DeviceProfiling: d021DeviceProfiling,
            baseDirectory: baseDirectory
        )
        _ = try exportExpansionGateReport(options: options, baseDirectory: baseDirectory)
        return releaseCandidateURL
    }

    static func exportExpansionGateReport(
        options: ReleaseCandidateEvidenceCollector.Options = ReleaseCandidateEvidenceCollector.Options(),
        baseDirectory: URL? = nil
    ) throws -> URL {
        let directory = try directoryURL(baseDirectory: baseDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let report = try ExpansionGateReporter.evaluate(options: options)
        let filename = "expansion-gate-\(report.decision.rawValue.lowercased()).json"
        let url = directory.appendingPathComponent(filename)
        try report.canonical().serialize().write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

extension RunInstrumentation.Evidence {
    func makeDeviceRunEvidence(
        deviceClass: String,
        consecutiveCompleteRuns: Int,
        atlasMemoryBytes: UInt64?
    ) -> DeviceRunEvidence {
        DeviceRunEvidence.performanceFloor(
            deviceClass: deviceClass,
            consecutiveCompleteRuns: consecutiveCompleteRuns,
            frameTimePassesGateC: frameTime.passesGateC(),
            memoryWarnings: device.memoryWarningCount,
            thermalState: device.thermalState,
            residentMemoryBytes: device.residentMemoryBytes,
            atlasMemoryBytes: atlasMemoryBytes
        )
    }
}
