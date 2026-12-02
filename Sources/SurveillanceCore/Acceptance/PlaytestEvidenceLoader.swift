import Foundation

public enum PlaytestEvidenceError: Equatable, Sendable, Error {
    case invalidJSON
    case invalidTaskId
    case emptySessions
}

public enum PlaytestEvidenceLoader {
    public static func load(json: Data) throws -> PlaytestEvidence {
        guard let object = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              let taskId = object["taskId"] as? String,
              taskId == "T903" || taskId == "T904",
              let rawSessions = object["sessions"] as? [[String: Any]],
              !rawSessions.isEmpty
        else {
            throw PlaytestEvidenceError.invalidJSON
        }

        let sessions = try rawSessions.map { raw -> PlaytestSessionRecord in
            guard let participantId = raw["participantId"] as? String,
                  let onboarding = JSONScalar.bool(raw["completedOnboardingWithoutInstruction"]),
                  let exposure = JSONScalar.bool(raw["describedExposureCorrectly"])
            else {
                throw PlaytestEvidenceError.invalidJSON
            }
            let replay: Bool
            if let rawReplay = raw["beganVoluntaryReplay"], !(rawReplay is NSNull) {
                guard let parsed = JSONScalar.bool(rawReplay) else {
                    throw PlaytestEvidenceError.invalidJSON
                }
                replay = parsed
            } else {
                replay = false
            }
            let duration: Double?
            if let rawDuration = raw["competentRunDurationMinutes"], !(rawDuration is NSNull) {
                guard let parsed = JSONScalar.double(rawDuration) else {
                    throw PlaytestEvidenceError.invalidJSON
                }
                duration = parsed
            } else {
                duration = nil
            }
            func optionalBool(_ key: String) throws -> Bool? {
                guard let rawVal = raw[key], !(rawVal is NSNull) else { return nil }
                guard let parsed = JSONScalar.bool(rawVal) else {
                    throw PlaytestEvidenceError.invalidJSON
                }
                return parsed
            }
            return PlaytestSessionRecord(
                participantId: participantId,
                completedOnboardingWithoutInstruction: onboarding,
                describedExposureCorrectly: exposure,
                beganVoluntaryReplay: replay,
                competentRunDurationMinutes: duration,
                noUnresolvedConfusion: try optionalBool("noUnresolvedConfusion"),
                identifiedSurveillanceAsDefining: try optionalBool("identifiedSurveillanceAsDefining"),
                distinguishedRolesWithoutLegend: try optionalBool("distinguishedRolesWithoutLegend")
            )
        }

        return PlaytestEvidence(taskId: taskId, sessions: sessions)
    }

    public static func loadAll(from directory: URL) throws -> [PlaytestEvidence] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension == "json" }

        return try urls.map { url in
            try load(json: Data(contentsOf: url))
        }
    }
}
