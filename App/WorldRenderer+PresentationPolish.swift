import SpriteKit
import SurveillanceCore

/// Presentation-only visual cohesion, occlusion, shadow grounding, camera damage
/// state VFX, and snapshot-visible combat/extraction cues (D-135 / OD-2 / OD-3).
/// Never mutates authoritative simulation state or replay digests.
extension WorldRenderer {
    /// Compute a sprite's projected bounding rect in screen space (`WorldProjection.toScreen`)
    /// so `-45°` upright sprites are strictly axis-aligned with zero diagonal AABB bloat.
    func spriteBoundsInScreen(_ sprite: SKSpriteNode, insetX: CGFloat = 0, insetY: CGFloat = 0) -> CGRect {
        let x = -sprite.size.width * sprite.anchorPoint.x + sprite.size.width * insetX
        let y = -sprite.size.height * sprite.anchorPoint.y + sprite.size.height * insetY
        let w = sprite.size.width * (1 - 2 * insetX)
        let h = sprite.size.height * (1 - 2 * insetY)
        let p0 = WorldProjection.toScreen(root.convert(CGPoint(x: x, y: y), from: sprite))
        let p1 = WorldProjection.toScreen(root.convert(CGPoint(x: x + w, y: y), from: sprite))
        let p2 = WorldProjection.toScreen(root.convert(CGPoint(x: x, y: y + h), from: sprite))
        let p3 = WorldProjection.toScreen(root.convert(CGPoint(x: x + w, y: y + h), from: sprite))
        let minX = min(min(p0.x, p1.x), min(p2.x, p3.x))
        let maxX = max(max(p0.x, p1.x), max(p2.x, p3.x))
        let minY = min(min(p0.y, p1.y), min(p2.y, p3.y))
        let maxY = max(max(p0.y, p1.y), max(p2.y, p3.y))
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// BP-009 / D-135 OD-2: exact screen-space depth+overlap occlusion for
    /// permanent 2.5D buildings, checking the Player and all living enemies
    /// (standard enemies, elites, and the active Boss) so no combatant is
    /// concealed behind solid facades while non-occluding blocks stay solid.
    func updateBuildingOcclusion(_ snap: PresentationSnapshot) {
        guard is25DProjected, !buildingSprites.isEmpty else { return }
        let fadeAlpha = CGFloat(visualLanguage?.readability?.buildingOcclusionAlpha ?? 0.35)
        let actorBaseZ = layers[.actors]?.zPosition ?? CGFloat(Layer.actors.rawValue)
        let solidsBaseZ = layers[.solids]?.zPosition ?? CGFloat(Layer.solids.rawValue)

        var targets: [(bounds: CGRect, depth: CGFloat)] = []
        if let playerSprite = nodes[.actors]?["sprite-player"] as? SKSpriteNode {
            targets.append((
                spriteBoundsInScreen(playerSprite, insetX: 0.20, insetY: 0.16),
                actorBaseZ + playerSprite.zPosition
            ))
        }
        for enemy in snap.enemies {
            if let enemySprite = nodes[.actors]?["sprite-enemy-\(enemy.id.raw)"] as? SKSpriteNode {
                targets.append((
                    spriteBoundsInScreen(enemySprite, insetX: 0.20, insetY: 0.16),
                    actorBaseZ + enemySprite.zPosition
                ))
            }
        }
        guard !targets.isEmpty else {
            for (id, entry) in buildingSprites {
                if abs(entry.sprite.alpha - 1.0) > 0.01 {
                    entry.sprite.alpha = 1.0
                }
                if let foundation = layers[.solids]?.childNode(withName: "solid-footprint-\(id)"),
                   abs(foundation.alpha - 1.0) > 0.01 {
                    foundation.alpha = 1.0
                }
            }
            return
        }

        for (id, entry) in buildingSprites {
            let bDepth = solidsBaseZ + entry.sprite.zPosition
            let bBounds = spriteBoundsInScreen(entry.sprite, insetX: 0.06, insetY: 0.05)
            let occluded = targets.contains { actor in
                bDepth > actor.depth && bBounds.intersects(actor.bounds)
            }
            let targetAlpha: CGFloat = occluded ? fadeAlpha : 1.0
            if abs(entry.sprite.alpha - targetAlpha) > 0.01 {
                entry.sprite.alpha = targetAlpha
            }
            // D-138 / OD-C3: soften occluded foundation node alpha while leaving
            // `foundation.fillColor` opaque for non-occluded footprint readability.
            if let foundation = layers[.solids]?.childNode(withName: "solid-footprint-\(id)") {
                let targetFoundationAlpha: CGFloat = occluded ? 0.55 : 1.0
                if abs(foundation.alpha - targetFoundationAlpha) > 0.01 {
                    foundation.alpha = targetFoundationAlpha
                }
            }
        }
    }

    /// BP-009 / D-135 OD-2: fade foreground upright street props strictly when
    /// their non-transparent core overlaps the Player or any living enemy
    /// behind them (excluding static cameras).
    func updatePropOcclusion(_ snap: PresentationSnapshot) {
#if DEBUG || SS_RENDERER_TEST_SUPPORT
        if benchmarkDisableShippingPropOcclusion { return }
#endif
        guard is25DProjected, !uprightPropSprites.isEmpty else { return }
        let fadeAlpha = CGFloat(visualLanguage?.readability?.buildingOcclusionAlpha ?? 0.35)
        let actorBaseZ = layers[.actors]?.zPosition ?? CGFloat(Layer.actors.rawValue)
        let decoBaseZ = layers[.decorations]?.zPosition ?? CGFloat(Layer.decorations.rawValue)

        var targets: [(bounds: CGRect, depth: CGFloat)] = []
        if let playerSprite = nodes[.actors]?["sprite-player"] as? SKSpriteNode {
            targets.append((
                spriteBoundsInScreen(playerSprite, insetX: 0.18, insetY: 0.14),
                actorBaseZ + playerSprite.zPosition
            ))
        }
        for enemy in snap.enemies {
            if let enemySprite = nodes[.actors]?["sprite-enemy-\(enemy.id.raw)"] as? SKSpriteNode {
                targets.append((
                    spriteBoundsInScreen(enemySprite, insetX: 0.18, insetY: 0.14),
                    actorBaseZ + enemySprite.zPosition
                ))
            }
        }
        guard !targets.isEmpty else {
            for sprite in uprightPropSprites where abs(sprite.alpha - 1.0) > 0.01 {
                sprite.alpha = 1.0
            }
            return
        }

        for sprite in uprightPropSprites {
            let propName = sprite.name ?? ""
            let isNarrowPole = propName.contains("signal_mast")
                || propName.contains("trolley_pole")
                || propName.contains("seismic_brace")
            let pDepth = decoBaseZ + sprite.zPosition
            let pBounds = spriteBoundsInScreen(sprite, insetX: isNarrowPole ? 0.32 : 0.10, insetY: 0.08)
            let occluded = targets.contains { actor in
                pDepth > actor.depth && pBounds.intersects(actor.bounds)
            }
            let targetAlpha: CGFloat = occluded ? fadeAlpha : 1.0
            if abs(sprite.alpha - targetAlpha) > 0.01 {
                sprite.alpha = targetAlpha
            }
        }
    }

    /// Unified Civic Seam upper-left -> lower-right architectural cast shadow
    /// grounding 2.5D permanent buildings and boarding platforms onto the street.
    func makeBuildingCastShadow(id: String, box: AABB, wallHeightUnits: Int) -> SKShapeNode {
        let hx = CGFloat(box.halfSize.x)
        let hy = CGFloat(box.halfSize.y)
        let reach = min(CGFloat(wallHeightUnits) * 0.44, 46.0)
        // Project shadow toward screen lower-right (+0.85 right, -0.26 down under +45°/0.5y iso).
        let sx = reach * 0.24
        let sy = -reach * 0.96
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -hx, y: -hy))
        path.addLine(to: CGPoint(x: hx, y: -hy))
        path.addLine(to: CGPoint(x: hx, y: hy))
        path.addLine(to: CGPoint(x: hx + sx, y: hy + sy))
        path.addLine(to: CGPoint(x: hx + sx, y: -hy + sy))
        path.addLine(to: CGPoint(x: -hx + sx, y: -hy + sy))
        path.closeSubpath()
        let shadow = SKShapeNode(path: path)
        shadow.name = "solid-cast-shadow-\(id)"
        shadow.position = CGPoint(x: box.center.x, y: box.center.y)
        shadow.fillColor = SKColor(red: 0.04, green: 0.06, blue: 0.09, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.zPosition = -0.15
        return shadow
    }

