import SpriteKit
import SurveillanceCore

/// Draws the authoritative world projection into a SpriteKit layer tree.
///
/// Nodes are keyed and reused across frames. The previous implementation called
/// `removeAllChildren()` every tick, which reallocated the whole scene graph 60
/// times a second and made the transient-node budget in `plan.md` unmeasurable.
///
/// Nothing here reads back from nodes: geometry always flows one way, from
/// `PresentationSnapshot` to the renderer.
@MainActor
final class WorldRenderer {
    /// visual-language-001 sprite boxes.
    static func spriteBox(for role: String) -> CGSize {
        switch role {
        case "improperSearchDaemon": CGSize(width: 80, height: 80)
        case "algorithmicModerate": CGSize(width: 96, height: 96)
        default: CGSize(width: 64, height: 64)
        }
    }

    /// Draw order. Later layers sit on top.
    ///
    /// Not private, because the order is a safety contract rather than a style
    /// choice: `civic-seam-visual-direction.md` §7 forbids fog concealing
    /// collision, lethal telegraphs or Camera boundaries, and the only thing
    /// enforcing that is where the fog layers sit in this list. `AppTests`
    /// asserts it, so a reordering cannot quietly put haze over a telegraph.
    enum Layer: Int, CaseIterable {
        /// Beneath everything. The street plane was a bare background colour.
        case ground
        /// Non-collidable dressing, above the ground and below the solids.
        case decorations
        /// Ground haze. Above the street and its dressing, below anything a
        /// player stands on or collides with — `civic-seam-visual-direction.md`
        /// §7, "reveals beams and tires/feet".
        case fogLow
        case solids
        /// Camera poles. Below the fields and the heads, because the housing is
        /// the structure the head is mounted on.
        case cameraHousings
        /// Upper haze. Softens architecture, and stops there: every layer below
        /// this line is scenery, every layer above it carries information a
        /// player needs. §7 forbids fog concealing collision, lethal telegraphs
        /// or Camera boundaries, and this ordering is what enforces it.
        case fogHigh
        case extraction
        case cameraFields
        case telegraphs
        case mines
        case spawnSockets
        /// D-094 ground shadows, under every actor and over every surface.
        case actorShadows
        case actors
        case projectiles
        case markers
    }

    let root = SKNode()
    /// True when `root` sits inside `GameScene`'s `+45°` / `0.5` Y-scale 2.5D
    /// ground container. Upright nodes apply the algebraic inverse `R(-π/4)·S(1,2)`
    /// permanently in place with zero per-frame reparenting.
    var is25DProjected = false
    private let arenaPresentation = try? ArenaPresentation.bundled()
    private let visualLanguage = try? VisualLanguage.bundled()
    private var buildingSprites: [String: (sprite: SKSpriteNode, box: AABB, heightUnits: Int)] = [:]
#if DEBUG || SS_RENDERER_TEST_SUPPORT
    private var reviewArt: BenchmarkReviewArt?
    private var benchmarkCompleteCamera = false
    // BP-007/008 candidate registration is installed before contrast resources.
    var benchmarkPlayerRegistration: (size: CGSize, anchor: CGPoint)?
    // Isolated BP-008 comparison; retain production shadow placement by default.
    var benchmarkPlayerShadowAtGroundRoot = false
    struct BenchmarkPlayerSettleSequence {
        let direction: String
        let frames: [SKTexture]
        let timing: ClipTiming
    }
    var benchmarkPlayerSettleSequences: [ObjectIdentifier: BenchmarkPlayerSettleSequence] = [:]
    var benchmarkPlayerPresentationTime: TimeInterval?
    private var benchmarkPlayerSettle: (sequence: BenchmarkPlayerSettleSequence, startTick: UInt64,
        startTime: TimeInterval?, lastTime: TimeInterval?)?
    var benchmarkPlayerSettleFrame: Int?

    private func applyBenchmarkPlayerSettle(_ snap: PresentationSnapshot, reducedMotion: Bool,
        drawn: Bool, previousClip: String?, previousTexture: SKTexture?) {
        guard let sprite = nodes[.actors]?["sprite-player"] as? SKSpriteNode else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil; return
        }
        let wasSettling = benchmarkPlayerSettle != nil
        guard drawn, snap.playerClipId == "player_idle", snap.playerReactionClipId == nil,
              !reducedMotion, reviewArt?.playerPresentation != .staticComposition else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil
            // The idle token may be unchanged when Reduced Motion is enabled.
            // Restore its backed pose rather than leaving a partial settle behind.
            if wasSettling, reviewArt?.playerPresentation != .staticComposition,
               activeClips["player"] == "player_idle|\(snap.playerDirection)" {
                sprite.removeAllActions()
                sprite.texture = sprites.firstTexture(clipId: "player_idle", direction: snap.playerDirection)
            }
            return
        }
        if previousClip == "player_move|\(snap.playerDirection)", let previousTexture,
           let sequence = benchmarkPlayerSettleSequences[ObjectIdentifier(previousTexture)],
           sequence.direction == snap.playerDirection, sequence.frames.count > 1,
           sequence.timing.frameUnits.count == sequence.frames.count,
           sequence.frames.first === previousTexture {
            benchmarkPlayerSettle = (sequence, snap.tick,
                benchmarkPlayerPresentationTime, benchmarkPlayerPresentationTime)
        }
        guard let settle = benchmarkPlayerSettle else { benchmarkPlayerSettleFrame = nil; return }
        let clockValid: Bool
        if let start = settle.startTime, let now = benchmarkPlayerPresentationTime {
            clockValid = start.isFinite && now.isFinite && now >= (settle.lastTime ?? start)
        } else {
            clockValid = settle.startTime == nil && benchmarkPlayerPresentationTime == nil
        }
        guard snap.tick >= settle.startTick, settle.sequence.direction == snap.playerDirection, clockValid else {
            benchmarkPlayerSettle = nil; benchmarkPlayerSettleFrame = nil
            // A rewound snapshot can retain the idle token. Drop the stale pose too.
            sprite.removeAllActions()
            sprite.texture = sprites.firstTexture(clipId: "player_idle", direction: snap.playerDirection)
            return
        }
        let frame: Int
        if let start = settle.startTime, let now = benchmarkPlayerPresentationTime {
            let elapsedUnits = (now - start) * Double(settle.sequence.timing.unitsPerSecond)
            var boundary = 0.0
            var selected = 0
            for index in 1..<settle.sequence.frames.count {
                boundary += Double(settle.sequence.timing.frameUnits[index - 1])
                if elapsedUnits >= boundary { selected = index } else { break }
            }
            frame = selected
            benchmarkPlayerSettle?.lastTime = now
        } else {
            frame = settle.sequence.timing.frameIndex(atTickOffset: snap.tick - settle.startTick)
        }
        sprite.removeAllActions()
        sprite.texture = settle.sequence.frames[frame]
        benchmarkPlayerSettleFrame = frame
        if frame == settle.sequence.frames.count - 1 { benchmarkPlayerSettle = nil }
    }

    var benchmarkOutlineMetrics: OutlineTextures.Metrics { outlines.metrics }
    var benchmarkOutlineBytes: Int { outlines.retainedMaskBytes }
    func resetBenchmarkOutlineMetrics() { outlines.resetMetrics() }
    func prepareBenchmarkPlayerOutline(texture: SKTexture, image: CGImage, size: CGSize) -> SKTexture? {
        outlines.outline(for: texture, faction: .player, logicalSize: size, sourceImage: image)?.texture
    }
    enum BenchmarkFieldContrast: String, CaseIterable {
        case control, dark, paired
    }
    var benchmarkFieldContrast: BenchmarkFieldContrast = .control

    private func applyBenchmarkFieldContrast(_ shape: SKShapeNode) {
        let childName = "benchmark-field-inner"
        guard benchmarkFieldContrast != .control else {
            shape.strokeColor = .clear
            shape.childNode(withName: childName)?.removeFromParent()
            return
        }
        // Authored comparison widths in logical world units, not field expansion.
        shape.strokeColor = SKColor(white: 0.08, alpha: 1)
        shape.lineWidth = benchmarkFieldContrast == .paired ? 3 : 1.5
        guard benchmarkFieldContrast == .paired else {
            shape.childNode(withName: childName)?.removeFromParent()
            return
        }
        let inner: SKShapeNode
        if let existing = shape.childNode(withName: childName) as? SKShapeNode { inner = existing }
        else {
            inner = SKShapeNode(); inner.name = childName
            inner.fillColor = .clear; inner.strokeColor = SKColor(white: 0.95, alpha: 1)
            inner.lineWidth = 1; inner.zPosition = 0.1
            shape.addChild(inner)
        }
        inner.path = shape.path
    }

    struct PlayerPlaybackObservation {
        let deliveredPath: String?
        let clipToken: String?
        let position: CGPoint
        let size: CGSize
        let anchor: CGPoint
    }

    /// Call after SpriteKit evaluates actions. Nil paths explicitly identify
    /// textures outside the admitted library, including static review art.
    func observePlayerPlayback() -> PlayerPlaybackObservation? {
        guard let sprite = root.childNode(withName: "//sprite-player") as? SKSpriteNode,
              let texture = sprite.texture else { return nil }
        return PlayerPlaybackObservation(deliveredPath: sprites.deliveredPath(for: texture),
            clipToken: activeClips["player"], position: sprite.position,
            size: sprite.size, anchor: sprite.anchorPoint)
    }

    /// Shares the shipping integrity/action policy, unlike the static art fixture.
    @discardableResult
    func installBenchmarkCameraFrames(_ frames: [String: [SKTexture]]) -> Bool {
        guard sprites.installBenchmarkCameraFrames(frames) else { return false }
        reset()
        benchmarkCompleteCamera = true
        return true
    }

    func installBenchmarkArt(_ art: BenchmarkReviewArt) {
        reset()
        reviewArt = art
    }
