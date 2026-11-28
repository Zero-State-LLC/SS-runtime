import OSLog
import SurveillanceCore

/// Invalid identities never escape this gate. Current callers draw procedural
/// shapes and use these strings as node names, so a sentinel preserves the
/// readable shape without looking up an unapproved asset.
enum RuntimeAssetRegistry {
    static let presentation = try? PresentationAssetRegistry.bundled()
    static let unavailable = "runtime_asset_unavailable"
    private static let logger = Logger(subsystem: "com.zer0state.surveillancesurvivor", category: "AssetRegistry")

    static func require(_ assetId: String, diagnose: (String) -> Void = report) -> String {
        guard let presentation, (try? presentation.require(assetId)) != nil else {
            diagnose("Rejected runtime asset ID: \(assetId); registry unavailable or ID unreachable")
            return unavailable
        }
        return assetId
    }

    private static func report(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }

    enum HUD {
        static let integrityFrame = require("hud_integrity_frame")
        static let exposureBar = require("hud_exposure_bar")
        static let bossBar = require("hud_boss_bar")
        static let cameraNotchFull = require("hud_camera_notch_full")
        static let cameraNotchEmpty = require("hud_camera_notch_empty")
        static let stickBase = require("control_stick_base")
        static let stickKnob = require("control_stick_knob")
        static let dodge = require("control_dodge")
        static let pause = require("control_pause")
        static let extractionRing = require("hud_extraction_ring")

        static func upgradeBadge(for upgrade: UpgradeID) -> String {
            switch upgrade {
            case .signalJammer: require("hud_upgrade_signal_jammer")
            case .ricochetPulse: require("hud_upgrade_ricochet_pulse")
            case .ghostStep: require("hud_upgrade_ghost_step")
            }
        }
    }
}
