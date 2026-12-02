import Foundation
import SurveillanceCore

/// `run-shell.md` § 12 storage: today's medals, beside the day's best run
/// (`GhostStore`), keyed by seed and Replay Identity.
///
/// Application Support, one file per seed. Storing for a new seed removes
/// every other record, so a new day starts empty and the app keeps no medal
/// history beyond today's goal list.
enum MedalStore {
    private static let subdirectory = "DailyMedals"

    static func directoryURL(baseDirectory: URL? = nil) throws -> URL {
        try AppStorage.subdirectoryURL(subdirectory, baseDirectory: baseDirectory)
    }

    private static func fileURL(seed: UInt64, baseDirectory: URL? = nil) throws -> URL {
        try directoryURL(baseDirectory: baseDirectory).appendingPathComponent("\(seed).json")
    }

    /// The stored record for `seed`, or nil. Undecodable files are absent.
    static func load(seed: UInt64, baseDirectory: URL? = nil) -> MedalRecord? {
        guard let url = try? fileURL(seed: seed, baseDirectory: baseDirectory),
              let data = try? Data(contentsOf: url),
              let record = try? JSONDecoder().decode(MedalRecord.self, from: data),
              record.seed == seed
        else { return nil }
        return record
    }

    /// Today's earned set on `seed` under the running build's identity.
    static func earned(seed: UInt64, identity: ReplayIdentity = .current, baseDirectory: URL? = nil) -> Set<Medal> {
        MedalRecord.earned(load(seed: seed, baseDirectory: baseDirectory), seed: seed, identity: identity)
    }

    /// Adds `earned` to today's record and returns the medals new today.
    /// Never reports a medal as `NEW` if persistence to disk fails (`ADR-003`).
    @discardableResult
    static func record(
        earned: [Medal],
        seed: UInt64,
        identity: ReplayIdentity = .current,
        baseDirectory: URL? = nil
    ) -> Set<Medal> {
        if earned.isEmpty {
            if let directory = try? directoryURL(baseDirectory: baseDirectory) {
                AppStorage.pruneOtherSeedFiles(in: directory, keepingSeed: seed)
            }
            return []
        }
        let merged = MedalRecord.merging(
            load(seed: seed, baseDirectory: baseDirectory),
            earned: earned,
            seed: seed,
            identity: identity
        )
        do {
            let directory = try directoryURL(baseDirectory: baseDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = try fileURL(seed: seed, baseDirectory: baseDirectory)
            try JSONEncoder().encode(merged.record).write(to: url, options: .atomic)
            AppStorage.pruneOtherSeedFiles(in: directory, keepingSeed: seed)
            return merged.new
        } catch {
            return []
        }
    }
}