#endif

    /// Admitted clip frames. Empty until assets are admitted, in which case
    /// every actor keeps its authored blockout.
    private let sprites: SpriteLibrary
    private let environment = EnvironmentTextures()
    /// The arena does not move, so the ground is tiled once.
    private var groundBuilt = false
    private var decorationsBuilt = false
    var fogBuilt = false
    /// Clip currently playing per actor key, so an animation is not restarted
    /// on every frame.
    private var activeClips: [String: String] = [:]
    private var cameraPaths: [String: (CameraFieldGeometry.Key, CGPath)] = [:]
    private var patrolConePaths: [EntityID: (outline: [VecI], fill: CGPath, dashed: CGPath)] = [:]
    private struct TelegraphPathKey: Equatable {
        var kind: TelegraphKind
        var rangeUnits: Int
        var headingMilli: Int
        var halfAngleMilli: Int
        var widthUnits: Int
    }
    private var telegraphPaths: [String: (TelegraphPathKey, CGPath)] = [:]
    private var layers: [Layer: SKNode] = [:]
    /// Live nodes by layer and stable key, so a key that disappears from the
    /// snapshot has its node removed rather than left on screen.
    private var nodes: [Layer: [String: SKNode]] = [:]
    private var seen: [Layer: Set<String>] = [:]
    /// Static solids are rebuilt only when the live solid set actually changes
    /// (a gate opening or closing), not every tick.
    private var solidSignature: Int?
    /// D-094 fog thinning, advanced by the snapshot's tick.
    private(set) var fogThinning = FogThinning()
    /// D-099 daily fog density (`run-shell.md` § 10.3): 0.8, 1.0, or 1.2.
    var fogDensity: CGFloat = 1
    /// D-094 outline textures, generated once per source frame.
    private let outlines = OutlineTextures()
    /// D-094 soft ground shadow, generated once and shared by every actor.
    private lazy var shadowTexture = Self.makeShadowTexture()

    init(sprites: SpriteLibrary? = nil) {
        self.sprites = sprites ?? SpriteLibrary()
        for layer in Layer.allCases {
            let node = SKNode()
            node.zPosition = CGFloat(layer.rawValue)
            root.addChild(node)
            layers[layer] = node
            nodes[layer] = [:]
        }
    }

    func reset() {
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        benchmarkPlayerSettle = nil
        benchmarkPlayerSettleFrame = nil
#endif
        for layer in Layer.allCases {
            layers[layer]?.removeAllChildren()
            nodes[layer] = [:]
        }
        solidSignature = nil
        buildingSprites = [:]
        fogThinning.reset()
        activeClips = [:]
        cameraPaths = [:]
        patrolConePaths = [:]
        telegraphPaths = [:]
        decorationsBuilt = false
        fogBuilt = false
        // reset() empties every layer, ground included, so the build flag has to
        // clear with it — otherwise a restarted run keeps a blank plane forever.
        groundBuilt = false
    }

    /// Backed frames over the whole clip contract, for evidence reporting.
    var spriteCoverage: (backed: Int, total: Int) { sprites.coverage }
    var environmentCoverage: (backed: Int, total: Int) { environment.coverage }

    /// Plays `clipId` on a sprite node, or returns false when the clip has no
    /// admitted art and the caller must fall back to the blockout.
    private func playClip(
        _ clipId: String,
        direction: String?,
        key: String,
        at position: CGPoint,
        boxWidth: CGFloat,
        boxHeight: CGFloat,
        layer: Layer,
        occurrence: ClipOccurrence? = nil,
        tick: UInt64 = 0,
        reducedMotion: Bool = false
    ) -> Bool {
        let selectedDirection = occurrence?.direction ?? direction
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if key == "player", let art = reviewArt, art.playerPresentation == .staticComposition {
            let sprite = node(layer, "sprite-\(key)") { SKSpriteNode() } as! SKSpriteNode
            sprite.texture = art.player
            sprite.size = CGSize(width: 64, height: 64)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.125)
            sprite.position = position
            sprite.removeAllActions()
            return true
        }
#endif
        guard sprites.isBacked(clipId: clipId, direction: selectedDirection) else { return false }
        let node = node(layer, "sprite-\(key)") { () -> SKSpriteNode in
            SKSpriteNode()
        }
        guard let sprite = node as? SKSpriteNode else { return false }
        sprite.zRotation = is25DProjected ? -WorldProjection.groundRotationRadians : 0
        sprite.size = CGSize(width: boxWidth, height: is25DProjected ? boxHeight * 2 : boxHeight)
        sprite.anchorPoint = sprites.anchorPoint(
            clipId: clipId,
            boxHeight: boxHeight,
            boxWidth: boxWidth
        )
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if key == "player", let registration = benchmarkPlayerRegistration {
            sprite.yScale = 1
            sprite.size = registration.size
            sprite.anchorPoint = registration.anchor
        }
#endif
        sprite.position = position
        if is25DProjected, layer == .actors {
            sprite.zPosition = WorldProjection.depthOffset(worldX: position.x, worldY: position.y)
        }

        let token = "\(clipId)|\(selectedDirection ?? "-")"
        if let occurrence {
            activeClips[key] = token + "|event|\(occurrence.startTick)"
            sprite.removeAllActions()
            sprite.texture = sprites.texture(clipId: clipId, direction: selectedDirection,
                elapsedTicks: occurrence.elapsedTicks(at: tick), reducedMotion: reducedMotion)
            return true
        }
        if activeClips[key] != token {
            activeClips[key] = token
            sprite.removeAllActions()
            sprite.texture = sprites.firstTexture(clipId: clipId, direction: selectedDirection)
            if let animation = sprites.animation(clipId: clipId, direction: selectedDirection) {
                sprite.run(animation)
            } else if let texture = sprites.firstTexture(clipId: clipId, direction: selectedDirection) {
                sprite.texture = texture
            }
        }
        return true
    }

    // MARK: - Node reuse

    /// Returns the node for `key`, creating it with `make` on first use.
    private func node(_ layer: Layer, _ key: String, make: () -> SKNode) -> SKNode {
        seen[layer, default: []].insert(key)
        if let existing = nodes[layer]?[key] { return existing }
        let created = make()
        if created.name == nil { created.name = key }
        nodes[layer]?[key] = created
        layers[layer]?.addChild(created)
        return created
    }

    private func beginLayer(_ layer: Layer) {
        seen[layer, default: []].removeAll(keepingCapacity: true)
    }

    /// Removes nodes whose key was not emitted this frame.
    private func endLayer(_ layer: Layer) {
        let live = seen[layer] ?? []
        guard var existing = nodes[layer] else { return }
        for (key, node) in existing where !live.contains(key) {
            node.removeFromParent()
            existing.removeValue(forKey: key)
            if layer == .actors, key.hasPrefix("sprite-") {
                activeClips.removeValue(forKey: String(key.dropFirst(7)))
            }
        }
        nodes[layer] = existing
    }

    // MARK: - Frame

    /// `run-shell.md` § 10.2: the ghost as drawn. Position in arena units;
    /// `fade` is 1 while it runs and falls to 0 after its terminal tick.
    struct Ghost: Equatable {
        var position: CGPoint
        var fade: CGFloat
    }

    /// Ghost opacity at full strength: translucent enough that it never reads
    /// as a second Player.
    static let ghostAlpha: CGFloat = 0.35

    /// How far above an enemy's centre its `?` marker (and the `!` pop that
    /// replaces it) sits: clear of the body, whatever the sprite box.
    nonisolated static func unawareMarkerLift(radius: Int) -> CGFloat {
        CGFloat(radius + 10)
    }

    private var ghost: Ghost?

    func render(_ snap: PresentationSnapshot, reducedMotion: Bool = false, ghost: Ghost? = nil) {
        self.ghost = ghost
        renderGround(snap)
        renderDecorations(snap)
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        let suppressFog = reviewArt != nil
#else
        let suppressFog = false
#endif
        if !suppressFog { renderFog(snap, reducedMotion: reducedMotion) }
        renderSolids(snap)
        updateBuildingOcclusion(snap)
        renderExtraction(snap)
        renderCameras(snap, reducedMotion: reducedMotion)
        renderTelegraphs(snap)
        renderMines(snap)
        renderSpawnSockets(snap)
        renderActors(snap, reducedMotion: reducedMotion)
        renderProjectiles(snap)
        renderMarkers(snap)
    }

    /// Tiles the street plane, once.
    ///
    /// The arena does not move, so this builds on the first frame with art and
    /// is never rebuilt. `visual-assets-001` §3a: unbacked leaves the authored
    /// fill, so a level with no ground art looks exactly as it did before.
    ///
    /// Surface is chosen per zone — `civic-seam-001` §3 gives each zone an
    /// identity, and paving is the cheapest way to make that identity legible.
    private func renderGround(_ snap: PresentationSnapshot) {
        guard environment.hasGround, !groundBuilt else { return }
        guard let layer = layers[.ground] else { return }

        let tile = CGFloat(Self.groundTileUnits)
        let bounds = snap.arenaBounds
        let minX = CGFloat(bounds.center.x - bounds.halfSize.x)
        let minY = CGFloat(bounds.center.y - bounds.halfSize.y)
        let width = CGFloat(bounds.halfSize.x * 2)
        let height = CGFloat(bounds.halfSize.y * 2)

#if DEBUG || SS_RENDERER_TEST_SUPPORT
        let hasReviewArt = reviewArt != nil
        let reviewPaving = reviewArt?.paving
#else
        let hasReviewArt = false
        let reviewPaving: SKTexture? = nil
#endif
        // `arena-presentation-001` exterior street skirt: extend continuous weathered
        // street paving 512 world units outside the playable block when 2.5D projected
        // so full-bleed corners never expose raw background void.
        if is25DProjected, !hasReviewArt {
            let skirtMargin = CGFloat(arenaPresentation?.exteriorSkirt.marginUnits ?? 512)
            let skirtAsset = arenaPresentation?.exteriorSkirt.assetId ?? "env_ground_exterior_skirt"
            let skirtTexture = environment.texture(assetId: skirtAsset)
                ?? environment.texture(assetId: "env_ground_asphalt")
            if let skirtTexture {
                var sy = minY - skirtMargin
                while sy < minY + height + skirtMargin {
                    var sx = minX - skirtMargin
                    while sx < minX + width + skirtMargin {
                        let insideArena = sx >= minX && sx < minX + width && sy >= minY && sy < minY + height
                        if !insideArena {
                            let sprite = SKSpriteNode(texture: skirtTexture, size: CGSize(width: tile, height: tile))
                            sprite.name = "exterior-skirt-tile"
                            sprite.position = CGPoint(x: sx + tile / 2, y: sy + tile / 2)
                            sprite.colorBlendFactor = 0.22
                            sprite.color = SKColor(white: 0.18, alpha: 1)
                            sprite.zPosition = -0.2
                            layer.addChild(sprite)
                        }
                        sx += tile
                    }
                    sy += tile
                }
                let perimeterCurb = SKShapeNode(rect: CGRect(x: minX, y: minY, width: width, height: height))
                perimeterCurb.name = "arena-perimeter-curb"
                perimeterCurb.fillColor = .clear
                perimeterCurb.strokeColor = Palette.kerb
                perimeterCurb.lineWidth = 4
                perimeterCurb.zPosition = 0.15
                layer.addChild(perimeterCurb)
            }
        }

        var y = minY
        while y < minY + height {
            var x = minX
            while x < minX + width {
                let centre = CGPoint(x: x + tile / 2, y: y + tile / 2)
                let assetId = groundAssetId(at: centre, zones: snap.zones)
                if let texture = reviewPaving ?? environment.texture(assetId: assetId) {
                    let node = SKSpriteNode(texture: texture, size: CGSize(width: tile, height: tile))
                    node.position = centre
                    // civic-seam-001 §5b: identical tiles read as an identical
                    // lattice. A small deterministic brightness offset breaks
                    // that without shifting a pixel, so a continuous feature
                    // stays continuous. Derived from position, never from an RNG
                    // stream, so it cannot reach the digest.
                    node.colorBlendFactor = Self.groundVariationStrength
                    node.color = Self.groundVariation(atCellX: Int(x), cellY: Int(y))
                    layer.addChild(node)

                    // Real paving changes at a kerb, so the zone boundary reads
                    // as a civic detail rather than as an artifact of
                    // rectangular zones.
                    if !hasReviewArt {
                        addSurfaceTransition(
                            around: centre, assetId: assetId, tile: tile, snap: snap, layer: layer
                        )
                    }
                }
                x += tile
            }
            y += tile
        }
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if let reviewArt {
            for (index, patch) in reviewArt.groundPatches.enumerated() where patch.tileUnits > 0 {
                let bounds = patch.bounds
                var y = bounds.minY
                while y < bounds.maxY {
                    var x = bounds.minX
                    while x < bounds.maxX {
                        let width = min(patch.tileUnits, bounds.maxX - x)
                        let height = min(patch.tileUnits, bounds.maxY - y)
                        let region = CGRect(x: 0, y: 0, width: width / patch.tileUnits, height: height / patch.tileUnits)
                        let texture = SKTexture(rect: region, in: patch.texture)
                        texture.filteringMode = patch.texture.filteringMode
                        let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: height))
                        node.name = "benchmark-ground-patch-\(index)"
                        node.position = CGPoint(x: x + width / 2, y: y + height / 2)
                        node.zPosition = 0.1
                        layer.addChild(node)
                        x += patch.tileUnits
                    }
                    y += patch.tileUnits
                }
            }
            for (index, line) in reviewArt.groundLines.enumerated() {
                let path = CGMutablePath(); path.move(to: line.start); path.addLine(to: line.end)
                let node = SKShapeNode(path: path)
                node.name = "benchmark-ground-line-\(index)"
                node.strokeColor = line.color; node.lineWidth = line.width
                node.zPosition = 0.2
                layer.addChild(node)
            }
        }
