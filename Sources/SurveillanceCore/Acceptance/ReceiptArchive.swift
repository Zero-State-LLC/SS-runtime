import Foundation

/// ER-006: atomic receipt persistence with 50-receipt retention.
public enum ReceiptArchiveError: Equatable, Sendable, Error {
    case invalidReceipt
    case writeFailed
}

public enum ReceiptArchiveFormatStatus: Equatable, Sendable {
    case currentUnverified
    case historicalUnverified
    case unrecognized
}

public struct ReceiptArchiveEntry: Equatable, Sendable {
    public var filename: String
    public var digestPrefix: String
    public var serialized: String

    /// Recognizes only the declared identity, never schema conformance.
    public var formatStatus: ReceiptArchiveFormatStatus {
        guard let data = serialized.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let fields = object as? [String: Any],
              let identity = fields["schemaVersion"] as? String else {
            return .unrecognized
        }
        switch identity {
        case ContractVersions.runReceipt: return .currentUnverified
        case "run-receipt-001": return .historicalUnverified
        default: return .unrecognized
        }
    }

    public init(filename: String, digestPrefix: String, serialized: String) {
        self.filename = filename
        self.digestPrefix = digestPrefix
        self.serialized = serialized
    }
}

public struct ReceiptArchive {
    public static let retentionLimit = 50

    private let directory: URL
    private let fileManager: FileManager
    private let clock: @Sendable () -> Date

    public init(
        directory: URL,
        fileManager: FileManager = .default,
        clock: @escaping @Sendable () -> Date = Date.init
    ) {
        self.directory = directory
        self.fileManager = fileManager
        self.clock = clock
    }

    public func store(_ receipt: RunReceipt) throws -> ReceiptArchiveEntry {
        guard receipt.schemaVersion == ContractVersions.runReceipt else {
            throw ReceiptArchiveError.invalidReceipt
        }
        let canonical = receipt.canonical()
        let serialized = canonical.serialize()
        guard serialized.utf8.count > 0, receipt.finalDigest.count >= 12 else {
            throw ReceiptArchiveError.invalidReceipt
        }

        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = Self.filename(for: receipt, at: clock())
        let destination = directory.appendingPathComponent(filename)
        let temporary = directory.appendingPathComponent(".\(filename).tmp")

        guard let data = serialized.data(using: .utf8) else {
            throw ReceiptArchiveError.writeFailed
        }

        do {
            try data.write(to: temporary, options: .atomic)
            if fileManager.fileExists(atPath: destination.path) {
                try fileManager.removeItem(at: destination)
            }
            try fileManager.moveItem(at: temporary, to: destination)
            try enforceRetentionLimit()
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw ReceiptArchiveError.writeFailed
        }

        return ReceiptArchiveEntry(
            filename: filename,
            digestPrefix: String(receipt.finalDigest.prefix(12)),
            serialized: serialized
        )
    }

    public func listEntries() throws -> [ReceiptArchiveEntry] {
        try listEntries(creationDate: { url in
            try url.resourceValues(forKeys: [.creationDateKey]).creationDate
        })
    }

    // Keep filesystem reads real while allowing tests to establish exact timestamp ties.
    func listEntries(creationDate: (URL) throws -> Date?) throws -> [ReceiptArchiveEntry] {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let candidates = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "json" }
        .map { url -> (url: URL, date: Date, name: String) in
            let date = (try? creationDate(url)) ?? .distantPast
            return (url, date, url.lastPathComponent)
        }
        .sorted { lhs, rhs in
            Self.precedes((lhs.date, lhs.name), (rhs.date, rhs.name))
        }

        return try candidates.map { item in
            let data = try Data(contentsOf: item.url)
            guard let serialized = String(data: data, encoding: .utf8) else {
                throw ReceiptArchiveError.invalidReceipt
            }
            let digestPrefix = Self.digestPrefix(fromFilename: item.name)
            return ReceiptArchiveEntry(
                filename: item.name,
                digestPrefix: digestPrefix,
                serialized: serialized
            )
        }
    }

    // Compare raw UTF-8, including canonically equivalent but byte-distinct names.
    static func precedes(_ lhs: (date: Date, name: String), _ rhs: (date: Date, name: String)) -> Bool {
        if lhs.date != rhs.date { return lhs.date < rhs.date }
        return lhs.name.utf8.lexicographicallyPrecedes(rhs.name.utf8)
    }

    private func enforceRetentionLimit() throws {
        let entries = try listEntries()
        guard entries.count > Self.retentionLimit else { return }
        let overflow = entries.count - Self.retentionLimit
        for entry in entries.prefix(overflow) {
            let url = directory.appendingPathComponent(entry.filename)
            try fileManager.removeItem(at: url)
        }
    }

    public static func filename(for receipt: RunReceipt, at date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(
            format: "%04d%02d%02dT%02d%02d%02dZ",
            parts.year ?? 1970,
            parts.month ?? 1,
            parts.day ?? 1,
            parts.hour ?? 0,
            parts.minute ?? 0,
            parts.second ?? 0
        )
        let prefix = String(receipt.finalDigest.prefix(12))
        return "run-\(stamp)-\(prefix).json"
    }

    public static func digestPrefix(fromFilename filename: String) -> String {
        let base = (filename as NSString).deletingPathExtension
        guard let suffix = base.split(separator: "-").last else { return "" }
        return String(suffix)
    }
}
