import Testing
@testable import SurveillanceCore

@Suite(.serialized)
struct VisualLanguageTests {
    @Test func visualLanguageEncodesSalienceRolePaletteAnd25DContracts() throws {
        let language = try VisualLanguage.bundled()
        #expect(language.schemaVersion == "visual-language-002")
        #expect(language.visualVersion == "visual-civic-seam-002")
        #expect(language.filtering == "linearWithMipmaps")
        #expect(language.salience.map(\.rank) == Array(1...9))
        #expect(language.salience[0].surface == "player")
        #expect(language.spriteBoxes["playerAndStandardEnemy"] == AssetDimensions(width: 64, height: 64))
        #expect(language.spriteBoxes["algorithmicModerate"] == AssetDimensions(width: 96, height: 96))
        #expect(language.deliveryPixelBoxes["playerAndStandardEnemy"] == AssetDimensions(width: 256, height: 256))
        #expect(language.deliveryPixelBoxes["improperSearchDaemon"] == AssetDimensions(width: 320, height: 320))
        #expect(language.deliveryPixelBoxes["algorithmicModerate"] == AssetDimensions(width: 384, height: 384))
        #expect(language.deliveryPixelBoxes["cameraPole"] == AssetDimensions(width: 256, height: 384))
        #expect(language.projection?.groundRotationDegrees == 45.0)
        #expect(language.projection?.groundYScale == 0.5)
        #expect(language.readability?.runtimeOutlineReadback == false)
        #expect(language.atlases.count == 8)
        #expect(language.atlases.allSatisfy { $0.hasSuffix(".spriteatlas") })
        #expect(language.colorIsNotSoleCarrier)
        #expect(language.collisionNeverFromSpriteBounds)

        let arenaPresentation = try ArenaPresentation.bundled()
        #expect(arenaPresentation.solids.count == 14)
        #expect(arenaPresentation.omittedDecorationIds == ["dec-12", "dec-16"])
        #expect(arenaPresentation.exteriorSkirt.marginUnits == 512)
    }

    @Test func visualLanguageUnknownSchemaFailsClosed() throws {
        let json = #"{"schemaVersion":"visual-language-000"}"#.data(using: .utf8)!
        do {
            _ = try VisualLanguageLoader.decode(json)
            Issue.record("expected schema failure")
        } catch VisualLanguageError.schemaVersion {
        }
    }
}