#endif
        groundBuilt = true
    }

    /// Ground surface for a point, by the zone containing it.
    ///
    /// Falls back to the first declared tile outside every zone, so the plane is
    /// continuous rather than holed where zones do not tile the whole arena.
    private func groundAssetId(at point: CGPoint, zones: [PresentationSnapshot.ZoneRect]) -> String {
        let ids = environment.groundIds
        guard !ids.isEmpty else { return "" }
        let containing = zones.first { zone in
            let box = zone.box
            return abs(point.x - CGFloat(box.center.x)) <= CGFloat(box.halfSize.x)
                && abs(point.y - CGFloat(box.center.y)) <= CGFloat(box.halfSize.y)
        }
        guard let zone = containing, let surface = Self.zoneSurface[zone.id] else { return ids[0] }
        return ids.first { $0 == surface } ?? ids[0]
    }

    /// `civic-seam-001` §3, zone identity to paving.
    private static let zoneSurface: [String: String] = [
        "Z-01": "env_ground_sidewalk",   // Residential Wedge
        "Z-02": "env_ground_railbed",    // Transit Cut
        "Z-03": "env_ground_plaza",      // Civic Plaza
        "Z-04": "env_ground_service",    // Service Seam
        "Z-05": "env_ground_asphalt",    // Grid Junction
        "Z-06": "env_ground_plaza",      // Authority Court
        "Z-07": "env_ground_steps"       // Phoenix Steps
    ]

    /// Where two ground surfaces meet.
    ///
    /// Zones are axis-aligned rectangles, so a surface change lands on a single
    /// column and reads as a cut through the level rather than as a street —
    /// worst where Z-01 sidewalk meets Z-02 railbed, which are far apart in
    /// value. Three things fix that without touching the arena contract:
    ///
    /// 1. each surface bleeds a short way into the other, so paving changes
    ///    over several units instead of on one pixel column;
    /// 2. the kerb is a light stone band, not the near-black line it was;
    /// 3. a shadow under it gives the kerb height, so the boundary reads as a
    ///    step rather than as paint.
    private func addSurfaceTransition(
        around centre: CGPoint,
        assetId: String,
        tile: CGFloat,
        snap: PresentationSnapshot,
        layer: SKNode
    ) {
        // Only the south and west edges, so a shared boundary is drawn once
        // rather than twice by both neighbours.
        let neighbours: [(dx: CGFloat, dy: CGFloat, horizontal: Bool)] = [
            (0, -tile, true), (-tile, 0, false)
        ]
        for neighbour in neighbours {
            let point = CGPoint(x: centre.x + neighbour.dx, y: centre.y + neighbour.dy)
            let other = groundAssetId(at: point, zones: snap.zones)
            guard other != assetId else { continue }
            let edge = CGPoint(
                x: centre.x + neighbour.dx / 2,
                y: centre.y + neighbour.dy / 2
            )

            // The lip, both ways: the neighbour encroaches on us and we
            // encroach on it, so neither side looks like it is winning.
            //
            // Stepped rather than a true gradient — at play scale three bands
            // of the other paving read as one worn transition, and it costs
            // three sprites instead of a shader. Both neighbours were drawn
            // before this tile (the loop ascends), so drawing into them now
            // lands on top rather than under.
            addLip(texture: environment.texture(assetId: other),
                   from: edge, into: 1, neighbour: neighbour, tile: tile, layer: layer)
            addLip(texture: environment.texture(assetId: assetId),
                   from: edge, into: -1, neighbour: neighbour, tile: tile, layer: layer)

            let kerb = SKShapeNode(
                rectOf: neighbour.horizontal
                    ? CGSize(width: tile, height: Self.kerbThickness)
                    : CGSize(width: Self.kerbThickness, height: tile)
            )
            kerb.position = edge
            kerb.fillColor = Palette.kerb
            kerb.strokeColor = .clear
            layer.addChild(kerb)

            // The shadow falls away from this tile, on the neighbour's side.
            let drop = (Self.kerbThickness + Self.kerbShadowThickness) / 2
            let shadow = SKShapeNode(
                rectOf: neighbour.horizontal
                    ? CGSize(width: tile, height: Self.kerbShadowThickness)
                    : CGSize(width: Self.kerbShadowThickness, height: tile)
            )
            shadow.position = neighbour.horizontal
                ? CGPoint(x: edge.x, y: edge.y - drop)
                : CGPoint(x: edge.x - drop, y: edge.y)
            shadow.fillColor = Palette.kerbShadow
            shadow.strokeColor = .clear
            layer.addChild(shadow)
        }
    }

    /// One side of a surface transition. `direction` is +1 to bleed into this
    /// tile, -1 to bleed into the neighbour.
    private func addLip(
        texture: SKTexture?,
        from edge: CGPoint,
        into direction: CGFloat,
        neighbour: (dx: CGFloat, dy: CGFloat, horizontal: Bool),
        tile: CGFloat,
        layer: SKNode
    ) {
        guard let texture else { return }
        let strip = Self.edgeStrip(of: texture, horizontal: neighbour.horizontal)
        for (step, alpha) in Self.lipAlphas.enumerated() {
            let offset = direction * Self.lipStep * (CGFloat(step) + 0.5)
            let band = SKSpriteNode(
                texture: strip,
                size: neighbour.horizontal
                    ? CGSize(width: tile, height: Self.lipStep)
                    : CGSize(width: Self.lipStep, height: tile)
            )
            band.alpha = alpha
            band.position = neighbour.horizontal
                ? CGPoint(x: edge.x, y: edge.y + offset)
                : CGPoint(x: edge.x + offset, y: edge.y)
            layer.addChild(band)
        }
    }

    /// The strip of a tile along the shared edge, so the character of the
    /// paving carries across rather than a stretched average of the whole tile.
    private static func edgeStrip(of texture: SKTexture, horizontal: Bool) -> SKTexture {
        let fraction: CGFloat = 0.25
        let rect = horizontal
            ? CGRect(x: 0, y: 1 - fraction, width: 1, height: fraction)
            : CGRect(x: 1 - fraction, y: 0, width: fraction, height: 1)
        return SKTexture(rect: rect, in: texture)
    }

    /// Deterministic per-cell tint. Position in, colour out; no state.
    private static func groundVariation(atCellX x: Int, cellY y: Int) -> SKColor {
        var hash = UInt64(bitPattern: Int64(x &* 73_856_093 ^ y &* 19_349_663))
        hash ^= hash >> 33
        hash = hash &* 0xff51_afd7_ed55_8ccd
        hash ^= hash >> 33
        // A narrow band around neutral: enough to break the lattice, not enough
        // to read as patchwork.
        let step = CGFloat(hash % 5) / 4
        let level = 0.42 + step * 0.16
        return SKColor(white: level, alpha: 1)
    }

    private static let groundVariationStrength: CGFloat = 0.10
    private static let kerbThickness: CGFloat = 3
    private static let kerbShadowThickness: CGFloat = 2
    /// Depth of one lip band. Three of them grade the change over 15 units.
    private static let lipStep: CGFloat = 5
    private static let lipAlphas: [CGFloat] = [0.55, 0.32, 0.14]

    /// One ground tile spans 2 x 2 authoring cells.
    private static let groundTileUnits = 128

    /// Authored dressing, built once alongside the ground.
    ///
    /// `civic-seam-001` §5a: presentation only, non-collidable, and never
    /// overlapping a solid — the arena contract guarantees the last part, so
    /// this only has to draw what it is told.
    private func renderDecorations(_ snap: PresentationSnapshot) {
        guard !decorationsBuilt, let layer = layers[.decorations] else { return }
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if let reviewArt {
            for (index, prop) in reviewArt.props.enumerated() {
                let sprite = SKSpriteNode(texture: prop.texture, size: prop.size)
                sprite.name = "benchmark-prop-\(index)"
                sprite.anchorPoint = prop.anchor
                sprite.position = prop.position
                layer.addChild(sprite)
            }
            decorationsBuilt = true
            return
        }
#endif
        let omitted = arenaPresentation?.omittedDecorationIds ?? []
        var drew = false
        for (index, decoration) in snap.decorations.enumerated() {
            if omitted.contains(decoration.id) { continue }
            guard let texture = environment.texture(assetId: decoration.assetId) else { continue }
            let scale = CGFloat(decoration.scale) / 1000
            let plane = EnvironmentTextures.projectionPlane(for: decoration.assetId)
            let logical = environment.logicalSize(assetId: decoration.assetId, fallback: texture.size())
            let baseW = logical.width * scale
            let baseH = logical.height * scale
            let node = SKSpriteNode(
                texture: texture,
                size: CGSize(
                    width: baseW,
                    height: (is25DProjected && plane == .upright) ? baseH * 2 : baseH
                )
            )
            node.name = "environment-\(plane)-\(index)-\(decoration.assetId)"
            node.position = CGPoint(x: decoration.center.x, y: decoration.center.y)
            if is25DProjected && plane == .upright {
                node.anchorPoint = CGPoint(x: 0.5, y: 0.125)
                node.zRotation = -WorldProjection.groundRotationRadians
                node.zPosition = CGFloat(Layer.actors.rawValue - Layer.decorations.rawValue)
                    + WorldProjection.depthOffset(worldX: CGFloat(decoration.center.x), worldY: CGFloat(decoration.center.y))
            } else if decoration.rotation != 0 {
                node.zRotation = CGFloat(decoration.rotation) / 1000 * .pi / 180
            }
            layer.addChild(node)
            drew = true
        }
        // Only latch once something was actually drawn, so a run that starts
        // before textures resolve is not left permanently undressed.
        if drew || snap.decorations.isEmpty { decorationsBuilt = true }
    }

    private func renderSolids(_ snap: PresentationSnapshot) {
        // Cheap change detector: solids are authored, so position and count
        // fully identify the live set.
        var signature = Hasher()
        signature.combine(snap.solids.count)
        for solid in snap.solids {
            signature.combine(solid.center.x)
            signature.combine(solid.center.y)
            signature.combine(solid.halfSize.x)
            signature.combine(solid.halfSize.y)
        }
        let value = signature.finalize()
        guard value != solidSignature else { return }
        solidSignature = value

        let layer = layers[.solids]
        layer?.removeAllChildren()
        nodes[.solids] = [:]
        buildingSprites = [:]
        for (index, solid) in snap.solids.enumerated() {
            let id = snap.solidIds.indices.contains(index) ? snap.solidIds[index] : nil

            // A Camera mount collides but is never drawn here. The housing and
            // the head already stand at that position, so the blockout is not a
            // fallback for missing art — it is a black rectangle on top of art
            // that exists. Skipping it cannot leave an invisible collider:
            // renderCameras always draws something, clip or circle.
            if let id, id.hasPrefix(SelectedCamera.mountSolidPrefix) { continue }

            // D-094: a closed gate is a security barrier, never a blockout.
            if let id, snap.gateIds.contains(id) {
                if let layer {
                    layer.addChild(
                        gateBarrier(
                            id: id,
                            box: solid,
                            viewer: VecI(x: snap.player.x, y: snap.player.y)
                        )
                    )
                }
                continue
            }

#if DEBUG || SS_RENDERER_TEST_SUPPORT
            if let reviewArt, id == reviewArt.buildingID {
                let placement = reviewArt.building
                let sprite = SKSpriteNode(texture: placement.texture, size: placement.size)
                sprite.name = "benchmark-building"
                sprite.anchorPoint = placement.anchor
                sprite.position = placement.position
                layer?.addChild(sprite)
                continue
            }
#endif
            let size = CGSize(
                width: CGFloat(solid.halfSize.x * 2),
                height: CGFloat(solid.halfSize.y * 2)
            )
            let position = CGPoint(x: solid.center.x, y: solid.center.y)

            // visual-assets-001 §3a and §6: optional art sits on a readable
            // solid foundation. Canvas dimensions alone do not prove that a
            // texture's transparent margins represent a visible obstacle.
            // Transparent padding in delivered art is not walkable space.
            // A visible foundation expresses the entire authoritative footprint.
            let foundation = SKShapeNode(rectOf: size)
            foundation.name = "solid-footprint-\(id ?? String(index))"
            foundation.position = position
            foundation.fillColor = Palette.solidFill
            foundation.strokeColor = Palette.solidStroke
            foundation.lineWidth = 2
            foundation.zPosition = -0.1
            layer?.addChild(foundation)
            if let id, let texture = environment.solidTexture(solidId: id) {
                let reg = arenaPresentation?.solidsById[id]
                let matches25DCatalog = reg.map {
                    Int(texture.size().width.rounded()) == $0.deliveryDimensions.width
                        && Int(texture.size().height.rounded()) == $0.deliveryDimensions.height
                } ?? false
                let node: SKSpriteNode
                if is25DProjected, let reg, matches25DCatalog {
                    let logicalW = CGFloat(reg.logicalCanvasUnits.width)
                    let logicalH = CGFloat(reg.logicalCanvasUnits.height)
                    node = SKSpriteNode(texture: texture, size: CGSize(width: logicalW, height: logicalH * 2))
                    // `footprintCenterAnchorNormalized` in `arena-presentation-001` is measured from
                    // the bottom-left corner (0 = bottom, 1 = top), matching SpriteKit `anchorPoint`.
                    node.anchorPoint = CGPoint(
                        x: CGFloat(reg.footprintCenterAnchorNormalized.x),
                        y: CGFloat(reg.footprintCenterAnchorNormalized.y)
                    )
                    node.zRotation = -WorldProjection.groundRotationRadians
                    node.zPosition = CGFloat(Layer.actors.rawValue - Layer.solids.rawValue)
                        + WorldProjection.depthOffset(worldX: position.x, worldY: position.y)
                    if reg.occludesActorsBehind {
                        buildingSprites[id] = (node, solid, reg.wallHeightUnits)
                    }
                } else {
                    node = SKSpriteNode(texture: texture, size: size)
                    if is25DProjected, let reg, reg.occludesActorsBehind {
                        buildingSprites[id] = (node, solid, reg.wallHeightUnits)
                    }
                }
                node.name = "environment-upright-\(EnvironmentLibrary.solidAssetId(forSolidId: id))"
                node.position = position
                layer?.addChild(node)
            }
        }
    }

    /// BP-009: fade occluding 2.5D building facades to `0.35` alpha when the
    /// Player or a living enemy stands behind the southern/eastern wall while
    /// keeping the ground-contact `solid-footprint` plinth at `1.0` alpha.
    private func updateBuildingOcclusion(_ snap: PresentationSnapshot) {
        guard is25DProjected, !buildingSprites.isEmpty else { return }
        let fadeAlpha = CGFloat(visualLanguage?.readability?.buildingOcclusionAlpha ?? 0.35)
        for (_, entry) in buildingSprites {
            let box = entry.box
            let roofReach = Double(entry.heightUnits * 2 + 24)
            let spanX = Double(box.halfSize.x + box.halfSize.y + 18)
            let centerDiff = Double(box.center.x - box.center.y)
            let frontSum = Double(box.minX + box.minY + 12)
            let backLimit = Double(box.maxX + box.maxY) + roofReach

            func isBehind(_ ax: Double, _ ay: Double) -> Bool {
                let sum = ax + ay
                guard sum > frontSum, sum < backLimit else { return false }
                return abs((ax - ay) - centerDiff) < spanX
            }

            var occluded = isBehind(snap.player.exactX, snap.player.exactY)
            if !occluded {
                for enemy in snap.enemies where isBehind(enemy.exactX, enemy.exactY) {
                    occluded = true
                    break
                }
            }
            let targetAlpha: CGFloat = occluded ? fadeAlpha : 1.0
            if abs(entry.sprite.alpha - targetAlpha) > 0.01 {
                entry.sprite.alpha = targetAlpha
            }
        }
    }

    /// Node name prefix for a closed gate's barrier, `gate-barrier-<gate id>`.
    nonisolated static let gateBarrierPrefix = "gate-barrier-"
    nonisolated static let gateTileName = "gate-tile"
    nonisolated static let gateStripName = "gate-strip"
    nonisolated static let gateLightName = "gate-light"

    /// D-094 (`animation.md` § 8b): barricade art tiled along the gate's box,
    /// with a thin warning-light strip on its open face. The tiles partition
    /// the collision box and the strip lies inside it, so the art covers
    /// exactly what blocks. Without the barricade texture the tiles fall
    /// back to a drawn barrier (steel with hazard bands), still not the
    /// blockout fill.
    func gateBarrier(id: String, box: AABB, viewer: VecI) -> SKNode {
        let texture = environment.texture(assetId: Self.barricadeAssetId)
        let aspect = texture.map { Double($0.size().width / max($0.size().height, 1)) } ?? Self.barricadeFallbackAspect
        let layout = GateBarrier.layout(box: box, viewer: viewer, textureAspect: aspect)
        let root = SKNode()
        root.name = Self.gateBarrierPrefix + id
        // Above the permanent solids' art it abuts (rail cuts, walls), which
        // share the layer: ties in zPosition draw in undefined order.
        root.zPosition = 0.5

        for rect in layout.tiles {
            let along = CGFloat(layout.vertical ? rect.height : rect.width)
            let depth = CGFloat(layout.vertical ? rect.width : rect.height)
            let tile: SKNode
            if let texture {
                let sprite = SKSpriteNode(texture: texture, size: CGSize(width: along, height: depth))
                sprite.zRotation = layout.vertical ? .pi / 2 : 0
                tile = sprite
            } else {
                let sprite = SKSpriteNode(color: Palette.barrierSteel, size: CGSize(width: along, height: depth))
                sprite.zRotation = layout.vertical ? .pi / 2 : 0
                let band = SKSpriteNode(color: Palette.barrierHazard, size: CGSize(width: along * 0.5, height: depth * 0.4))
                sprite.addChild(band)
                tile = sprite
            }
            tile.name = Self.gateTileName
            tile.position = CGPoint(x: rect.centerX, y: rect.centerY)
            root.addChild(tile)
        }

        // The strip: a dark rail with amber lights along it. Its pattern,
        // not its colour alone, marks it as a barrier edge.
        let strip = SKSpriteNode(
            color: Palette.barrierRail,
            size: CGSize(width: layout.strip.width, height: layout.strip.height)
        )
        strip.name = Self.gateStripName
        strip.position = CGPoint(x: layout.strip.centerX, y: layout.strip.centerY)
        strip.zPosition = 0.1
        let length = CGFloat(layout.vertical ? layout.strip.height : layout.strip.width)
        let thickness = CGFloat(GateBarrier.stripThickness)
        let pitch = CGFloat(GateBarrier.lightLength + GateBarrier.lightGap)
        let count = max(1, Int((length / pitch).rounded(.down)))
        let used = CGFloat(count) * pitch - CGFloat(GateBarrier.lightGap)
        var along = -used / 2 + CGFloat(GateBarrier.lightLength) / 2
        for _ in 0..<count {
            let light = SKSpriteNode(
                color: Palette.barrierLight,
                size: layout.vertical
                    ? CGSize(width: thickness - 1, height: CGFloat(GateBarrier.lightLength))
                    : CGSize(width: CGFloat(GateBarrier.lightLength), height: thickness - 1)
            )
            light.name = Self.gateLightName
            light.position = layout.vertical ? CGPoint(x: 0, y: along) : CGPoint(x: along, y: 0)
            strip.addChild(light)
            along += pitch
        }
        root.addChild(strip)
        return root
    }

    nonisolated static let barricadeAssetId = "env_prop_barricade"
    /// `env_prop_barricade` is 128 × 48; the drawn fallback keeps its shape.
    nonisolated static let barricadeFallbackAspect = 128.0 / 48.0

    private func renderExtraction(_ snap: PresentationSnapshot) {
        beginLayer(.extraction)
        let zone = node(.extraction, "extraction") {
            SKShapeNode(
                rectOf: CGSize(
                    width: CGFloat(snap.extraction.halfSize.x * 2),
                    height: CGFloat(snap.extraction.halfSize.y * 2)
                )
            )
        }
        if let shape = zone as? SKShapeNode {
            shape.position = CGPoint(x: snap.extraction.center.x, y: snap.extraction.center.y)
            shape.fillColor = snap.extractionArmed ? Palette.extractionArmed : Palette.extractionLocked
            shape.strokeColor = Palette.extractionStroke
        }
        endLayer(.extraction)
    }

    private func cameraFieldPath(_ camera: PresentationSnapshot.CameraSprite, solids: [AABB], key: String) -> CGPath {
        let geometry = CameraFieldGeometry.Key(camera: camera, solids: solids)
        if let cached = cameraPaths[key], cached.0 == geometry { return cached.1 }
        let path = CameraFieldGeometry.path(geometry)
        cameraPaths[key] = (geometry, path)
        return path
    }

    /// BP-004: lifetime belongs to the integrity transition, not its one-tick event.
    /// Repeated snapshots cannot cancel destruction or restart a hit response.
    private func playCamera(_ camera: PresentationSnapshot.CameraSprite, reducedMotion: Bool) -> Bool {
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if reviewArt != nil {
            let contact = node(.cameraHousings, "benchmark-camera-contact-\(camera.id.raw)") {
                let shape = SKShapeNode(ellipseOf: CGSize(width: 22, height: 7))
                shape.fillColor = SKColor(white: 0, alpha: 0.24)
                shape.strokeColor = .clear
                return shape
            }
            contact.position = CGPoint(x: camera.x, y: camera.y - 2)
        }
        if let reviewArt, !benchmarkCompleteCamera {
            let sprite = node(.actors, "sprite-camera-\(camera.id.raw)") { SKSpriteNode() } as! SKSpriteNode
            sprite.texture = reviewArt.cameraStates[camera.integrity] ?? reviewArt.camera
            sprite.size = CGSize(width: 64, height: 96)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 1 - 88.0 / 96.0)
            sprite.position = CGPoint(x: camera.x, y: camera.y)
            sprite.removeAllActions()
            return true
        }
