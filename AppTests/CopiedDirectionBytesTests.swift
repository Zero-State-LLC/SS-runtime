import CryptoKit
import Foundation
import Testing
@testable import SurveillanceCore

/// BP-002 / `visual-language-002`: every directional Player clip (`hurt`, `defeat`,
/// `extraction`, `move`, `settle`) ships true 4-facing `@4x.png` artwork with
/// distinct digests per direction rather than duplicating south-facing bytes.
@Suite struct CopiedDirectionBytesTests {
    @Test func playerDirectionalClipsShipDistinctFourFacingArtwork() throws {
        let clips = [
            ("player_hurt", 3),
            ("player_defeat", 6),
            ("player_extraction", 8),
            ("player_settle", 4),
            ("player_move", 16)
        ]
        for (clip, count) in clips {
            for index in 1...count {
                let frame = String(format: "%02d", index)
                var digests: Set<String> = []
                for direction in ["n", "e", "s", "w"] {
                    let name = "actor_\(clip)_\(direction)_\(frame)@4x.png"
                    let data = try bytes(name)
                    #expect(!data.isEmpty, "\(name)")
                    digests.insert(sha256(data))
                }
                #expect(digests.count == 4, "\(clip) frame \(frame) must have 4 distinct facings")
            }
        }
    }

    private func bytes(_ name: String) throws -> Data {
        let url = try #require(RuntimeAssetBundle.url(forFile: name), "missing \(name)")
        return try Data(contentsOf: url)
    }

    private func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
