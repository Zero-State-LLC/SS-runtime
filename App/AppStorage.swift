import Foundation

/// Canonical Application Support path and daily-seed pruning helpers (`ADR-003`).
/// Every app persistence store resolves through `AppStorage` and accepts an
/// optional `baseDirectory` override for isolated temporary-directory tests.
enum AppStorage {
    static func subdirectoryURL(_ name: String, baseDirectory: URL? = nil) throws -> URL {
        let base: URL
        if let baseDirectory {
            base = baseDirectory
        } else {
            base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        }
        return base.appendingPathComponent(name, isDirectory: true)
    }

    /// Removes every `<otherSeed>.json` file in `directory` while keeping `<seed>.json`.
    static func pruneOtherSeedFiles(in directory: URL, keepingSeed seed: UInt64) {
        let keep = "\(seed).json"
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return
        }
        for name in entries where name != keep {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
    }

    /// Normalizes a hardware or label token (`"iPhone14,5"` -> `"iphone14_5"`) for safe filenames.
    static func sanitizedFilenameComponent(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var result = ""
        result.reserveCapacity(raw.count)
        for scalar in raw.lowercased().unicodeScalars {
            if scalar == " " {
                result.append("-")
            } else if scalar == "," || !allowed.contains(scalar) {
                result.append("_")
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result.isEmpty ? "unknown" : result
    }
}