#endif
        let persistent = CameraPresentation.persistentState(integrity: camera.integrity)
        let settledClip = CameraPresentation.clipId(for: persistent)
        let transitionClip = camera.integrity <= 0 ? "camera_destroy" : settledClip
        guard sprites.isBacked(clipId: transitionClip),
              let settledTexture = sprites.lastTexture(clipId: settledClip)
        else { return false }
        let key = "camera-\(camera.id.raw)"
        guard let sprite = node(.actors, "sprite-\(key)", make: { SKSpriteNode() }) as? SKSpriteNode
        else { return false }
        sprite.zRotation = is25DProjected ? -WorldProjection.groundRotationRadians : 0
        sprite.size = CGSize(width: 64, height: is25DProjected ? 192 : 96)
        sprite.anchorPoint = sprites.anchorPoint(clipId: settledClip, boxHeight: 96, boxWidth: 64)
        sprite.position = CGPoint(x: camera.x, y: camera.y)
        if is25DProjected {
            sprite.zPosition = WorldProjection.depthOffset(worldX: CGFloat(camera.x), worldY: CGFloat(camera.y))
        }
        let token = "camera|\(camera.integrity)|\(reducedMotion)"
        guard activeClips[key] != token else { return true }
        activeClips[key] = token
        sprite.removeAllActions()
        if reducedMotion {
            sprite.texture = settledTexture
        } else {
            sprite.texture = sprites.firstTexture(clipId: transitionClip)
            if let animation = sprites.animation(clipId: transitionClip) {
                // Operational loops indefinitely. All damage responses finish on
                // the latest integrity's settled picture; cancellation removes
                // the entire old sequence when a newer integrity arrives.
                let action = camera.integrity == 3 ? animation : SKAction.sequence([
                    animation, SKAction.setTexture(settledTexture, resize: false)
                ])
                sprite.run(action, withKey: "camera-state")
            } else {
                sprite.texture = settledTexture
            }
        }
        return true
    }

    private func renderCameras(_ snap: PresentationSnapshot, reducedMotion: Bool) {
        beginLayer(.cameraFields)
        beginLayer(.cameraHousings)
        beginLayer(.actors)

        for camera in snap.cameras {
            let key = "camera-\(camera.id.raw)"
            let position = CGPoint(x: camera.x, y: camera.y)

            // The housing family, drawn under the head.
            //
            // The two compose rather than fight: the housing art is a pole
            // filling the box top to bottom, and the legacy head clip occupies
            // only the middle band, so the pole reads behind and around it.
            // The head keeps every Integrity state (camera-destruction.md §16),
            // which is why this is an underlay and not a replacement.
            //
            // A destroyed Camera keeps its housing, matching T411 keeping the
            // mount footprint: the pole is still standing, the head is wrecked.
#if DEBUG || SS_RENDERER_TEST_SUPPORT
            let suppressHousing = reviewArt != nil || benchmarkCompleteCamera
#else
            let suppressHousing = false
#endif
            if !suppressHousing, let family = camera.housingFamily,
               let texture = environment.cameraTexture(for: family)
            {
                let housing = node(.cameraHousings, "housing-\(camera.id.raw)") {
                    SKSpriteNode(texture: texture, size: CGSize(width: 64, height: 96))
                }
                if let housingSprite = housing as? SKSpriteNode {
                    housingSprite.texture = texture
                    housingSprite.zRotation = is25DProjected ? -WorldProjection.groundRotationRadians : 0
                    housingSprite.size = CGSize(width: 64, height: is25DProjected ? 192 : 96)
                    housingSprite.anchorPoint = sprites.anchorPoint(
                        clipId: camera.clipId, boxHeight: 96, boxWidth: 64)
                    if is25DProjected {
                        housingSprite.zPosition = WorldProjection.depthOffset(
                            worldX: CGFloat(camera.x), worldY: CGFloat(camera.y))
                    }
                }
                housing.position = position
            }

            let drawn = playCamera(camera, reducedMotion: reducedMotion)
            if !drawn {
                let body = node(.actors, key) {
                    let shape = SKShapeNode(circleOfRadius: 12)
                    shape.strokeColor = .clear
                    return shape
                }
                body.position = position
                (body as? SKShapeNode)?.fillColor = Palette.cameraFill(camera.presentationState)
            }

            // BP-004: persistent damage-stage notches are independent of clip playback.
            // Only standard Cameras enter this loop; Captain emitters cannot inherit them.
            if camera.integrity == 2 || camera.integrity == 1 {
                let marker = node(.actors, "camera-damage-\(camera.id.raw)") {
                    let badge = SKShapeNode(rectOf: CGSize(width: 13, height: 10), cornerRadius: 2)
                    badge.fillColor = SKColor(white: 0.08, alpha: 1)
                    badge.strokeColor = SKColor(white: 0.8, alpha: 1)
                    badge.lineWidth = 0.75
                    badge.zPosition = 2
                    for index in 0..<2 {
                        let notch = SKShapeNode(rectOf: CGSize(width: 2, height: 6))
                        notch.name = "notch-\(index)"
                        notch.fillColor = SKColor(white: 0.95, alpha: 1)
                        notch.strokeColor = .clear
                        notch.position.x = CGFloat(index * 5 - 2)
                        badge.addChild(notch)
                    }
                    return badge
                }
                marker.position = CGPoint(x: camera.x - 13, y: camera.y + 18)
                if is25DProjected {
                    marker.zRotation = -WorldProjection.groundRotationRadians
                    marker.yScale = 2.0
                } else {
                    marker.zRotation = 0
                    marker.yScale = 1.0
                }
                marker.childNode(withName: "notch-0")?.position.x = camera.integrity == 2 ? 0 : -2.5
                marker.childNode(withName: "notch-1")?.position.x = 2.5
                marker.childNode(withName: "notch-1")?.isHidden = camera.integrity == 2
            }

            guard camera.fieldVisible else { continue }
            let fieldKey = "field-\(camera.id.raw)"
            let field = node(.cameraFields, fieldKey) { SKShapeNode() }
            if let shape = field as? SKShapeNode {
                let geometry = CameraFieldGeometry.Key(camera: camera, solids: snap.solids)
                if cameraPaths[fieldKey]?.0 != geometry || shape.path == nil {
                    shape.path = cameraFieldPath(camera, solids: snap.solids, key: fieldKey)
                }
                shape.position = .zero
                shape.fillColor = camera.detecting ? Palette.cameraFieldDetecting : Palette.cameraField
                if is25DProjected {
                    applyPairedFieldContour(shape)
                } else {
                    shape.strokeColor = .clear
#if DEBUG || SS_RENDERER_TEST_SUPPORT
                    applyBenchmarkFieldContrast(shape)
#endif
                }
            }
        }

        // D-078: the Captain Camera stands at every emitter, lit where its field
        // is live. Unified (32, 88) ground-contact anchor matches Municipal Cameras.
        for housing in snap.captainHousings {
            guard let texture = environment.captainTexture(housing) else { continue }
            let sprite = node(.cameraHousings, "captain-\(housing.id)") {
                SKSpriteNode(texture: texture, size: CGSize(width: 64, height: 96))
            }
            if let capSprite = sprite as? SKSpriteNode {
                capSprite.texture = texture
                capSprite.zRotation = is25DProjected ? -WorldProjection.groundRotationRadians : 0
                capSprite.size = CGSize(width: 64, height: is25DProjected ? 192 : 96)
                capSprite.anchorPoint = CGPoint(x: 0.5, y: 1.0 - 88.0 / 96.0)
                if is25DProjected {
                    capSprite.zPosition = CGFloat(Layer.actors.rawValue - Layer.cameraHousings.rawValue)
                        + WorldProjection.depthOffset(worldX: CGFloat(housing.x), worldY: CGFloat(housing.y))
                }
            }
            sprite.position = CGPoint(x: housing.x, y: housing.y)
        }

        if let field = snap.captainField {
            let node = node(.cameraFields, "captain-field") { SKShapeNode() }
            if let shape = node as? SKShapeNode {
                let geometry = CameraFieldGeometry.Key(camera: field, solids: snap.solids)
                if cameraPaths["captain-field"]?.0 != geometry || shape.path == nil {
                    shape.path = cameraFieldPath(field, solids: snap.solids, key: "captain-field")
                }
                shape.position = .zero
                shape.fillColor = Palette.captainField
                if is25DProjected {
                    applyPairedFieldContour(shape)
                } else {
                    shape.strokeColor = .clear
#if DEBUG || SS_RENDERER_TEST_SUPPORT
                    applyBenchmarkFieldContrast(shape)
#endif
                }
            }
        }
        renderPatrolCones(snap)
        endLayer(.cameraFields)
        endLayer(.cameraHousings)
        // .actors is closed in renderActors, which also emits into it.
    }

    /// D-091 (animation.md § 8a): each unaware patrol member's vision cone on
    /// the ground, from the snapshot's solid-clipped outline. A pale fill
    /// under a dashed boundary, so it reads apart from the solid-edged amber
    /// Camera fields and the grey Captain cone. It goes when the member is
    /// alerted (it leaves `patrolCones`). Nothing sweeps, so Reduced Motion
    /// draws it unchanged.
    nonisolated static let patrolConeName = "patrol-cone"
    nonisolated static let patrolEdgeName = "patrol-cone-edge"

    private func renderPatrolCones(_ snap: PresentationSnapshot) {
        let liveIds = Set(snap.patrolCones.map(\.id))
        for id in patrolConePaths.keys where !liveIds.contains(id) {
            patrolConePaths.removeValue(forKey: id)
        }
        for cone in snap.patrolCones {
            let fillNode = node(.cameraFields, "patrol-cone-\(cone.id.raw)") {
                let shape = SKShapeNode()
                shape.name = Self.patrolConeName
                return shape
            }
            let edgeNode = node(.cameraFields, "patrol-edge-\(cone.id.raw)") {
                let shape = SKShapeNode()
                shape.name = Self.patrolEdgeName
                return shape
            }
            let cachedPaths: (fill: CGPath, dashed: CGPath)
            if let existing = patrolConePaths[cone.id], existing.outline == cone.outline {
                cachedPaths = (existing.fill, existing.dashed)
            } else {
                let fillPath = Geometry.polygonPath(cone.outline)
                let dashedPath = fillPath.copy(dashingWithPhase: 0, lengths: Palette.patrolConeDash)
                patrolConePaths[cone.id] = (cone.outline, fillPath, dashedPath)
                cachedPaths = (fillPath, dashedPath)
            }
            if let fill = fillNode as? SKShapeNode {
                if fill.path !== cachedPaths.fill { fill.path = cachedPaths.fill }
                fill.fillColor = Palette.patrolCone
                fill.strokeColor = .clear
            }
            if let edge = edgeNode as? SKShapeNode {
                if edge.path !== cachedPaths.dashed { edge.path = cachedPaths.dashed }
                edge.fillColor = .clear
                edge.strokeColor = Palette.patrolConeEdge
                edge.lineWidth = 2
            }
        }
    }

    /// bosses.md telegraphs. Wind-up is carried by outline weight and fill so a
    /// Reduced Flash setting can drop the fill without losing the warning.
    private func renderTelegraphs(_ snap: PresentationSnapshot) {
        beginLayer(.telegraphs)
        let liveKeys = Set(snap.telegraphs.map(\.key))
        for key in telegraphPaths.keys where !liveKeys.contains(key) {
            telegraphPaths.removeValue(forKey: key)
        }
        for telegraph in snap.telegraphs {
            let shapeNode = node(.telegraphs, telegraph.key) { SKShapeNode() }
            guard let shape = shapeNode as? SKShapeNode else { continue }
            let pathKey = TelegraphPathKey(
                kind: telegraph.kind,
                rangeUnits: telegraph.rangeUnits,
                headingMilli: telegraph.headingMilli,
                halfAngleMilli: telegraph.halfAngleMilli,
                widthUnits: telegraph.widthUnits
            )
            let path: CGPath
            if let existing = telegraphPaths[telegraph.key], existing.0 == pathKey {
                path = existing.1
            } else {
                switch telegraph.kind {
                case .cone, .emitterField:
                    path = Geometry.conePath(
                        range: telegraph.rangeUnits,
                        headingMilli: telegraph.headingMilli,
                        fieldAngleMilli: telegraph.halfAngleMilli * 2
                    )
                case .lane:
                    path = Geometry.lanePath(
                        range: telegraph.rangeUnits,
                        headingMilli: telegraph.headingMilli,
                        width: telegraph.widthUnits
                    )
                }
                telegraphPaths[telegraph.key] = (pathKey, path)
            }
            if shape.path !== path {
                shape.path = path
            }
            shape.position = CGPoint(x: telegraph.x, y: telegraph.y)
            // Fill deepens as the resolve approaches; the outline is always
            // present so the shape reads without relying on the flash.
            let progress = CGFloat(telegraph.progressPermille) / 1000
            shape.fillColor = Palette.telegraphFill(progress: progress, locked: telegraph.locked)
            shape.strokeColor = Palette.telegraphStroke
            shape.lineWidth = telegraph.locked ? 4 : 2
        }
        endLayer(.telegraphs)
    }

    /// `visual-language-002`: paired dark outer + light inner field contour so
    /// Camera and Captain cones stay legible over bright granite and dark asphalt.
    private func applyPairedFieldContour(_ shape: SKShapeNode) {
        let childName = "paired-field-inner"
        shape.strokeColor = SKColor(white: 0.08, alpha: 0.92)
        shape.lineWidth = 3
        let inner: SKShapeNode
        if let existing = shape.childNode(withName: childName) as? SKShapeNode {
            inner = existing
        } else {
            inner = SKShapeNode()
            inner.name = childName
            inner.fillColor = .clear
            inner.strokeColor = SKColor(white: 0.96, alpha: 0.88)
            inner.lineWidth = 1.2
            inner.zPosition = 0.1
            shape.addChild(inner)
        }
        if inner.path !== shape.path {
            inner.path = shape.path
        }
    }

    private func renderMines(_ snap: PresentationSnapshot) {
        beginLayer(.mines)
        for mine in snap.mines {
            let radius = CGFloat(mine.radius)
            let position = CGPoint(x: mine.x, y: mine.y)
            // D-122: 2-unit dark outer keyline so the hazard ring reads cleanly
            // over bright plaza limestone as well as dark asphalt.
            let keylineNode = node(.mines, "mine-keyline-\(mine.id.raw)") {
                let shape = SKShapeNode(circleOfRadius: radius)
                shape.fillColor = .clear
                shape.strokeColor = Palette.mineKeyline
                shape.zPosition = -0.1
                return shape
            }
            keylineNode.position = position
            (keylineNode as? SKShapeNode)?.lineWidth = mine.armed ? 8 : 6

            let mineNode = node(.mines, "mine-\(mine.id.raw)") {
                SKShapeNode(circleOfRadius: radius)
            }
            mineNode.position = position
            if let shape = mineNode as? SKShapeNode {
                shape.fillColor = mine.armed ? Palette.mineArmedWash : .clear
                shape.strokeColor = Palette.mineStroke
                shape.lineWidth = mine.armed ? 4 : 2
            }

            if !mine.armed, mine.armRemaining > 0 {
                let sweepNode = node(.mines, "mine-sweep-\(mine.id.raw)") {
                    let shape = SKShapeNode()
                    shape.fillColor = .clear
                    shape.strokeColor = Palette.mineStroke
                    shape.lineWidth = 3.5
                    shape.zPosition = 0.1
                    return shape
                }
                sweepNode.position = position
                // Arming countdown sweeps clockwise toward full ring at arm == 0.
                let totalArm: CGFloat = 45.0
                let progress = max(0.05, min(1.0, 1.0 - CGFloat(mine.armRemaining) / totalArm))
                let arc = CGMutablePath()
                arc.addArc(
                    center: .zero,
                    radius: max(2, radius - 3),
                    startAngle: .pi / 2,
                    endAngle: .pi / 2 - 2 * .pi * progress,
                    clockwise: true
                )
                (sweepNode as? SKShapeNode)?.path = arc
            }
        }
        endLayer(.mines)
    }

    private func renderSpawnSockets(_ snap: PresentationSnapshot) {
        beginLayer(.spawnSockets)
        for (index, socket) in snap.spawnSockets.enumerated() {
            let dot = node(.spawnSockets, "socket-\(index)") {
                let shape = SKShapeNode(circleOfRadius: 3)
                shape.fillColor = Palette.spawnSocket
                shape.strokeColor = .clear
                return shape
            }
            dot.position = CGPoint(x: socket.x, y: socket.y)
        }
        endLayer(.spawnSockets)
    }

    private func renderActors(_ snap: PresentationSnapshot, reducedMotion: Bool) {
        let playerPosition = is25DProjected
            ? CGPoint(x: snap.player.exactX, y: snap.player.exactY)
            : CGPoint(x: snap.player.x, y: snap.player.y)
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        let previousPlayerClip = activeClips["player"]
        let previousPlayerTexture = (nodes[.actors]?["sprite-player"] as? SKSpriteNode)?.texture
#endif
        // clip-metadata-001 sprite box for the Player.
        // A reaction (hurt) is preferred and the state clip is the fallback,
        // so an unbacked reaction never costs the Player its sprite.
        let playerCandidates: [(String?, ClipOccurrence?)] = [
            (snap.playerReactionClipId, snap.playerReactionOccurrence), (snap.playerClipId, nil)
        ]
        let playerDrawn = playerCandidates.contains { candidate in
            guard let clip = candidate.0 else { return false }
            return playClip(
                clip,
                direction: snap.playerDirection,
                key: "player",
                at: playerPosition,
                boxWidth: 64,
                boxHeight: 64,
                layer: .actors, occurrence: candidate.1, tick: snap.tick, reducedMotion: reducedMotion
            )
        }
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        applyBenchmarkPlayerSettle(snap, reducedMotion: reducedMotion, drawn: playerDrawn,
            previousClip: previousPlayerClip, previousTexture: previousPlayerTexture)
#endif
        if let ghost {
            // A silhouette only: no sprite, clip, or reaction, so it cannot be
            // mistaken for the live Player. Drawn beneath the live Player.
            let shape = node(.actors, "ghost-player") {
                let shape = SKShapeNode(path: Geometry.silhouettePath(snap.player.silhouette))
                shape.fillColor = Palette.playerFill
                shape.strokeColor = Palette.playerStroke
                shape.lineWidth = 2
                shape.zPosition = -0.5
                return shape
            }
            shape.position = ghost.position
            shape.alpha = Self.ghostAlpha * ghost.fade
        }
        beginLayer(.actorShadows)
        outlineTargets.removeAll(keepingCapacity: true)
        if !playerDrawn {
            let player = node(.actors, "player") {
                let shape = SKShapeNode(path: Geometry.silhouettePath(snap.player.silhouette))
                shape.fillColor = Palette.playerFill
                shape.strokeColor = Palette.playerStroke
                shape.lineWidth = 2
                return shape
            }
            player.position = playerPosition
        }
        addContrast(
            key: "player",
            spriteDrawn: playerDrawn,
            at: playerPosition,
            radius: snap.player.radius,
            silhouette: snap.player.silhouette,
            faction: .player,
            unaware: false
        )

        for enemy in snap.enemies {
            let key = "enemy-\(enemy.id.raw)"
            let position = is25DProjected
                ? CGPoint(x: enemy.exactX, y: enemy.exactY)
                : CGPoint(x: enemy.x, y: enemy.y)
            let box = Self.spriteBox(for: enemy.role)
            // Reaction first, then the state clip, then the blockout below.
            let candidates: [(String?, ClipOccurrence?)] = [
                (enemy.reactionClipId, enemy.reactionOccurrence),
                (enemy.clipId, enemy.heldClipOccurrence), (enemy.fallbackClipId, nil)
            ]
            let drawn = candidates.contains { candidate in
                guard let clip = candidate.0 else { return false }
                return playClip(
                    clip,
                    direction: enemy.direction,
                    key: key,
                    at: position,
                    boxWidth: box.width,
                    boxHeight: box.height,
                    layer: .actors, occurrence: candidate.1, tick: snap.tick, reducedMotion: reducedMotion
                )
            }
            if !drawn {
                let body = node(.actors, key) {
                    let shape = SKShapeNode(path: Geometry.silhouettePath(enemy.silhouette))
                    shape.fillColor = Palette.enemyFill(enemy.role)
                    shape.strokeColor = Palette.enemyStroke
                    shape.lineWidth = 1
                    return shape
                }
                body.position = position
            }
            addContrast(
                key: key,
                spriteDrawn: drawn,
                at: position,
                radius: enemy.radius,
                silhouette: enemy.silhouette,
                faction: .enemy,
                unaware: enemy.unaware
            )
        }
        endLayer(.actorShadows)

        // Defeated enemies play their defeat clip where it is backed. There is
        // deliberately no blockout fallback: a defeated enemy must not look alive.
        for fallen in snap.defeated {
            guard let clipId = fallen.clipId else { continue }
            let box = Self.spriteBox(for: fallen.role)
            let fallenPos = is25DProjected
                ? CGPoint(x: fallen.exactX, y: fallen.exactY)
                : CGPoint(x: fallen.x, y: fallen.y)
            _ = playClip(
                clipId,
                direction: fallen.direction,
                key: "defeated-\(fallen.id.raw)",
                at: fallenPos,
                boxWidth: box.width,
                boxHeight: box.height,
                layer: .actors, occurrence: fallen.heldClipOccurrence, tick: snap.tick, reducedMotion: reducedMotion
            )
        }
        endLayer(.actors)
        syncOutlines()
    }

    // MARK: - D-094 actor contrast

    nonisolated static let outlineName = "faction-outline"
    nonisolated static let shadowKeyPrefix = "shadow-"
    /// The shadow sits a little below the actor's centre, where its feet are.
    private static let shadowDrop: CGFloat = 0.3

    /// Outline weight in scene units: one screen point. `GameScene` sets it
    /// from the HUD projector; the default is the reference 844-point canvas.
    var outlineWidthUnits: CGFloat = CGFloat(PresentationCamera.visibleWidth) / 844

    /// Sprites whose outline follows their current animation frame.
    private var outlineTargets: [(sprite: SKSpriteNode, faction: ActorContrast.Faction)] = []

    /// The ground shadow and the faction outline for one actor.
    private func addContrast(
        key: String,
        spriteDrawn: Bool,
        at position: CGPoint,
        radius: Int,
        silhouette: ActorSilhouette,
        faction: ActorContrast.Faction,
        unaware: Bool = false
    ) {
        let size = ActorContrast.shadowSize(radius: radius)
        let shadow = node(.actorShadows, Self.shadowKeyPrefix + key) { () -> SKNode in
            let sprite = SKSpriteNode(texture: shadowTexture)
            sprite.size = CGSize(width: size.width, height: size.height)
            return sprite
        }
        shadow.position = is25DProjected
            ? position
            : CGPoint(x: position.x, y: position.y - CGFloat(radius) * Self.shadowDrop)
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if key == "player", benchmarkPlayerShadowAtGroundRoot {
            shadow.position = position
        }
#endif

        // BP-010 (`visual-language-002`): projected ground rings replace per-frame
        // `OutlineTextures` GPU readback in 2.5D production play.
        if is25DProjected {
            if faction == .player {
                let ring = node(.actorShadows, "player-ground-ring") { () -> SKNode in
                    let r = CGFloat(radius + 4)
                    let path = CGMutablePath()
                    path.addEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                    for angle in [CGFloat(0), .pi / 2, .pi, 3 * .pi / 2] {
                        path.move(to: CGPoint(x: (r - 2.5) * cos(angle), y: (r - 2.5) * sin(angle)))
                        path.addLine(to: CGPoint(x: (r + 3.5) * cos(angle), y: (r + 3.5) * sin(angle)))
                    }
                    let shape = SKShapeNode(path: path)
                    shape.fillColor = .clear
                    shape.strokeColor = Palette.playerGroundRing
                    shape.lineWidth = 2.0
                    shape.zPosition = 0.2
                    return shape
                }
                ring.position = position
            } else if !unaware {
                let ring = node(.actorShadows, "enemy-ground-ring-\(key)") { () -> SKNode in
                    let r = CGFloat(radius + 3)
                    let base = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2), transform: nil)
                    let dashed = base.copy(dashingWithPhase: 0, lengths: [6, 4])
                    let shape = SKShapeNode(path: dashed)
                    shape.fillColor = .clear
                    shape.strokeColor = Palette.enemyGroundRing
                    shape.lineWidth = 1.75
                    shape.zPosition = 0.15
                    return shape
                }
                ring.position = position
            }
            if spriteDrawn, let sprite = nodes[.actors]?["sprite-\(key)"] as? SKSpriteNode {
                outlineTargets.append((sprite, faction))
            }
            if spriteDrawn { return }
        }

        if spriteDrawn, let sprite = nodes[.actors]?["sprite-\(key)"] as? SKSpriteNode {
            outlineTargets.append((sprite, faction))
        } else if let shape = nodes[.actors]?[key] as? SKShapeNode {
            // Blockout: the outline is a stroke on the silhouette, dashed for
            // enemies, so the fallback carries faction by shape too.
            shape.strokeColor = .clear
            let outline = (shape.children.first { $0.name == Self.outlineName } as? SKShapeNode) ?? {
                let path = Geometry.silhouettePath(silhouette)
                let made = SKShapeNode(
                    path: ActorContrast.dashed(faction)
                        ? path.copy(dashingWithPhase: 0, lengths: [4, 3])
                        : path
                )
                made.name = Self.outlineName
                made.fillColor = .clear
                shape.addChild(made)
                return made
            }()
            outline.strokeColor = Palette.outline(faction)
            outline.lineWidth = outlineWidthUnits
        }
    }

    /// Points each live sprite's outline at its current frame. Called after
    /// actions are evaluated (`GameScene.didEvaluateActions`) so the outline
    /// never trails the animation, and at the end of every render.
    func syncOutlines(samplingScale: Int = 1, force: Bool = false) {
        if is25DProjected, !force, visualLanguage?.readability?.runtimeOutlineReadback == false {
            return
        }
        for (sprite, faction) in outlineTargets {
            let outline = (sprite.children.first { $0.name == Self.outlineName } as? SKSpriteNode) ?? {
                let made = SKSpriteNode()
                made.name = Self.outlineName
                sprite.addChild(made)
                return made
            }()
            // SpriteKit's size includes this node's scale. The child inherits
            // that scale, so its mask and placement must use the unscaled canvas.
            let logicalSize = CGSize(width: abs(sprite.size.width / sprite.xScale),
                                     height: abs(sprite.size.height / sprite.yScale))
            guard let texture = sprite.texture,
                  let entry = outlines.outline(
                      for: texture,
                      faction: faction,
                      logicalSize: logicalSize,
                      samplingScale: samplingScale,
                      sourceImage: sprites.untrimmedSourceImage(for: texture)
                  )
            else {
                outline.isHidden = true
                continue
            }
            outline.isHidden = false
            if outline.texture !== entry.texture { outline.texture = entry.texture }
            let source = entry.maskSize
            let pad = CGFloat(entry.pad)
            let grownW = (source.width + 2 * pad) / max(source.width, 1)
            let grownH = (source.height + 2 * pad) / max(source.height, 1)
            outline.size = CGSize(width: logicalSize.width * grownW, height: logicalSize.height * grownH)
            outline.anchorPoint = CGPoint(
                x: (sprite.anchorPoint.x * source.width + pad) / (source.width + 2 * pad),
                y: (sprite.anchorPoint.y * source.height + pad) / (source.height + 2 * pad)
            )
            outline.position = .zero
        }
    }

    /// One soft ellipse at 35% black, feathered at the rim, shared by every
    /// actor. Generated once.
    private static func makeShadowTexture() -> SKTexture {
        let width = 64
        let height = 32
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let feather = 0.3
        for y in 0..<height {
            for x in 0..<width {
                let nx = (Double(x) + 0.5 - Double(width) / 2) / (Double(width) / 2)
                let ny = (Double(y) + 0.5 - Double(height) / 2) / (Double(height) / 2)
                let d = (nx * nx + ny * ny).squareRoot()
                let edge = max(0, min(1, (1 - d) / feather))
                let alpha = UInt8((ActorContrast.shadowOpacity * edge * 255).rounded())
                pixels[(y * width + x) * 4 + 3] = alpha
            }
        }
        return OutlineTextures.texture(pixels: pixels, width: width, height: height, smooth: true)
            ?? SKTexture()
    }

    /// combat-001 projectiles. Drawn from the authoritative swept segment so a
    /// fast bolt stays visible between ticks.
    private func renderProjectiles(_ snap: PresentationSnapshot) {
        beginLayer(.projectiles)
        for projectile in snap.projectiles {
            let key = "shot-\(projectile.id.raw)"
            let curr = is25DProjected
                ? CGPoint(x: projectile.exactX, y: projectile.exactY)
                : CGPoint(x: projectile.x, y: projectile.y)
            let prev = is25DProjected
                ? CGPoint(x: projectile.exactPreviousX, y: projectile.exactPreviousY)
                : CGPoint(x: projectile.previousX, y: projectile.previousY)
            let diameter = CGFloat(projectile.radius * 2)
            let shotNode = node(.projectiles, key) {
                let shape = SKShapeNode(circleOfRadius: CGFloat(projectile.radius))
                shape.strokeColor = SKColor(white: 0.08, alpha: 0.85)
                shape.lineWidth = 1
                return shape
            }
            shotNode.position = curr
            (shotNode as? SKShapeNode)?.fillColor =
                projectile.hostile ? Palette.hostileProjectile : Palette.playerProjectile

            let trailKey = "trail-\(projectile.id.raw)"
            let trailNode = node(.projectiles, trailKey) {
                let sprite = SKSpriteNode(color: .white, size: CGSize(width: 1, height: diameter * 0.5))
                sprite.anchorPoint = CGPoint(x: 0, y: 0.5)
                return sprite
            }
            if let trail = trailNode as? SKSpriteNode {
                let dx = curr.x - prev.x
                let dy = curr.y - prev.y
                let length = hypot(dx, dy)
                trail.isHidden = length < 0.1
                trail.position = prev
                trail.size = CGSize(width: max(0.1, length), height: CGFloat(projectile.radius))
                trail.zRotation = atan2(dy, dx)
                trail.color = projectile.hostile
                    ? Palette.hostileProjectileTrail
                    : Palette.playerProjectileTrail
            }
        }
        endLayer(.projectiles)
    }

    private func renderMarkers(_ snap: PresentationSnapshot) {
        beginLayer(.markers)
        for enemy in snap.enemies where enemy.unaware {
            let marker = node(.markers, "unaware-\(enemy.id.raw)") {
                let label = SKLabelNode(fontNamed: "Menlo-Bold")
                label.text = "?"
                label.fontSize = 18
                label.fontColor = Palette.unawareMarker
                label.verticalAlignmentMode = .bottom
                label.horizontalAlignmentMode = .center
                return label
            }
            if is25DProjected {
                let lift = Self.unawareMarkerLift(radius: enemy.radius) * WorldProjection.invSqrt2 * 2
                marker.position = CGPoint(x: CGFloat(enemy.exactX) + lift * 0.5, y: CGFloat(enemy.exactY) + lift * 0.5)
                marker.zRotation = -WorldProjection.groundRotationRadians
                marker.yScale = 2.0
            } else {
                marker.position = CGPoint(x: CGFloat(enemy.x), y: CGFloat(enemy.y) + Self.unawareMarkerLift(radius: enemy.radius))
                marker.zRotation = 0
                marker.yScale = 1.0
            }
        }
        for (index, marker) in snap.queryMarkers.enumerated() {
            let ring = node(.markers, "query-\(marker.id.raw)-\(index)") {
                let shape = SKShapeNode(circleOfRadius: CGFloat(marker.radius))
                shape.fillColor = .clear
                shape.strokeColor = Palette.queryMarker
                shape.lineWidth = 2
                return shape
            }
            ring.position = CGPoint(x: marker.x, y: marker.y)
        }
        endLayer(.markers)
    }
}

