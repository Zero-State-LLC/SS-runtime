import Foundation
import Testing
@testable import SurveillanceCore

@Suite(.serialized)
struct ReceiptArchiveCompatibilityTests {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    @Test func mixedReadsPreserveExactBytesWithoutCertifyingStructure() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Deliberately incomplete and schema-invalid legacy evidence remains recognizable.
        let samples: [(String, ReceiptArchiveFormatStatus)] = [
            (" {\n\"schemaVersion\":\"run-receipt-001\",\"upgrade\":\"signalJammer\"}\n", .historicalUnverified),
            ("{\"schemaVersion\":\"run-receipt-002\",\"player\":false}", .currentUnverified),
            ("{\"schemaVersion\":\"future\"}", .unrecognized),
            ("{\"schemaVersion\":\"run-receipt-001\",", .unrecognized),
            ("{}", .unrecognized),
            ("{\"schemaVersion\":42}", .unrecognized),
            ("{\"schemaVersion\":null}", .unrecognized),
            ("[\"run-receipt-002\"]", .unrecognized),
            ("\"run-receipt-002\"", .unrecognized)
        ]
        for (index, sample) in samples.enumerated() {
            try Data(sample.0.utf8).write(to: directory.appendingPathComponent("sample-\(index).json"))
        }
        let entries = try ReceiptArchive(directory: directory).listEntries()
        #expect(entries.count == samples.count)
        for (index, sample) in samples.enumerated() {
            let entry = try #require(entries.first { $0.filename == "sample-\(index).json" })
            #expect(entry.formatStatus == sample.1)
            #expect(Data(entry.serialized.utf8) == Data(sample.0.utf8))
            #expect(try Data(contentsOf: directory.appendingPathComponent(entry.filename)) == Data(sample.0.utf8))
        }
    }

    @Test func observedNonconformingV1ReceiptRemainsHistoricalWithoutRewrite() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let original = try Data(contentsOf: root.appendingPathComponent("scripts/fixtures/receipt-v1-observed.json"))
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let historicalURL = directory.appendingPathComponent("observed-v1.json")
        try original.write(to: historicalURL)
        let archive = ReceiptArchive(directory: directory)
        let receipt = RunReceipt(try Simulation.make(seed: 1).state)
        _ = try archive.store(receipt)
        let entries = try archive.listEntries()
        let historical = try #require(entries.first { $0.filename == "observed-v1.json" })
        #expect(historical.formatStatus == .historicalUnverified)
        #expect(Data(historical.serialized.utf8) == original)
        #expect(try Data(contentsOf: historicalURL) == original)
        #expect(entries.count == 2)
    }

    @Test func unsupportedWritesHaveNoDirectoryOrRetentionSideEffects() throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("archive")
        let archive = ReceiptArchive(directory: directory)
        var receipt = RunReceipt(try Simulation.make(seed: 1).state)
        for identity in ["run-receipt-001", "future", ""] {
            receipt.schemaVersion = identity
            #expect(throws: ReceiptArchiveError.invalidReceipt) { try archive.store(receipt) }
            #expect(!FileManager.default.fileExists(atPath: directory.path))
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for index in 0..<51 {
            try Data("legacy-\(index)".utf8).write(to: directory.appendingPathComponent("old-\(index).json"))
        }
        for identity in ["run-receipt-001", "future", ""] {
            receipt.schemaVersion = identity
            #expect(throws: ReceiptArchiveError.invalidReceipt) { try archive.store(receipt) }
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 51)
            for index in 0..<51 {
                #expect(try Data(contentsOf: directory.appendingPathComponent("old-\(index).json")) == Data("legacy-\(index)".utf8))
            }
        }
    }

    @Test func currentWritesRetainNewestFiftyAcrossMixedEntries() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let identities = ["run-receipt-001", "run-receipt-002", "future"]
        for index in 0..<50 {
            let text = "{\"schemaVersion\":\"\(identities[index % identities.count])\"}"
            try Data(text.utf8).write(to: directory.appendingPathComponent(String(format: "old-%02d.json", index)))
        }
        let archive = ReceiptArchive(directory: directory)
        let before = try archive.listEntries()
        let oldest = try #require(before.first)
        let receipt = RunReceipt(try Simulation.make(seed: 1).state)
        #expect(receipt.schemaVersion == "run-receipt-002")
        let stored = try archive.store(receipt)
        #expect(stored.formatStatus == .currentUnverified)
        #expect(stored.serialized == receipt.canonical().serialize())
        let after = try archive.listEntries()
        #expect(after.count == 50)
        #expect(!after.contains { $0.filename == oldest.filename })
        #expect(after.contains(stored))
        for entry in before.dropFirst() {
            #expect(after.contains(entry))
            #expect(try Data(contentsOf: directory.appendingPathComponent(entry.filename)) == Data(entry.serialized.utf8))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 50)
    }

    @Test func sameTimestampReceiptsFormatUTCAndTieBreakByCanonicalUTF8Filename() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let fixedDate = Date(timeIntervalSince1970: 1_795_910_405) // 2026-11-29T00:00:05Z
        let r1 = RunReceipt(try Simulation.make(seed: 1).state)
        #expect(ReceiptArchive.filename(for: r1, at: fixedDate).hasPrefix("run-20261129T000005Z-"))

        let names = ["run-same-z.json", "run-same-B.json", "run-same-a.json"]
        for name in names {
            let url = directory.appendingPathComponent(name)
            try Data("{\"schemaVersion\":\"run-receipt-002\"}".utf8).write(to: url)
        }
        var sampledNames: [String] = []
        let entries = try ReceiptArchive(directory: directory).listEntries(creationDate: { url in
            sampledNames.append(url.lastPathComponent)
            return fixedDate
        })
        #expect(sampledNames.count == names.count)
        #expect(Set(sampledNames) == Set(names))
        let listed = entries.map(\.filename)
        // UTF-8 byte order places uppercase 'B' (0x42) before lowercase 'a' (0x61) and 'z' (0x7A).
        #expect(listed == ["run-same-B.json", "run-same-a.json", "run-same-z.json"])
        #expect(entries.allSatisfy { $0.formatStatus == .currentUnverified })
        #expect(entries.allSatisfy { $0.serialized == "{\"schemaVersion\":\"run-receipt-002\"}" })
    }

    @Test func creationDatesTakePriorityOverFilenamesAndMissingDatesSortOldest() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let samples: [(String, String, ReceiptArchiveFormatStatus)] = [
            ("a-new.json", "{\"schemaVersion\":\"run-receipt-002\"}", .currentUnverified),
            ("z-old.json", " {\"schemaVersion\":\"run-receipt-001\"}\n", .historicalUnverified),
            ("B-missing.json", "{\"schemaVersion\":\"future\"}", .unrecognized),
            ("A-error.json", "not JSON", .unrecognized)
        ]
        for (name, text, _) in samples {
            try Data(text.utf8).write(to: directory.appendingPathComponent(name))
        }
        // Filtering remains real, including hidden JSON and non-JSON files.
        for name in [".hidden.json", "ignored.txt"] {
            try Data([0xFF]).write(to: directory.appendingPathComponent(name))
        }
        var sampledNames: [String] = []
        let entries = try ReceiptArchive(directory: directory).listEntries(creationDate: { url in
            let name = url.lastPathComponent
            sampledNames.append(name)
            switch name {
            case "a-new.json": return Date(timeIntervalSince1970: 200)
            case "z-old.json": return Date(timeIntervalSince1970: 100)
            case "B-missing.json": return nil
            case "A-error.json": throw CocoaError(.fileReadUnknown)
            default:
                Issue.record("Unexpected metadata read: \(name)")
                return nil
            }
        })
        #expect(sampledNames.count == samples.count)
        #expect(Set(sampledNames) == Set(samples.map { $0.0 }))
        #expect(entries.map(\.filename) == ["A-error.json", "B-missing.json", "z-old.json", "a-new.json"])
        for (name, text, status) in samples {
            let entry = try #require(entries.first { $0.filename == name })
            #expect(entry.formatStatus == status)
            #expect(Data(entry.serialized.utf8) == Data(text.utf8))
            #expect(try Data(contentsOf: directory.appendingPathComponent(name)) == Data(text.utf8))
        }
    }

    @Test func orderingUsesRawUTF8ForCanonicallyEquivalentNames() {
        let date = Date(timeIntervalSince1970: 100)
        let composed = "run-\u{00E9}.json"
        let decomposed = "run-e\u{0301}.json"
        #expect(composed == decomposed)
        #expect(Array(composed.utf8) != Array(decomposed.utf8))
        // Filesystems may collapse these names. Exercise the production predicate in memory.
        let expected = ["run-B.json", "run-a.json", decomposed, "run-z.json", composed]
        for input in [expected, Array(expected.reversed()), [composed, "run-z.json", "run-B.json", decomposed, "run-a.json"]] {
            let ordered = input.sorted { ReceiptArchive.precedes((date, $0), (date, $1)) }
            // String equality alone would hide a reversal of canonically equivalent spellings.
            #expect(ordered.map { Array($0.utf8) } == expected.map { Array($0.utf8) })
        }
        #expect(ReceiptArchive.precedes((date, decomposed), (date, composed)))
        #expect(!ReceiptArchive.precedes((date, composed), (date, decomposed)))
        for name in expected {
            #expect(!ReceiptArchive.precedes((date, name), (date, name)))
        }
        let later = date.addingTimeInterval(1)
        #expect(ReceiptArchive.precedes((date, composed), (later, decomposed)))
        #expect(!ReceiptArchive.precedes((later, decomposed), (date, composed)))
    }
}