    /// Distinct world-space persistent damage cues on Municipal Cameras so
    /// Tier 2 (damaged), Tier 3 (critical), Tier 4 (destroyed), and Lockdown
    /// alert beacons remain unmistakable at mobile scale and in grayscale.
    func renderCameraStateFX(
        _ camera: PresentationSnapshot.CameraSprite,
        lockdown: Bool,
        reducedMotion: Bool
    ) {
        let needsFX = camera.integrity < 3 || lockdown
        guard needsFX else { return }
        let key = "camera-fx-\(camera.id.raw)-\(camera.integrity)-\(lockdown ? 1 : 0)-\(reducedMotion ? 1 : 0)"
        let fxNode = node(.actors, key) {
            let root = SKNode()
            // Offset up to the cantilevered camera dome head in upright sprite space.
            let head = SKNode()
            head.position = CGPoint(x: -4, y: 42)
            root.addChild(head)

            if lockdown && camera.integrity > 0 {
                let halo = SKShapeNode(circleOfRadius: 15)
                halo.fillColor = SKColor(red: 0.96, green: 0.24, blue: 0.18, alpha: 0.24)
                halo.strokeColor = SKColor(red: 1.0, green: 0.36, blue: 0.28, alpha: 0.82)
                halo.lineWidth = 1.4
                head.addChild(halo)
            }

            switch camera.integrity {
            case 2:
                // Tier 2 Damaged: amber warning crack ring + rising grey smoke puff.
                let ring = SKShapeNode(circleOfRadius: 11)
                ring.fillColor = SKColor(red: 0.96, green: 0.72, blue: 0.22, alpha: 0.18)
                ring.strokeColor = SKColor(red: 0.98, green: 0.78, blue: 0.28, alpha: 0.88)
                ring.lineWidth = 1.6
                head.addChild(ring)
                for (dx, dy, r, a) in [(4.0, 9.0, 4.5, 0.42), (8.0, 16.0, 3.8, 0.26)] {
                    let puff = SKShapeNode(circleOfRadius: CGFloat(r))
                    puff.fillColor = SKColor(white: 0.22, alpha: CGFloat(a))
                    puff.strokeColor = .clear
                    puff.position = CGPoint(x: dx, y: dy)
                    head.addChild(puff)
                }
            case 1:
                // Tier 3 Critical: unmistakable crimson distress strobe + jagged white-gold electric arcs + dense smoke.
                let outer = SKShapeNode(circleOfRadius: 14)
                outer.fillColor = SKColor(red: 0.96, green: 0.26, blue: 0.18, alpha: 0.28)
                outer.strokeColor = SKColor(red: 1.0, green: 0.34, blue: 0.22, alpha: 0.95)
                outer.lineWidth = 2.2
                head.addChild(outer)
                let sparkPath = CGMutablePath()
                for (dx, dy) in [(-14.0, 6.0), (14.0, 8.0), (-11.0, -10.0), (12.0, -8.0)] {
                    sparkPath.move(to: .zero)
                    sparkPath.addLine(to: CGPoint(x: dx * 0.55, y: dy * 0.45 + 3))
                    sparkPath.addLine(to: CGPoint(x: dx, y: dy))
                }
                let sparks = SKShapeNode(path: sparkPath)
                sparks.strokeColor = SKColor(red: 1.0, green: 0.93, blue: 0.62, alpha: 0.96)
                sparks.lineWidth = 1.8
                sparks.lineCap = .round
                head.addChild(sparks)
                let core = SKShapeNode(circleOfRadius: 4.5)
                core.fillColor = SKColor(red: 1.0, green: 0.96, blue: 0.80, alpha: 0.92)
                core.strokeColor = SKColor(red: 0.96, green: 0.28, blue: 0.18, alpha: 1)
                core.lineWidth = 1.4
                head.addChild(core)
                for (dx, dy, r, a) in [(3.0, 11.0, 6.0, 0.52), (9.0, 20.0, 5.2, 0.36), (14.0, 29.0, 4.0, 0.20)] {
                    let puff = SKShapeNode(circleOfRadius: CGFloat(r))
                    puff.fillColor = SKColor(white: 0.16, alpha: CGFloat(a))
                    puff.strokeColor = .clear
                    puff.position = CGPoint(x: dx, y: dy)
                    head.addChild(puff)
                }
            case 0:
                // Tier 4 Destroyed: quiet charred smoke column drifting above the sheared mast.
                for (dx, dy, r, a) in [(2.0, 8.0, 5.5, 0.44), (7.0, 17.0, 4.8, 0.30), (12.0, 26.0, 3.8, 0.16)] {
                    let puff = SKShapeNode(circleOfRadius: CGFloat(r))
                    puff.fillColor = SKColor(white: 0.18, alpha: CGFloat(a))
                    puff.strokeColor = .clear
                    puff.position = CGPoint(x: dx, y: dy)
                    head.addChild(puff)
                }
            default:
                break
            }
            return root
        }
        fxNode.position = CGPoint(x: camera.x, y: camera.y)
        fxNode.zRotation = is25DProjected ? -WorldProjection.groundRotationRadians : 0
        fxNode.yScale = is25DProjected ? 2.0 : 1.0
        fxNode.zPosition = is25DProjected
            ? WorldProjection.depthOffset(worldX: CGFloat(camera.x), worldY: CGFloat(camera.y)) + 0.002
            : 2.2
    }