/// Grayscale role palette. visual-language-001 owns the authored values; these
/// are the blockout stand-ins used until asset intake accepts final art.

extension WorldRenderer {
    /// Two drifting haze layers.
    ///
    /// `civic-seam-visual-direction.md` §7: fog is layered presentation with
    /// bounded effects. Bounded is the operative word — this is cosmetic only.
    /// It reads `snap.tick` and never writes anything, so it cannot reach the
    /// state digest, and the layer ordering keeps it below every cue a player
    /// needs to survive.
    ///
    /// The grid is built once and then *moved*. A tiling texture repeats every
    /// `fogTileUnits`, so translating the layer by an offset taken modulo that
    /// size scrolls forever with no seam and no per-frame allocation. The grid
    /// runs one tile past the arena on each side, so the wrap never exposes an
    /// edge.
    func renderFog(_ snap: PresentationSnapshot, reducedMotion: Bool) {
        // D-094: both layers drop to half their authored opacity while an
        // aware enemy is on screen, easing over 0.5 s. Layer alpha multiplies
        // the authored texture alpha, so this scales, never replaces, it.
        let opacity = CGFloat(fogThinning.update(snap))
        guard environment.hasFog else { return }
        buildFogIfNeeded(snap)
        // D-099 daily fog density scales the authored opacity before D-094
        // thinning, so fog still thins in a fight. Node alpha cannot exceed
        // 1, so density above 100% adds a second copy of each tile at the
        // excess (see `FogDensity`).
        let split = FogDensity.split(density: fogDensity * opacity)
        for layer in [Layer.fogLow, Layer.fogHigh] {
            layers[layer]?.alpha = split.base
            for tile in layers[layer]?.children ?? [] {
                tile.children.first { $0.name == FogDensity.boostName }?.alpha = split.boost
            }
        }

        for (layer, speed) in [
            (Layer.fogLow, Self.fogLowDriftMilli),
            (Layer.fogHigh, Self.fogHighDriftMilli)
        ] {
            // Derived from the authoritative tick, so the drift is identical on
            // every device and freezes with the simulation rather than running
            // on while the game is paused.
            let offset = reducedMotion ? 0 : Self.fogOffset(tick: snap.tick, speedMilli: speed)
            layers[layer]?.position = CGPoint(x: offset, y: offset / 2)
        }
    }

