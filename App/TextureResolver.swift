import SpriteKit
import SurveillanceCore
import UIKit

/// Canonical SpriteKit texture loader for `visual-language-002` delivered files.
/// Resolves packed `.spriteatlas` subtextures first via `AtlasCatalog.shared`,
/// falling back to `RuntimeAssetBundle` PNG decoding in unbundled tests, and
/// applies `.linear` filtering with mipmaps.
@MainActor
enum TextureResolver {
    static func loadLinearMipmapped(deliveredFile: String) -> SKTexture? {
        if let atlasTexture = AtlasCatalog.shared.texture(forDeliveredFile: deliveredFile) {
            atlasTexture.filteringMode = .linear
            atlasTexture.usesMipmaps = true
            return atlasTexture
        }
        guard let url = RuntimeAssetBundle.url(forFile: deliveredFile),
              let image = UIImage(contentsOfFile: url.path)
        else { return nil }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        return texture
    }
}
