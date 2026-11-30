import Foundation
import Testing
@testable import SurveillanceCore

/// Real-file archive QA. Classification is not receipt validity or acceptance.
@Suite(.serialized)
struct ReceiptArchiveQATests {
    private func withDirectory(_ body: (URL) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try body(directory)
    }

    @Test func malformedIdentityEntriesRemainUnrecognizedAndBytePreserved() throws {
        try withDirectory { directory in
            let samples = [
                "", "   \n\t", "not json", "{\"schemaVersion\":",
                "{\"schemaVersion\":123}", "{\"schemaVersion\":true}",
                "{\"schemaVersion\":null}", "{\"schemaVersion\":[\"run-receipt-002\"]}",
                "{\"schemaVersion\":{}}", "{\"schemaVersion\":\"run-receipt-999\"}",
                "{\"nested\":{\"schemaVersion\":\"run-receipt-002\"}}",
                "[{\"schemaVersion\":\"run-receipt-002\"}]"
            ]
            for (index, raw) in samples.enumerated() {
                try Data(raw.utf8).write(to: directory.appendingPathComponent("entry-\(index).json"))
            }
            let entries = try ReceiptArchive(directory: directory).listEntries()
            #expect(entries.count == samples.count)
            for (index, raw) in samples.enumerated() {
                let entry = try #require(entries.first { $0.filename == "entry-\(index).json" })
                #expect(entry.formatStatus == .unrecognized)
                #expect(Data(entry.serialized.utf8) == Data(raw.utf8))
            }
        }
    }

    @Test func hiddenAndNonJSONFilesAreExcludedWithoutReadingTheirBytes() throws {
        try withDirectory { directory in
            try Data("{}".utf8).write(to: directory.appendingPathComponent("visible.json"))
            // Distinct basenames avoid case-insensitive filesystem collisions.
            for name in [".hidden.json", "uppercase.JSON", "notes.txt", "draft.jsonl", "backup.json.bak"] {
                try Data([0xff, 0xfe, 0xfd]).write(to: directory.appendingPathComponent(name))
            }
            let entries = try ReceiptArchive(directory: directory).listEntries()
            #expect(entries.map(\.filename) == ["visible.json"])
        }
    }

    @Test func invalidUTF8FailsListingWithoutRewritingAnyFile() throws {
        try withDirectory { directory in
            let invalid = Data([0xff, 0xfe, 0xfd])
            let good = Data("{\"schemaVersion\":\"run-receipt-002\"}".utf8)
            let badURL = directory.appendingPathComponent("invalid.json")
            let goodURL = directory.appendingPathComponent("valid.json")
            try invalid.write(to: badURL)
            try good.write(to: goodURL)
            #expect(throws: ReceiptArchiveError.invalidReceipt) {
                try ReceiptArchive(directory: directory).listEntries()
            }
            #expect(try Data(contentsOf: badURL) == invalid)
            #expect(try Data(contentsOf: goodURL) == good)
        }
    }

    @Test func identityRecognitionDoesNotPromoteIncompleteReceiptsToVerified() throws {
        try withDirectory { directory in
            let samples: [(String, ReceiptArchiveFormatStatus)] = [
                (" \n{\"schemaVersion\":\"run-receipt-002\",\"player\":true}\t", .currentUnverified),
                ("\t{\"schemaVersion\":\"run-receipt-001\",\"upgrade\":\"jammer\"}\n", .historicalUnverified),
                ("{\"items\":[1,2,3]}", .unrecognized)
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
            }
        }
    }

    @Test func manyFilesUseControlledMetadataRatherThanFilesystemTimestampAssumptions() throws {
        try withDirectory { directory in
            let names = (0..<100).map { String(format: "receipt-%03d.json", $0) }
            for name in names.reversed() {
                try Data("{}".utf8).write(to: directory.appendingPathComponent(name))
            }
            var visited: [String] = []
            let entries = try ReceiptArchive(directory: directory).listEntries(creationDate: { url in
                visited.append(url.lastPathComponent)
                return Date(timeIntervalSince1970: 1_000)
            })
            #expect(entries.map(\.filename) == names)
            #expect(visited.count == names.count)
            #expect(Set(visited) == Set(names))
        }
    }
}