    /// Offset for one layer, wrapped to the tile so it never runs away.
    ///
    /// `nonisolated` because it is arithmetic on a tick and touches no UI state;
    /// that also lets the App tests exercise it without hopping to the main actor.
    nonisolated static func fogOffset(tick: UInt64, speedMilli: Int) -> CGFloat {
        let travelled = Int64(tick % 1_000_000) * Int64(speedMilli) / 1000
        let tile = Int64(fogTileUnits)
        return CGFloat(travelled % tile)
    }

    private func buildFogIfNeeded(_ snap: PresentationSnapshot) {
        guard !fogBuilt else { return }
        let tile = CGFloat(Self.fogTileUnits)
        let bounds = snap.arenaBounds
        // One tile of margin on every side, so a wrapped layer still covers the
        // arena at its furthest offset.
        let minX = CGFloat(bounds.center.x - bounds.halfSize.x) - tile
        let minY = CGFloat(bounds.center.y - bounds.halfSize.y) - tile
        let maxX = CGFloat(bounds.center.x + bounds.halfSize.x) + tile
        let maxY = CGFloat(bounds.center.y + bounds.halfSize.y) + tile

        for (layer, assetId) in [
            (Layer.fogLow, "env_fog_low"),
            (Layer.fogHigh, "env_fog_high")
        ] {
            guard let node = layers[layer],
                  let texture = environment.texture(assetId: assetId)
            else { continue }
            var y = minY
            while y < maxY {
                var x = minX
                while x < maxX {
                    let sprite = SKSpriteNode(texture: texture, size: CGSize(width: tile, height: tile))
                    sprite.position = CGPoint(x: x + tile / 2, y: y + tile / 2)
                    sprite.addChild(FogDensity.boostSprite(texture: texture, size: sprite.size))
                    node.addChild(sprite)
                    x += tile
                }
                y += tile
            }
        }
        fogBuilt = true
    }

