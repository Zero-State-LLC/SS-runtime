import Foundation
import SurveillanceCore

/// ER-006: persists terminal run receipts to Application Support.
enum ReceiptStore {
    private static let subdirectory = "RunReceipts"

    static func directoryURL(baseDirectory: URL? = nil) throws -> URL {
        try AppStorage.subdirectoryURL(subdirectory, baseDirectory: baseDirectory)
    }

    static func archive(baseDirectory: URL? = nil) throws -> ReceiptArchive {
        ReceiptArchive(directory: try directoryURL(baseDirectory: baseDirectory))
    }

    /// Archives the receipt of a finished run. `upgradeSelectionPending` is not
    /// finished (`RunOutcome.isTerminal`): treating "not playing" as over
    /// archived the upgrade gate and then never the run's real end.
    @discardableResult
    static func persistTerminalReceipt(
        for state: WorldState,
        presentation: PresentationReceiptMetadata = .default,
        baseDirectory: URL? = nil
    ) throws -> ReceiptArchiveEntry? {
        guard state.outcome.isTerminal else { return nil }
        let receipt = RunReceipt(state, presentation: presentation)
        return try archive(baseDirectory: baseDirectory).store(receipt)
    }
}