    /// Snapshot-driven Player combat hurt-flash & extraction scan cues so hit
    /// feedback and extraction readiness read unmistakably in both live 60 fps
    /// play and paused deterministic Release captures.
    func renderPlayerCombatStateCues(_ snap: PresentationSnapshot, at position: CGPoint) {
        let playerSprite = nodes[.actors]?["sprite-player"] as? SKSpriteNode
        let isHurt = snap.playerReactionClipId == "player_hurt"
        let isExtracting = snap.playerClipId == "player_extraction"

        if let playerSprite {
            if isHurt {
                playerSprite.color = SKColor(red: 1.0, green: 0.24, blue: 0.18, alpha: 1)
                playerSprite.colorBlendFactor = 0.40
            } else {
                playerSprite.colorBlendFactor = 0.0
            }
        }

        if isHurt {
            let burst = node(.markers, "player-hurt-burst") {
                let root = SKNode()
                let keyline = SKShapeNode(circleOfRadius: 23)
                keyline.fillColor = SKColor(red: 0.96, green: 0.24, blue: 0.18, alpha: 0.18)
                keyline.strokeColor = SKColor(white: 0.05, alpha: 0.88)
                keyline.lineWidth = 6.0
                root.addChild(keyline)

                let ring = SKShapeNode(circleOfRadius: 23)
                ring.fillColor = .clear
                ring.strokeColor = SKColor(red: 1.0, green: 0.34, blue: 0.24, alpha: 0.96)
                ring.lineWidth = 3.2
                root.addChild(ring)

                let rays = CGMutablePath()
                for index in 0..<8 {
                    let angle = CGFloat(index) * .pi / 4 + 0.2
                    rays.move(to: CGPoint(x: cos(angle) * 20, y: sin(angle) * 20))
                    rays.addLine(to: CGPoint(x: cos(angle) * 32, y: sin(angle) * 32))
                }
                let sparks = SKShapeNode(path: rays)
                sparks.strokeColor = SKColor(red: 1.0, green: 0.94, blue: 0.72, alpha: 0.95)
                sparks.lineWidth = 2.0
                sparks.lineCap = .round
                root.addChild(sparks)
                return root
            }
            burst.position = position
        }

        if isExtracting {
            let scan = node(.markers, "player-extraction-pulse") {
                let root = SKNode()
                let outer = SKShapeNode(circleOfRadius: 26)
                outer.fillColor = SKColor(red: 0.28, green: 0.88, blue: 0.68, alpha: 0.14)
                outer.strokeColor = SKColor(red: 0.42, green: 0.94, blue: 0.76, alpha: 0.92)
                outer.lineWidth = 2.4
                root.addChild(outer)

                let inner = SKShapeNode(circleOfRadius: 17)
                inner.fillColor = .clear
                inner.strokeColor = SKColor(white: 0.98, alpha: 0.85)
                inner.lineWidth = 1.3
                root.addChild(inner)
                return root
            }
            scan.position = position
        }
    }

