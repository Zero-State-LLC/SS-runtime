import Foundation
import SurveillanceCore

/// `run-shell.md` § 8 and § 10.2: the one stored run the app keeps — today's
/// best on the Daily Run seed — which exists only to drive the ghost.
///
/// Application Support, keyed by seed. Storing a best for a new seed removes
/// every other record, so the app never accumulates a run history (§ 8: the
/// stored run "is never listed").
enum GhostStore {
    private static let subdirectory = "DailyGhost"

    static func directoryURL(baseDirectory: URL? = nil) throws -> URL {
        try AppStorage.subdirectoryURL(subdirectory, baseDirectory: baseDirectory)
    }

    private static func fileURL(seed: UInt64, baseDirectory: URL? = nil) throws -> URL {
        try directoryURL(baseDirectory: baseDirectory).appendingPathComponent("\(seed).json")
    }

    /// The stored record for `seed`, or nil. A file that fails to decode is
    /// untrusted input and is treated as absent.
    static func load(seed: UInt64, baseDirectory: URL? = nil) -> GhostRecord? {
        guard let url = try? fileURL(seed: seed, baseDirectory: baseDirectory),
              let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(GhostRecord.self, from: data),
              record.seed == seed
        else { return nil }
        return record
    }

    /// Stores `record` when it beats the stored best on its seed and Replay
    /// Identity. Returns true when it was stored.
    @discardableResult
    static func storeIfBest(_ record: GhostRecord, baseDirectory: URL? = nil) -> Bool {
        let stored = load(seed: record.seed, baseDirectory: baseDirectory)
        guard GhostRecord.replaces(
            stored,
            candidateTicks: record.ticks,
            seed: record.seed,
            identity: record.identity
        ) else { return false }
        do {
            let directory = try directoryURL(baseDirectory: baseDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(record)
            try data.write(to: try fileURL(seed: record.seed, baseDirectory: baseDirectory), options: .atomic)
            AppStorage.pruneOtherSeedFiles(in: directory, keepingSeed: record.seed)
            return true
        } catch {
            return false
        }
    }
}