    /// One fog tile, in world units. The art is authored square and tiling.
    nonisolated static let fogTileUnits = 512
    /// Milli-units per tick. The upper layer moves faster: wind is stronger off
    /// the ground, and the difference is what gives the two layers depth.
    nonisolated static let fogLowDriftMilli = 120
    nonisolated static let fogHighDriftMilli = 300
}

enum Palette {
    /// The edge where two ground surfaces meet. Dark and thin: a joint, not a
    /// line drawn on top of the city.
    /// Kerbstone, not a drawn line. It was `white: 0.13` — near black, which is
    /// what made a zone boundary read as a cut rather than as a street edge.
    static let kerb = SKColor(white: 0.62, alpha: 0.55)
    static let kerbShadow = SKColor(white: 0.10, alpha: 0.35)
    static let solidFill = SKColor(red: 0.34, green: 0.33, blue: 0.31, alpha: 1)
    static let solidStroke = SKColor(red: 0.20, green: 0.19, blue: 0.18, alpha: 1)
    static let playerFill = SKColor(white: 0.92, alpha: 1)
    static let playerStroke = SKColor(white: 1, alpha: 0.7)
    static let enemyStroke = SKColor(white: 0.75, alpha: 0.8)
    static let extractionArmed = SKColor(red: 0.2, green: 0.45, blue: 0.35, alpha: 0.35)
    static let extractionLocked = SKColor(red: 0.2, green: 0.45, blue: 0.35, alpha: 0.12)
    static let extractionStroke = SKColor(white: 0.7, alpha: 0.6)
    static let cameraField = SKColor(red: 0.9, green: 0.7, blue: 0.1, alpha: 0.12)
    static let cameraFieldDetecting = SKColor(red: 0.9, green: 0.7, blue: 0.1, alpha: 0.28)
    static let captainField = SKColor(white: 0.75, alpha: 0.18)
    /// D-091 patrol cone: a cool, pale wash with a dashed edge, apart from
    /// the amber Camera fields and the grey Captain cone.
    static let patrolCone = SKColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 0.14)
    static let patrolConeEdge = SKColor(red: 0.70, green: 0.85, blue: 1.0, alpha: 0.75)
    static let patrolConeDash: [CGFloat] = [10, 8]
    static let spawnSocket = SKColor(white: 0.45, alpha: 0.5)
    static let queryMarker = SKColor(white: 0.8, alpha: 0.7)
    /// D-089 `?` marker. Neutral: the glyph, not the colour, carries the state.
    static let unawareMarker = SKColor(white: 0.92, alpha: 0.95)
    static let playerProjectile = SKColor(red: 1, green: 0.94, blue: 0.78, alpha: 1)
    static let playerProjectileTrail = SKColor(red: 1, green: 0.94, blue: 0.78, alpha: 0.35)
    static let hostileProjectile = SKColor(red: 0.95, green: 0.45, blue: 0.30, alpha: 1)
    static let hostileProjectileTrail = SKColor(red: 0.95, green: 0.45, blue: 0.30, alpha: 0.30)
    /// D-122 (`visual-language-002`): high-contrast `#EF4B47` crimson-vermilion
    /// hazard stroke with a dark outer keyline and subtle armed wash.
    static let mineStroke = SKColor(red: 239.0 / 255.0, green: 75.0 / 255.0, blue: 71.0 / 255.0, alpha: 0.95)
    static let mineKeyline = SKColor(white: 0.08, alpha: 0.92)
    static let mineArmedWash = SKColor(red: 239.0 / 255.0, green: 75.0 / 255.0, blue: 71.0 / 255.0, alpha: 0.14)
    static let playerGroundRing = SKColor(red: 0.93, green: 0.96, blue: 1.0, alpha: 0.92)
    static let enemyGroundRing = SKColor(red: 1.0, green: 0.42, blue: 0.24, alpha: 0.88)
    static let telegraphStroke = SKColor(red: 0.95, green: 0.55, blue: 0.35, alpha: 0.9)
    /// D-094 gate barrier: the rail the warning lights sit on, the lights,
    /// and the drawn fallback used only if the barricade art is missing.
    static let barrierRail = SKColor(white: 0.10, alpha: 0.95)
    static let barrierLight = SKColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1)
    static let barrierSteel = SKColor(white: 0.46, alpha: 1)
    static let barrierHazard = SKColor(red: 0.92, green: 0.70, blue: 0.16, alpha: 1)

    /// D-094 faction outline colours (`ActorContrast.outlineColour`).
    static func outline(_ faction: ActorContrast.Faction) -> SKColor {
        let rgb = ActorContrast.outlineColour(faction)
        return SKColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
    }

    static func telegraphFill(progress: CGFloat, locked: Bool) -> SKColor {
        let alpha = locked ? 0.42 : 0.10 + 0.22 * progress
        return SKColor(red: 0.95, green: 0.45, blue: 0.25, alpha: alpha)
    }

    static func enemyFill(_ role: String) -> SKColor {
        switch role {
        case "algorithmicModerate": SKColor(white: 0.30, alpha: 1)
        case "improperSearchDaemon": SKColor(white: 0.42, alpha: 1)
        default: SKColor(white: 0.55, alpha: 1)
        }
    }

    static func cameraFill(_ state: CameraPresentationState) -> SKColor {
        switch state {
        case .operational: SKColor(white: 0.78, alpha: 1)
        case .damaged, .hit: SKColor(white: 0.55, alpha: 1)
        case .critical: SKColor(white: 0.38, alpha: 1)
        case .destroying, .fieldOff, .destroyed, .dormant: SKColor(white: 0.18, alpha: 1)
        }
    }
}

