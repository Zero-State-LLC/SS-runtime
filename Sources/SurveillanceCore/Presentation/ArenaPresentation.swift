import Foundation

/// Presentation registration contract (`arena-presentation-001`) mapping each
/// authoritative arena solid, exterior skirt, and street-kit decoration rule
/// onto the permanent 2.5D world scene graph without mutating `civic-seam-arena-004`.
public struct ArenaPresentation: Equatable, Sendable {
    public struct NormalizedAnchor: Equatable, Sendable {
        public var x: Double
        public var y: Double
    }

    public struct SolidRegistration: Equatable, Sendable {
        public var solidId: String
        public var assetId: String
        public var styleFamily: String
        public var wallHeightUnits: Int
        public var fillsProjectedFootprintDiamond: Bool
        public var occludesActorsBehind: Bool
        public var occlusionAlpha: Double
        public var logicalCanvasUnits: AssetDimensions
        public var deliveryDimensions: AssetDimensions
        public var footprintCenterAnchorNormalized: NormalizedAnchor
    }

    public struct ExteriorSkirt: Equatable, Sendable {
        public var marginUnits: Int
        public var assetId: String
        public var boundaryCurbWidthUnits: Int
    }

    public var schemaVersion: String
    public var arenaVersion: String
    public var groundRotationDegrees: Double
    public var groundYScale: Double
    public var exteriorSkirt: ExteriorSkirt
    public var solids: [SolidRegistration]
    public var omittedDecorationIds: Set<String>

    public var solidsById: [String: SolidRegistration] {
        Dictionary(uniqueKeysWithValues: solids.map { ($0.solidId, $0) })
    }

    public static func bundled() throws -> ArenaPresentation {
        try ArenaPresentationLoader.decode(SpecBundle.contract(ContractVersions.arenaPresentation))
    }
}

public enum ArenaPresentationError: Equatable, Sendable, Error {
    case invalidJSON
    case schemaVersion
}

enum ArenaPresentationLoader {
    static func decode(_ data: Data) throws -> ArenaPresentation {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ArenaPresentationError.invalidJSON
        }
        guard root["schemaVersion"] as? String == "arena-presentation-001",
              let arenaVersion = root["arenaVersion"] as? String, !arenaVersion.isEmpty
        else {
            throw ArenaPresentationError.schemaVersion
        }
        guard let proj = root["projection"] as? [String: Any],
              let rot = doubleValue(proj["groundRotationDegrees"]), rot == 45.0,
              let yScale = doubleValue(proj["groundYScale"]), yScale == 0.5,
              let skirt = root["exteriorSkirt"] as? [String: Any],
              let margin = intValue(skirt["marginUnits"]), margin >= 256,
              let skirtAsset = skirt["assetId"] as? String, !skirtAsset.isEmpty,
              let curbWidth = intValue(skirt["boundaryCurbWidthUnits"]), curbWidth >= 1,
              let rawSolids = root["solids"] as? [[String: Any]], rawSolids.count == 14,
              let omitted = root["omittedDecorationIds"] as? [String]
        else {
            throw ArenaPresentationError.invalidJSON
        }
        var solids: [ArenaPresentation.SolidRegistration] = []
        solids.reserveCapacity(rawSolids.count)
        for row in rawSolids {
            guard let solidId = row["solidId"] as? String, !solidId.isEmpty,
                  let assetId = row["assetId"] as? String, !assetId.isEmpty,
                  let style = row["styleFamily"] as? String, !style.isEmpty,
                  let wallHeight = intValue(row["wallHeightUnits"]), wallHeight >= 8,
                  let fillsDiamond = row["fillsProjectedFootprintDiamond"] as? Bool,
                  let occludes = row["occludesActorsBehind"] as? Bool,
                  let occAlpha = doubleValue(row["occlusionAlpha"]), occAlpha > 0 && occAlpha <= 1,
                  let logical = row["logicalCanvasUnits"] as? [String: Any],
                  let lw = intValue(logical["width"]), lw >= 64,
                  let lh = intValue(logical["height"]), lh >= 64,
                  let dims = row["deliveryDimensions"] as? [String: Any],
                  let dw = intValue(dims["width"]), dw >= 64,
                  let dh = intValue(dims["height"]), dh >= 64,
                  let anchor = row["footprintCenterAnchorNormalized"] as? [String: Any],
                  let ax = doubleValue(anchor["x"]), ax >= 0 && ax <= 1,
                  let ay = doubleValue(anchor["y"]), ay >= 0 && ay <= 1
            else {
                throw ArenaPresentationError.invalidJSON
            }
            solids.append(
                ArenaPresentation.SolidRegistration(
                    solidId: solidId,
                    assetId: assetId,
                    styleFamily: style,
                    wallHeightUnits: wallHeight,
                    fillsProjectedFootprintDiamond: fillsDiamond,
                    occludesActorsBehind: occludes,
                    occlusionAlpha: occAlpha,
                    logicalCanvasUnits: AssetDimensions(width: lw, height: lh),
                    deliveryDimensions: AssetDimensions(width: dw, height: dh),
                    footprintCenterAnchorNormalized: ArenaPresentation.NormalizedAnchor(x: ax, y: ay)
                )
            )
        }
        return ArenaPresentation(
            schemaVersion: "arena-presentation-001",
            arenaVersion: arenaVersion,
            groundRotationDegrees: rot,
            groundYScale: yScale,
            exteriorSkirt: ArenaPresentation.ExteriorSkirt(
                marginUnits: margin,
                assetId: skirtAsset,
                boundaryCurbWidthUnits: curbWidth
            ),
            solids: solids,
            omittedDecorationIds: Set(omitted)
        )
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        return nil
    }
}