    /// Subtle perimeter curb tint shift during Lockdown so the arena boundary
    /// reinforces the elevated city-wide alert state.
    func updateLockdownPerimeterCue(_ snap: PresentationSnapshot) {
        guard let curb = layers[.ground]?.childNode(withName: "arena-perimeter-curb") as? SKShapeNode else { return }
        curb.strokeColor = snap.detection == .lockdown
            ? SKColor(red: 0.94, green: 0.30, blue: 0.24, alpha: 0.85)
            : SKColor(red: 0.64, green: 0.63, blue: 0.60, alpha: 0.78)
    }

    /// D-138 / OD-C3: hide world-space camera damage badges (`camera-damage-*`)
    /// when their projected position lands inside the top-left HUD Integrity/Exposure
    /// bar safe rect so distant/edge camera pills never graze the HUD meter.
    func suppressCameraDamageBadgesUnderTopLeftHUD(cameraNode: SKCameraNode, viewportSize: CGSize) {
        guard let actorLayer = layers[.actors], let actorNodes = nodes[.actors],
              viewportSize.width > 0, viewportSize.height > 0 else { return }
        let halfW = viewportSize.width / 2
        let halfH = viewportSize.height / 2
        let hudMaxX = -halfW + 224
        let hudMinY = halfH - 52
        for (key, marker) in actorNodes where key.hasPrefix("camera-damage-") {
            let ptInCamera = cameraNode.convert(marker.position, from: actorLayer)
            marker.isHidden = ptInCamera.x <= hudMaxX && ptInCamera.y >= hudMinY
        }
    }
}