/// Path construction from authoritative milli-degree headings.
///
/// Authoritative headings are clockwise-positive — `Cordic.headingUnit(θ)` is
/// `(cos θ, −sin θ)` — while SpriteKit measures counter-clockwise. The sign
/// flips exactly once, here, so no call site has to remember it.
/// `ConeOrientationTests` pins the convention.
enum Geometry {
    static func radians(milliDegrees: Int) -> CGFloat {
        -CGFloat(milliDegrees) / 1000 * .pi / 180
    }

    /// An angular *width*, which has no direction and so never flips sign.
    static func spanRadians(milliDegrees: Int) -> CGFloat {
        CGFloat(milliDegrees) / 1000 * .pi / 180
    }

    static func conePath(range: Int, headingMilli: Int, fieldAngleMilli: Int) -> CGPath {
        let path = CGMutablePath()
        let half = spanRadians(milliDegrees: fieldAngleMilli) / 2
        let heading = radians(milliDegrees: headingMilli)
        path.move(to: .zero)
        path.addArc(
            center: .zero,
            radius: CGFloat(range),
            startAngle: heading - half,
            endAngle: heading + half,
            clockwise: false
        )
        path.closeSubpath()
        return path
    }

    /// A closed polygon through arena points, drawn in world coordinates.
    static func polygonPath(_ points: [VecI]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: first.x, y: first.y))
        for point in points.dropFirst() { path.addLine(to: CGPoint(x: point.x, y: point.y)) }
        path.closeSubpath()
        return path
    }

    /// A straight corridor of `width`, origin at one end.
    static func lanePath(range: Int, headingMilli: Int, width: Int) -> CGPath {
        let heading = radians(milliDegrees: headingMilli)
        let halfWidth = CGFloat(width) / 2
        let dx = cos(heading)
        let dy = sin(heading)
        // Perpendicular offset.
        let px = -dy * halfWidth
        let py = dx * halfWidth
        let endX = dx * CGFloat(range)
        let endY = dy * CGFloat(range)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: px, y: py))
        path.addLine(to: CGPoint(x: endX + px, y: endY + py))
        path.addLine(to: CGPoint(x: endX - px, y: endY - py))
        path.addLine(to: CGPoint(x: -px, y: -py))
        path.closeSubpath()
        return path
    }

    static func silhouettePath(_ silhouette: ActorSilhouette) -> CGPath {
        let path = CGMutablePath()
        let points = silhouette.contour
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: CGFloat(first.x), y: CGFloat(first.y)))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)))
        }
        path.closeSubpath()
        return path
    }
}
