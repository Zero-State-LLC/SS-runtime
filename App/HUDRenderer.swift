import SpriteKit
import SurveillanceCore

/// Draws the `hud-tutorial-001` HUD at its authored anchors.
///
/// Every element is placed through `HUDProjector`, so the reference canvas is
/// scaled and centred inside the safe rectangle exactly as the contract
/// specifies rather than drawn at raw reference coordinates. Nodes are keyed
/// and reused; nothing is rebuilt per frame.
///
/// No gameplay state depends on points, scale, safe area, or handedness.
@MainActor
final class HUDRenderer {
    /// Font sizes and stroke widths here are authored in scene units at the
    /// pre-D-094 896-unit framing. D-094 shows 704 units across the same
    /// screen, which would draw them 27% larger; scaling by the framing
    /// ratio keeps the HUD the size it was on screen while the world zooms.
    static let framingScale = CGFloat(PresentationCamera.visibleWidth) / 896

    let root = SKNode()
    private var nodes: [String: SKNode] = [:]
    private var seen: Set<String> = []
    private var projector: HUDProjector?
    private var handedness: Handedness = .right
    private var hudScale: HUDScaleSetting = .standard

    /// Cached so touch handling and drawing agree on one geometry.
    private(set) var controlLayout: ControlLayout?

    private var lastExposurePatternKey: String?
    private var lastExposureNotchHeight: CGFloat?
    private var lastTamperFloorHeight: CGFloat?
    /// D-134 / V1 accepted compact upper-HUD band constants (CODE-V1 finding #1).
    enum CompactUpgradeBand {
        static let referenceY: Double = 2
        static let referenceHeight: Double = 18
        static let pauseClearancePoints: Double = 12
    }

    private struct ExtractionRingKey: Equatable {
        var radiusTenths: Int
        var remaining: Int
    }
    private var lastExtractionRingKey: ExtractionRingKey?
    private struct UpgradeBadgeIconKey: Equatable {
        var upgrade: UpgradeID
        var widthTenths: Int
        var heightTenths: Int
    }
    private var lastUpgradeBadgeIconKey: UpgradeBadgeIconKey?
    private var lastPauseIconPaused: Bool?
    private var fittedTerminalMedalsValue: String?

    func configure(projector: HUDProjector, handedness: Handedness, hudScale: HUDScaleSetting) {
        self.projector = projector
        self.handedness = handedness
        self.hudScale = hudScale
        controlLayout = ControlLayout.make(projector: projector, handedness: handedness)
        // Geometry changed: drop every node so nothing keeps a stale size.
        root.removeAllChildren()
        nodes = [:]
        lastExposurePatternKey = nil
        lastExposureNotchHeight = nil
        lastTamperFloorHeight = nil
        lastExtractionRingKey = nil
        lastUpgradeBadgeIconKey = nil
        lastPauseIconPaused = nil
        fittedTerminalMedalsValue = nil
    }

    func reset() {
        root.removeAllChildren()
        nodes = [:]
        lastExposurePatternKey = nil
        lastExposureNotchHeight = nil
        lastTamperFloorHeight = nil
        lastExtractionRingKey = nil
        lastUpgradeBadgeIconKey = nil
        lastPauseIconPaused = nil
        fittedTerminalMedalsValue = nil
    }

    // MARK: - Node reuse

    private func node<T: SKNode>(_ key: String, make: () -> T) -> T {
        seen.insert(key)
        if let existing = nodes[key] as? T { return existing }
        let created = make()
        if created.userData == nil { created.userData = NSMutableDictionary() }
        created.userData?["hudElementKey"] = key
        nodes[key] = created
        root.addChild(created)
        return created
    }

    private func sweep() {
        for (key, node) in nodes where !seen.contains(key) {
            node.removeFromParent()
            nodes.removeValue(forKey: key)
        }
    }

    // MARK: - Frame

    func render(_ snap: PresentationSnapshot, cameraHUD: CameraHUDProjection, paused: Bool) {
        guard let projector else { return }
        seen.removeAll(keepingCapacity: true)

        // When a run reaches a terminal outcome (RUN COMPLETE / PLAYER DOWN),
        // suppress live gameplay HUD chrome cleanly behind the modal so
        // captions, meters, boss bars, and touch controls never slice through
        // the summary card.
        if snap.outcome.isTerminal {
            drawTerminal(snap, projector)
            sweep()
            return
        }

        drawIntegrity(snap, projector)
        drawExposure(snap, projector)
        drawDetection(snap, projector)
        drawObjectives(snap, projector)
        drawBoss(snap, projector)
        drawExtraction(snap, projector)
        drawUpgradeBadge(snap, projector)
        drawTutorial(snap, projector)
        drawCameraNotches(snap, cameraHUD, projector)
        drawReinforcements(projector)
        drawQuietApproach(projector)
        drawAwarenessHint(projector)
        drawCaptions(projector)
        drawControls(snap, projector, paused: paused)

        sweep()
    }

    // MARK: - Elements

    private func rect(_ element: HUDElement, _ projector: HUDProjector) -> HUDRect {
        let reference = element.topLeftReferenceRect(handedness: handedness)
        if element == .upgradeBadge {
            // Accepted V1 presentation reflow, not a bundled-contract change.
            // Keep the glyph's size and badge width, but reserve a shallow
            // upper-HUD band above the meters instead of covering world cues.
            let compact = projector.mapped(
                HUDRect(
                    x: reference.x,
                    y: CompactUpgradeBand.referenceY,
                    width: reference.width,
                    height: CompactUpgradeBand.referenceHeight
                ),
                hudScale: hudScale, informational: true
            )
            let pause = projector.mappedControl(HUDElement.pause.topLeftReferenceRect(handedness: handedness))
            let clampedX = max(0, min(compact.x, pause.x - compact.width - CompactUpgradeBand.pauseClearancePoints))
            return HUDRect(x: clampedX, y: compact.y, width: compact.width, height: compact.height)
        }
        if element == .bossIntegrity {
            // OD-2 presentation reflow: keep the boss integrity bar in a compact
            // bottom-center strip centered strictly between stick and dodge controls
            // so it never obscures the Algorithmic Moderate, upper-arena telegraphs,
            // or thumb controls across any supported viewport, inset, or HUD scale.
            let compact = projector.mapped(
                HUDRect(x: 322, y: 364, width: 200, height: 10),
                hudScale: hudScale, informational: true
            )
            let stick = projector.mappedControl(HUDElement.stick.topLeftReferenceRect(handedness: handedness))
            let dodge = projector.mappedControl(HUDElement.dodge.topLeftReferenceRect(handedness: handedness))
            let leftControl = stick.x < dodge.x ? stick : dodge
            let rightControl = stick.x < dodge.x ? dodge : stick
            let corridorMinX = max(12, leftControl.x + leftControl.width + 12)
            let corridorMaxX = min(projector.safeWidth - 12, rightControl.x - 12)
            let corridorWidth = max(120, corridorMaxX - corridorMinX)
            let clampedWidth = min(compact.width, max(100, corridorWidth - 20))
            let centeredX = corridorMinX + (corridorWidth - clampedWidth) / 2
            let clampedY = max(0, min(compact.y, projector.safeHeight - compact.height - 6))
            return HUDRect(x: centeredX, y: clampedY, width: clampedWidth, height: compact.height)
        }
        return element.isControl
            ? projector.mappedControl(reference)
            : projector.mapped(reference, hudScale: hudScale, informational: true)
    }

    /// A framed meter with a recessed dark track and proportional fill that drains from the right.
    private func meter(
        key: String,
        element: HUDElement,
        projector: HUDProjector,
        ratio: CGFloat,
        fillColour: SKColor,
        assetId: String
    ) -> HUDRect {
        let mapped = rect(element, projector)
        let centre = projector.sceneCentre(of: mapped)
        let width = projector.sceneLength(points: mapped.width)
        let height = projector.sceneLength(points: mapped.height)

        let track = node("\(key)-track") { () -> SKSpriteNode in
            let sprite = SKSpriteNode(color: HUDPalette.meterTrack, size: CGSize(width: width, height: height))
            sprite.zPosition = -0.15
            return sprite
        }
        track.size = CGSize(width: width, height: height)
        track.position = centre

        let frame = node("\(key)-frame") { () -> SKShapeNode in
            let shape = SKShapeNode(rectOf: CGSize(width: width, height: height))
            shape.name = assetId
            shape.fillColor = .clear
            shape.strokeColor = HUDPalette.frame
            shape.lineWidth = 1.2 * Self.framingScale
            shape.zPosition = 0.25
            return shape
        }
        frame.position = centre

        let clamped = max(0, min(1, ratio))
        let fillWidth = max(0, (width - 2 * Self.framingScale) * clamped)
        let fill = node("\(key)-fill") { () -> SKSpriteNode in
            let sprite = SKSpriteNode(color: fillColour, size: .zero)
            sprite.anchorPoint = CGPoint(x: 0, y: 0.5)
            sprite.zPosition = 0.0
            return sprite
        }
        fill.color = fillColour
        fill.size = CGSize(width: fillWidth, height: max(0, height - 2 * Self.framingScale))
        fill.isHidden = fillWidth <= 0
        fill.position = CGPoint(x: centre.x - width / 2 + Self.framingScale, y: centre.y)
        return mapped
    }

    private func drawIntegrity(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        let ratio = CGFloat(snap.playerIntegrity) / CGFloat(max(1, snap.playerMaxIntegrity))
        let isCritical = snap.playerIntegrity * 4 <= snap.playerMaxIntegrity
        let isCaution = !isCritical && snap.playerIntegrity * 2 <= snap.playerMaxIntegrity
        let fillColour = isCritical
            ? HUDPalette.critical
            : (isCaution ? HUDPalette.caution : HUDPalette.integrity)
        let mapped = meter(
            key: "integrity",
            element: .playerIntegrity,
            projector: projector,
            ratio: ratio,
            fillColour: fillColour,
            assetId: RuntimeAssetRegistry.HUD.integrityFrame
        )
        label(
            key: "integrity-value",
            text: "\(snap.playerIntegrity)",
            at: projector.sceneCentre(of: mapped),
            size: 9,
            colour: (!isCritical && ratio > 0.55) ? HUDPalette.darkText : HUDPalette.text
        )
        nodes["integrity-value"]?.zPosition = 0.35
    }

    /// hud-tutorial-001: 0–1000 projection with notches at 200, 450, 700, 1000.
    private func drawExposure(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        let carrier = DetectionPresentation.carrier(for: snap.detection)
        let mapped = meter(
            key: "exposure",
            element: .exposureBar,
            projector: projector,
            ratio: CGFloat(snap.exposure) / 1000,
            fillColour: HUDPalette.exposure(for: snap.detection),
            assetId: RuntimeAssetRegistry.HUD.exposureBar
        )
        let centre = projector.sceneCentre(of: mapped)
        let width = projector.sceneLength(points: mapped.width)
        let height = projector.sceneLength(points: mapped.height)

        let rebuildNotches = lastExposureNotchHeight != height
        for threshold in [200, 450, 700, 1000] {
            let notch = node("exposure-notch-\(threshold)") { () -> SKShapeNode in
                let shape = SKShapeNode()
                shape.strokeColor = HUDPalette.frame
                shape.lineWidth = 1 * Self.framingScale
                shape.zPosition = 0.20
                return shape
            }
            if rebuildNotches || notch.path == nil {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: 0, y: -height / 2))
                path.addLine(to: CGPoint(x: 0, y: height / 2))
                notch.path = path
            }
            notch.position = CGPoint(
                x: centre.x - width / 2 + width * CGFloat(threshold) / 1000,
                y: centre.y
            )
        }
        lastExposureNotchHeight = height
        // D-110 Tamper floor: heavier than the threshold notches, with an
        // upward cap under the bar, so it reads by weight and shape.
        if let floor = HUDLayout.tamperFloor(camerasDestroyed: snap.camerasDestroyed) {
            let x = centre.x - width / 2 + width * CGFloat(floor) / 1000
            let marker = node("exposure-floor") { () -> SKShapeNode in
                let shape = SKShapeNode()
                shape.strokeColor = HUDPalette.text
                shape.lineWidth = 3 * Self.framingScale
                shape.zPosition = 0.30
                return shape
            }
            let cap = node("exposure-floor-cap") { () -> SKShapeNode in
                let shape = SKShapeNode()
                shape.fillColor = HUDPalette.text
                shape.strokeColor = .clear
                shape.zPosition = 0.30
                return shape
            }
            if lastTamperFloorHeight != height || marker.path == nil || cap.path == nil {
                let line = CGMutablePath()
                line.move(to: CGPoint(x: 0, y: -height / 2 - 2 * Self.framingScale))
                line.addLine(to: CGPoint(x: 0, y: height / 2 + 2 * Self.framingScale))
                marker.path = line
                let size = 5 * Self.framingScale
                let triangle = CGMutablePath()
                triangle.move(to: CGPoint(x: 0, y: 0))
                triangle.addLine(to: CGPoint(x: -size, y: -size))
                triangle.addLine(to: CGPoint(x: size, y: -size))
                triangle.closeSubpath()
                cap.path = triangle
                lastTamperFloorHeight = height
            }
            marker.position = CGPoint(x: x, y: centre.y)
            cap.position = CGPoint(x: x, y: centre.y - height / 2 - 2 * Self.framingScale)
        }
        // UI-008 non-colour carrier: the bar's fill *pattern* distinguishes the
        // state without relying on hue, so grayscale and colour-vision review
        // plates still read. Drawn inside the bar rather than labelled beside
        // it, which would collide with the Detection label at y = 54.
        let marks = node("exposure-pattern") { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.fillColor = .clear
            shape.zPosition = 0.15
            return shape
        }
        let patternKey = "\(carrier.barPattern)|\(Int((width * 100).rounded()))|\(Int((height * 100).rounded()))"
        if marks.path == nil || lastExposurePatternKey != patternKey {
            marks.path = Self.barPattern(
                carrier.barPattern,
                width: width,
                height: height - 4
            )
            lastExposurePatternKey = patternKey
        }
        marks.position = CGPoint(x: centre.x - width / 2, y: centre.y)
        marks.strokeColor = HUDPalette.patternInk
        marks.lineWidth = 1 * Self.framingScale
    }

    /// hud-tutorial-001 §Exposure presentation bar patterns.
    private static func barPattern(_ pattern: String, width: CGFloat, height: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let half = height / 2
        let step: CGFloat
        switch pattern {
        case "slackDotted": step = 16
        case "diagonalFill": step = 10
        case "crossFill": step = 12
        case "denseChevron": step = 6
        default: step = 8
        }
        var x: CGFloat = step / 2
        while x < width {
            switch pattern {
            case "slackDotted":
                path.move(to: CGPoint(x: x, y: -1))
                path.addLine(to: CGPoint(x: x, y: 1))
            case "diagonalFill":
                path.move(to: CGPoint(x: x, y: -half))
                path.addLine(to: CGPoint(x: x + half, y: half))
            case "crossFill":
                path.move(to: CGPoint(x: x, y: -half))
                path.addLine(to: CGPoint(x: x + half, y: half))
                path.move(to: CGPoint(x: x + half, y: -half))
                path.addLine(to: CGPoint(x: x, y: half))
            case "denseChevron":
                path.move(to: CGPoint(x: x, y: -half))
                path.addLine(to: CGPoint(x: x + step / 2, y: 0))
                path.addLine(to: CGPoint(x: x, y: half))
            default:
                path.addRect(CGRect(x: x, y: -half, width: step / 2, height: height))
            }
            x += step
        }
        return path
    }

    private func drawDetection(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        let mapped = rect(.detectionLabel, projector)
        let centre = projector.sceneCentre(of: mapped)
        let carrier = DetectionPresentation.carrier(for: snap.detection)
        let isLockdown = snap.detection == .lockdown
        let colour = isLockdown ? HUDPalette.critical : HUDPalette.text
        let iconLead = 6.5 * Self.framingScale
        label(
            key: "detection",
            text: snap.detection.rawValue.uppercased(),
            at: CGPoint(x: centre.x + iconLead, y: centre.y),
            size: 10,
            colour: colour
        )
        if let lbl = nodes["detection"] as? SKLabelNode {
            lbl.zPosition = 0.35
            let frame = lbl.calculateAccumulatedFrame()
            drawDetectionIcon(
                key: "detection-icon",
                iconShape: carrier.iconShape,
                at: CGPoint(x: frame.minX - 7.5 * Self.framingScale, y: centre.y),
                colour: colour
            )
            drawTextPill(
                key: "detection-pill",
                around: lbl,
                padX: 7 * Self.framingScale,
                padY: 3 * Self.framingScale,
                stroke: isLockdown ? HUDPalette.critical.withAlphaComponent(0.85) : HUDPalette.pillStroke,
                extraLeft: 14 * Self.framingScale
            )
        }
    }

    /// Distinct non-colour vector silhouette per detection state (UI-008).
    private func drawDetectionIcon(key: String, iconShape: String, at position: CGPoint, colour: SKColor) {
        let s = Self.framingScale
        let icon = node(key) { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.zPosition = 0.35
            shape.lineCap = .round
            shape.lineJoin = .round
            return shape
        }
        let path = CGMutablePath()
        switch iconShape {
        case "openEye":
            path.move(to: CGPoint(x: -5.2 * s, y: 0))
            path.addQuadCurve(to: CGPoint(x: 5.2 * s, y: 0), control: CGPoint(x: 0, y: 4.8 * s))
            path.addQuadCurve(to: CGPoint(x: -5.2 * s, y: 0), control: CGPoint(x: 0, y: -4.8 * s))
            path.addEllipse(in: CGRect(x: -1.8 * s, y: -1.8 * s, width: 3.6 * s, height: 3.6 * s))
        case "halfEye":
            path.move(to: CGPoint(x: -5.2 * s, y: 0))
            path.addQuadCurve(to: CGPoint(x: 5.2 * s, y: 0), control: CGPoint(x: 0, y: 4.6 * s))
            path.addQuadCurve(to: CGPoint(x: -5.2 * s, y: 0), control: CGPoint(x: 0, y: -4.6 * s))
            path.move(to: CGPoint(x: -3.2 * s, y: 0))
            path.addLine(to: CGPoint(x: 3.2 * s, y: 0))
        case "bracketEye":
            // Viewfinder brackets + center iris
            path.move(to: CGPoint(x: -2.2 * s, y: 4.0 * s))
            path.addLine(to: CGPoint(x: -4.8 * s, y: 4.0 * s))
            path.addLine(to: CGPoint(x: -4.8 * s, y: -4.0 * s))
            path.addLine(to: CGPoint(x: -2.2 * s, y: -4.0 * s))
            path.move(to: CGPoint(x: 2.2 * s, y: 4.0 * s))
            path.addLine(to: CGPoint(x: 4.8 * s, y: 4.0 * s))
            path.addLine(to: CGPoint(x: 4.8 * s, y: -4.0 * s))
            path.addLine(to: CGPoint(x: 2.2 * s, y: -4.0 * s))
            path.addEllipse(in: CGRect(x: -1.8 * s, y: -1.8 * s, width: 3.6 * s, height: 3.6 * s))
        case "boxedEye":
            // Tactical target box + crosshair
            path.addRect(CGRect(x: -4.6 * s, y: -4.0 * s, width: 9.2 * s, height: 8.0 * s))
            path.move(to: CGPoint(x: -2.6 * s, y: 0))
            path.addLine(to: CGPoint(x: 2.6 * s, y: 0))
            path.move(to: CGPoint(x: 0, y: -2.4 * s))
            path.addLine(to: CGPoint(x: 0, y: 2.4 * s))
        case "sealedEye":
            // Lockdown sealed frame + bold X
            path.addRect(CGRect(x: -4.6 * s, y: -4.2 * s, width: 9.2 * s, height: 8.4 * s))
            path.move(to: CGPoint(x: -3.0 * s, y: -2.8 * s))
            path.addLine(to: CGPoint(x: 3.0 * s, y: 2.8 * s))
            path.move(to: CGPoint(x: 3.0 * s, y: -2.8 * s))
            path.addLine(to: CGPoint(x: -3.0 * s, y: 2.8 * s))
        default:
            path.addEllipse(in: CGRect(x: -3.5 * s, y: -3.5 * s, width: 7.0 * s, height: 7.0 * s))
        }
        icon.path = path
        icon.fillColor = .clear
        icon.strokeColor = colour
        icon.lineWidth = 1.3 * s
        icon.position = position
    }

    private func drawObjectives(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        // D-098: an encounter label appears when its encounter activates.
        if let objectiveCopy {
            let mapped = rect(.combatObjective, projector)
            let centre = projector.sceneCentre(of: mapped)
            let leftX = centre.x - projector.sceneLength(points: mapped.width) / 2
            label(
                key: "combat-objective",
                text: objectiveCopy,
                at: centre,
                size: 10,
                colour: HUDPalette.text,
                alignment: .left,
                leftEdge: leftX
            )
            if let lbl = nodes["combat-objective"] as? SKLabelNode {
                lbl.zPosition = 0.35
                drawTextPill(
                    key: "combat-objective-pill",
                    around: lbl,
                    padX: 6 * Self.framingScale,
                    padY: 3 * Self.framingScale,
                    stroke: HUDPalette.pillStroke
                )
            }
        }
        // Camera counter stays hidden until first Camera damage.
        if snap.cameraObjectiveVisible || pinCameraCounter {
            let mapped = rect(.cameraObjective, projector)
            let centre = projector.sceneCentre(of: mapped)
            let leftX = centre.x - projector.sceneLength(points: mapped.width) / 2
            label(
                key: "camera-objective",
                text: snap.cameraObjectiveCopy,
                at: centre,
                size: 9,
                colour: snap.networkBlackout ? HUDPalette.accolade : HUDPalette.text,
                alignment: .left,
                leftEdge: leftX
            )
            if let lbl = nodes["camera-objective"] as? SKLabelNode {
                lbl.zPosition = 0.35
                drawTextPill(
                    key: "camera-objective-pill",
                    around: lbl,
                    padX: 6 * Self.framingScale,
                    padY: 2.5 * Self.framingScale,
                    stroke: snap.networkBlackout ? HUDPalette.accolade.withAlphaComponent(0.75) : HUDPalette.pillStroke
                )
            }
        }
    }

    private func drawBoss(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        guard let boss = snap.boss else { return }
        let mapped = rect(.bossIntegrity, projector)
        let centre = projector.sceneCentre(of: mapped)
        let width = projector.sceneLength(points: mapped.width)
        let height = projector.sceneLength(points: mapped.height)
        let padX = projector.sceneLength(points: 8)
        let labelRise = projector.sceneLength(points: 11)
        let backdropSize = CGSize(width: width + padX * 2, height: height + labelRise + projector.sceneLength(points: 6))
        let backdrop = node("boss-backdrop") { () -> SKShapeNode in
            let shape = SKShapeNode(rectOf: backdropSize, cornerRadius: 4 * Self.framingScale)
            shape.fillColor = HUDPalette.pillFill
            shape.strokeColor = HUDPalette.boss.withAlphaComponent(0.65)
            shape.lineWidth = 1.2 * Self.framingScale
            shape.zPosition = -0.25
            return shape
        }
        backdrop.position = CGPoint(x: centre.x, y: centre.y + labelRise * 0.42)
        _ = meter(
            key: "boss",
            element: .bossIntegrity,
            projector: projector,
            ratio: boss.maxIntegrity > 0
                ? CGFloat(boss.integrity) / CGFloat(boss.maxIntegrity)
                : 0,
            fillColour: boss.inTransition ? HUDPalette.caution : HUDPalette.boss,
            assetId: RuntimeAssetRegistry.HUD.bossBar
        )
        label(
            key: "boss-phase",
            text: phaseCopy(boss.phase),
            at: CGPoint(x: centre.x, y: centre.y + height * 0.5 + projector.sceneLength(points: 6)),
            size: 7,
            colour: HUDPalette.text
        )
        nodes["boss-phase"]?.zPosition = 0.35
    }

    private func phaseCopy(_ phase: BossPhase) -> String {
        switch phase {
        case .publicSafety: "PUBLIC SAFETY"
        case .civilLiberties: "CIVIL LIBERTIES"
        case .temporarySafeguard: "TEMPORARY SAFEGUARD"
        case .independentReview: "INDEPENDENT REVIEW"
        }
    }

    /// Countdown only while armed; locked contact shows the prerequisite.
    private func drawExtraction(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        let mapped = rect(.extractionCountdown, projector)
        let centre = projector.sceneCentre(of: mapped)
        guard snap.extractionArmed else { return }

        let radius = projector.sceneLength(points: mapped.height) / 2
        let disc = node("extraction-disc") { () -> SKShapeNode in
            let shape = SKShapeNode(circleOfRadius: radius + 4 * Self.framingScale)
            shape.fillColor = HUDPalette.pillFill
            shape.strokeColor = HUDPalette.accolade.withAlphaComponent(0.45)
            shape.lineWidth = 1.2 * Self.framingScale
            shape.zPosition = -0.2
            return shape
        }
        disc.position = centre

        let ring = node("extraction-ring") { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.name = RuntimeAssetRegistry.HUD.extractionRing
            shape.fillColor = .clear
            shape.strokeColor = HUDPalette.accolade
            shape.lineWidth = 3.5 * Self.framingScale
            shape.zPosition = 0.1
            return shape
        }
        // The ring uses exact tick progress; the number uses ceil(ticks / 60).
        let ringKey = ExtractionRingKey(
            radiusTenths: Int((radius * 10).rounded()),
            remaining: snap.extractionRemaining
        )
        if lastExtractionRingKey != ringKey || ring.path == nil {
            let total = max(1, CGFloat(300))
            let progress = max(0, min(1, CGFloat(snap.extractionRemaining) / total))
            let path = CGMutablePath()
            path.addArc(
                center: .zero,
                radius: radius,
                startAngle: .pi / 2,
                endAngle: .pi / 2 - 2 * .pi * progress,
                clockwise: true
            )
            ring.path = path
            lastExtractionRingKey = ringKey
        }
        ring.position = centre

        label(
            key: "extraction-seconds",
            text: "\(snap.extractionSeconds)",
            at: centre,
            size: 18,
            colour: HUDPalette.text
        )
        nodes["extraction-seconds"]?.zPosition = 0.35
    }

    private func drawUpgradeBadge(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        guard let upgrade = snap.upgrade else { return }
        let mapped = rect(.upgradeBadge, projector)
        let centre = projector.sceneCentre(of: mapped)
        let size = CGSize(width: projector.sceneLength(points: mapped.width),
                          height: projector.sceneLength(points: mapped.height))

        let badge = node("upgrade-badge") { () -> SKShapeNode in
            let shape = SKShapeNode(rectOf: size, cornerRadius: size.height / 4)
            shape.name = RuntimeAssetRegistry.HUD.upgradeBadge(for: upgrade)
            shape.fillColor = HUDPalette.pillFill
            shape.strokeColor = HUDPalette.accolade.withAlphaComponent(0.85)
            shape.lineWidth = 1.4 * Self.framingScale
            shape.zPosition = -0.1
            return shape
        }
        badge.position = centre
        let card = UpgradePresentation.card(for: upgrade)
        badge.accessibilityLabel = card.voiceOverLabel
        let iconKey = UpgradeBadgeIconKey(
            upgrade: upgrade,
            widthTenths: Int((size.width * 10).rounded()),
            heightTenths: Int((size.height * 10).rounded())
        )
        if lastUpgradeBadgeIconKey != iconKey || badge.childNode(withName: "upgrade-badge-vector-icon") == nil {
            badge.childNode(withName: "upgrade-badge-vector-icon")?.removeFromParent()
            badge.addChild(makeUpgradeVectorIcon(upgrade, badgeSize: size))
            lastUpgradeBadgeIconKey = iconKey
        }
        label(
            key: "upgrade-badge-glyph",
            text: upgradeGlyph(upgrade),
            at: centre,
            size: 14,
            colour: HUDPalette.accolade.withAlphaComponent(0.001)
        )
        nodes["upgrade-badge-glyph"]?.zPosition = 0.35
    }

    /// D-138 / OD-C3: crisp geometric vector icon rendered inside the upgrade badge
    /// strictly within the pill bounds so accessibility & placement contracts stay intact.
    private func makeUpgradeVectorIcon(_ upgrade: UpgradeID, badgeSize: CGSize) -> SKNode {
        let iconRoot = SKNode()
        iconRoot.name = "upgrade-badge-vector-icon"
        iconRoot.zPosition = 0.25
        let r = min(badgeSize.width, badgeSize.height) * 0.28
        let strokeW = max(1.2, 1.5 * Self.framingScale)
        let primary = CGMutablePath()
        switch upgrade {
        case .ricochetPulse:
            // Angled bounce trajectory + arrowhead + top impact diamond.
            primary.move(to: CGPoint(x: -r, y: -r * 0.52))
            primary.addLine(to: CGPoint(x: 0, y: r * 0.62))
            primary.addLine(to: CGPoint(x: r, y: -r * 0.52))
            primary.move(to: CGPoint(x: r * 0.42, y: -r * 0.46))
            primary.addLine(to: CGPoint(x: r, y: -r * 0.52))
            primary.addLine(to: CGPoint(x: r * 0.88, y: r * 0.06))
        case .signalJammer:
            // Two broadcast arcs crossed by a diagonal jammer bar.
            let outerStart: CGFloat = .pi * 0.20
            primary.addArc(center: CGPoint(x: 0, y: -r * 0.35), radius: r * 0.52,
                           startAngle: .pi * 0.22, endAngle: .pi * 0.78, clockwise: false)
            primary.move(to: CGPoint(x: cos(outerStart) * r * 0.92, y: -r * 0.35 + sin(outerStart) * r * 0.92))
            primary.addArc(center: CGPoint(x: 0, y: -r * 0.35), radius: r * 0.92,
                           startAngle: outerStart, endAngle: .pi * 0.80, clockwise: false)
            primary.move(to: CGPoint(x: -r * 0.75, y: -r * 0.62))
            primary.addLine(to: CGPoint(x: r * 0.75, y: r * 0.62))
        case .ghostStep:
            // Twin offset forward phase chevrons.
            primary.move(to: CGPoint(x: -r * 0.72, y: -r * 0.58))
            primary.addLine(to: CGPoint(x: -r * 0.08, y: 0))
            primary.addLine(to: CGPoint(x: -r * 0.72, y: r * 0.58))
            primary.move(to: CGPoint(x: r * 0.06, y: -r * 0.58))
            primary.addLine(to: CGPoint(x: r * 0.74, y: 0))
            primary.addLine(to: CGPoint(x: r * 0.06, y: r * 0.58))
        }
        let shape = SKShapeNode(path: primary)
        shape.strokeColor = HUDPalette.accolade
        shape.fillColor = .clear
        shape.lineWidth = strokeW
        shape.lineCap = .round
        shape.lineJoin = .round
        iconRoot.addChild(shape)
        return iconRoot
    }

    /// Non-colour icon per upgrade.
    private func upgradeGlyph(_ upgrade: UpgradeID) -> String {
        switch upgrade {
        case .signalJammer: "///"
        case .ricochetPulse: "<>"
        case .ghostStep: "::"
        }
    }

    /// The card shows a safety message (lethal threat, Lockdown, Extraction) when one is
    /// up; otherwise the one D-098 tutorial line `TutorialLineQueue` chose.
    /// The tutorial card's copy this frame, if it shows: a safety message
    /// always, otherwise the queued line when tutorials are on. VoiceOver
    /// announces exactly this (`SpokenHUD`).
    func shownTutorialCopy(_ snap: PresentationSnapshot) -> String? {
        let candidate = snap.tutorialCopyIsSafetyMessage
            ? snap.tutorialCopy
            : (tutorialsEnabled ? tutorialLine : nil)
        guard let candidate, !candidate.isEmpty else { return nil }
        return candidate
    }

    private func drawTutorial(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        guard let copy = shownTutorialCopy(snap) else { return }
        let mapped = rect(.tutorialCard, projector)
        let centre = projector.sceneCentre(of: mapped)
        let maxBannerWidth: CGFloat
        if let layout = controlLayout {
            let stickRight = layout.stickCentre.x + layout.stickRadius
            let stickLeft = layout.stickCentre.x - layout.stickRadius
            let leftEdgePoints = min(layout.dodgeRect.minX, stickLeft)
            let corridorLeft = (stickLeft < layout.dodgeRect.minX ? stickRight : layout.dodgeRect.maxX) + 12
            let corridorRight = (stickLeft < layout.dodgeRect.minX ? layout.dodgeRect.minX : stickLeft) - 12
            let corridorPoints = max(110, corridorRight - corridorLeft)
            _ = leftEdgePoints
            maxBannerWidth = min(projector.sceneLength(points: mapped.width), projector.sceneLength(points: Int(corridorPoints)))
        } else {
            maxBannerWidth = projector.sceneLength(points: mapped.width)
        }
        let height = projector.sceneLength(points: min(mapped.height, 34))

        label(key: "tutorial", text: copy, at: centre, size: 11, colour: HUDPalette.text)
        let textWidth = (nodes["tutorial"] as? SKLabelNode)?.calculateAccumulatedFrame().width ?? 0
        let fittedWidth = max(min(textWidth + 24 * Self.framingScale, maxBannerWidth), 88 * Self.framingScale)
        if let lbl = nodes["tutorial"] as? SKLabelNode {
            lbl.zPosition = 0.35
            if lbl.calculateAccumulatedFrame().width > fittedWidth - 14 * Self.framingScale, lbl.fontSize > 7 {
                let scale = (fittedWidth - 14 * Self.framingScale) / max(1, lbl.calculateAccumulatedFrame().width)
                lbl.fontSize = max(7 * Self.framingScale, lbl.fontSize * scale)
            }
        }

        let backdrop = node("tutorial-backdrop") { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.zPosition = -0.2
            return shape
        }
        let pillRect = CGRect(x: -fittedWidth / 2, y: -height / 2, width: fittedWidth, height: height)
        backdrop.path = CGPath(roundedRect: pillRect, cornerWidth: 5 * Self.framingScale, cornerHeight: 5 * Self.framingScale, transform: nil)
        backdrop.fillColor = HUDPalette.pillFill
        backdrop.strokeColor = snap.tutorialCopyIsSafetyMessage
            ? HUDPalette.critical.withAlphaComponent(0.88)
            : HUDPalette.caution.withAlphaComponent(0.75)
        backdrop.lineWidth = 1.4 * Self.framingScale
        backdrop.position = centre
    }

    /// Three compact integrity notches for the current Camera target inside a labelled pill.
    private func drawCameraNotches(_ snap: PresentationSnapshot, _ cameraHUD: CameraHUDProjection, _ projector: HUDProjector) {
        guard cameraHUD.notchesVisible else {
            if cameraHUD.tamperVisible {
                drawTamper(cameraHUD, projector)
            }
            return
        }
        let mapped = rect(.cameraObjective, projector)
        let origin = projector.sceneCentre(of: mapped)
        let leftEdge = origin.x - projector.sceneLength(points: mapped.width) / 2
        let rowY = (snap.cameraObjectiveVisible || pinCameraCounter)
            ? origin.y - projector.sceneLength(points: 20)
            : origin.y
        let step = projector.sceneLength(points: 9)
        let pillH = projector.sceneLength(points: 16)
        let pillW = projector.sceneLength(points: 68)
        let pillX = leftEdge + pillW / 2

        let bg = node("camera-notches-bg") { () -> SKShapeNode in
            let shape = SKShapeNode(
                rectOf: CGSize(width: pillW, height: pillH),
                cornerRadius: 3.5 * Self.framingScale
            )
            shape.fillColor = HUDPalette.pillFill
            shape.strokeColor = HUDPalette.pillStroke
            shape.lineWidth = 1 * Self.framingScale
            shape.zPosition = -0.2
            return shape
        }
        bg.position = CGPoint(x: pillX, y: rowY)

        label(
            key: "camera-notches-label",
            text: "CAM",
            at: CGPoint(x: leftEdge + projector.sceneLength(points: 6), y: rowY),
            size: 8,
            colour: HUDPalette.dim,
            alignment: .left
        )
        nodes["camera-notches-label"]?.zPosition = 0.35

        let notchesStartX = leftEdge + projector.sceneLength(points: 34)
        for index in 0..<HUDLayout.integrityNotchCount {
            let filled = cameraHUD.notchFilled[index]
            let notch = node("camera-notch-\(index)") { () -> SKShapeNode in
                SKShapeNode(
                    rectOf: CGSize(width: step * 0.62, height: step * 0.95),
                    cornerRadius: 1.5 * Self.framingScale
                )
            }
            notch.name = filled
                ? RuntimeAssetRegistry.HUD.cameraNotchFull
                : RuntimeAssetRegistry.HUD.cameraNotchEmpty
            notch.fillColor = filled ? HUDPalette.caution : SKColor(white: 0.20, alpha: 0.8)
            notch.strokeColor = filled ? HUDPalette.text : HUDPalette.frame.withAlphaComponent(0.6)
            notch.lineWidth = 0.9 * Self.framingScale
            notch.zPosition = 0.35
            notch.position = CGPoint(
                x: notchesStartX + step * CGFloat(index),
                y: rowY
            )
        }
        if cameraHUD.tamperVisible {
            drawTamper(cameraHUD, projector)
        }
    }

    private func drawTamper(_ cameraHUD: CameraHUDProjection, _ projector: HUDProjector) {
        label(
            key: "tamper",
            text: cameraHUD.tamperCopy,
            at: projector.sceneCentre(of: rect(.tamperSpike, projector)),
            size: 11,
            colour: HUDPalette.accolade
        )
        if let lbl = nodes["tamper"] as? SKLabelNode {
            lbl.zPosition = 0.35
            drawTextPill(key: "tamper-pill", around: lbl, padX: 6 * Self.framingScale, padY: 2.5 * Self.framingScale, stroke: HUDPalette.accolade.withAlphaComponent(0.75))
        }
    }

    /// `REINFORCEMENTS +<n> • <STATE>` (hud-tutorial.md, D-083) in the slot
    /// `HeatCaptionProjector.referenceRect` names.
    private func drawReinforcements(_ projector: HUDProjector) {
        guard let copy = reinforcementCopy else { return }
        let mapped = projector.mapped(HeatCaptionProjector.referenceRect, hudScale: hudScale, informational: true)
        label(
            key: "reinforcements",
            text: copy,
            at: projector.sceneCentre(of: mapped),
            size: 11,
            colour: HUDPalette.critical
        )
        if let lbl = nodes["reinforcements"] as? SKLabelNode {
            lbl.zPosition = 0.35
            drawTextPill(key: "reinforcements-pill", around: lbl, padX: 7 * Self.framingScale, padY: 3 * Self.framingScale, stroke: HUDPalette.critical.withAlphaComponent(0.8))
        }
    }

    /// D-101 (hud-tutorial.md § Exposure presentation): the `QUIET` tag with
    /// the hidden-state open-eye glyph beside the state label, and the loss
    /// or payout caption in the row `QuietApproachProjector.captionRect` names.
    private func drawQuietApproach(_ projector: HUDProjector) {
        if quietFrame.tagVisible {
            let mapped = projector.mapped(QuietApproachProjector.tagRect, hudScale: hudScale, informational: true)
            let centre = projector.sceneCentre(of: mapped)
            let iconLead = 6.5 * Self.framingScale
            label(
                key: Self.quietTagKey,
                text: QuietApproachProjector.tagCopy,
                at: CGPoint(x: centre.x + iconLead, y: centre.y),
                size: 10,
                colour: HUDPalette.accolade
            )
            nodes[Self.quietTagKey]?.isAccessibilityElement = true
            nodes[Self.quietTagKey]?.accessibilityLabel = QuietApproachProjector.tagAccessibilityLabel
            if let lbl = nodes[Self.quietTagKey] as? SKLabelNode {
                lbl.zPosition = 0.35
                let frame = lbl.calculateAccumulatedFrame()
                drawDetectionIcon(
                    key: "quiet-icon",
                    iconShape: "openEye",
                    at: CGPoint(x: frame.minX - 7.5 * Self.framingScale, y: centre.y),
                    colour: HUDPalette.accolade
                )
                drawTextPill(
                    key: "quiet-tag-pill",
                    around: lbl,
                    padX: 6 * Self.framingScale,
                    padY: 2.5 * Self.framingScale,
                    stroke: HUDPalette.accolade.withAlphaComponent(0.75),
                    extraLeft: 14 * Self.framingScale
                )
            }
        }
        if let caption = quietFrame.caption {
            let mapped = projector.mapped(QuietApproachProjector.captionRect, hudScale: hudScale, informational: true)
            let isLost = caption == QuietApproachProjector.lostCopy
            label(
                key: Self.quietCaptionKey,
                text: caption,
                at: projector.sceneCentre(of: mapped),
                size: 11,
                colour: isLost ? HUDPalette.dim : HUDPalette.accolade
            )
            if let lbl = nodes[Self.quietCaptionKey] as? SKLabelNode {
                lbl.zPosition = 0.35
                drawTextPill(key: "quiet-caption-pill", around: lbl, padX: 6 * Self.framingScale, padY: 2.5 * Self.framingScale, stroke: isLost ? HUDPalette.pillStroke : HUDPalette.accolade.withAlphaComponent(0.75))
            }
        }
    }

    static let quietTagKey = "quiet-tag"
    static let quietCaptionKey = "quiet-caption"

    /// `UNSEEN ENEMIES HOLD • STRIKE FIRST FOR TRIPLE DAMAGE` (hud-tutorial.md,
    /// D-089) in the row `AwarenessHintProjector.referenceRect` names. A
    /// tutorial hint, so the tutorial setting hides it.
    ///
    /// D-098 moved that hint into the one-line tutorial queue, so this row
    /// now carries the D-097 takedown streak (`TAKEDOWN ×3`), which is not a
    /// tutorial and ignores the tutorial setting.
    private func drawAwarenessHint(_ projector: HUDProjector) {
        guard let copy = takedownStreakCopy else { return }
        let mapped = projector.mapped(AwarenessHintProjector.referenceRect, hudScale: hudScale, informational: true)
        label(
            key: "takedown-streak",
            text: copy,
            at: projector.sceneCentre(of: mapped),
            size: 11,
            colour: HUDPalette.text
        )
        if let lbl = nodes["takedown-streak"] as? SKLabelNode {
            lbl.zPosition = 0.35
            drawTextPill(key: "takedown-streak-pill", around: lbl, padX: 6 * Self.framingScale, padY: 2.5 * Self.framingScale, stroke: HUDPalette.accolade.withAlphaComponent(0.7))
        }
    }

    /// The D-094 caption stack in a right-hand column, newest at the bottom.
    ///
    /// The layout table does not place captions, so they take the free strip
    /// under the upgrade badge — clear of the tutorial card at the bottom
    /// centre, which carries higher-priority copy and must never be occluded.
    /// `CaptionBoard` has already capped and ordered them; a safety-critical
    /// caption draws bright with a leading bar, a routine one dim without,
    /// so the class is carried by shape as well as by tone.
    private func drawCaptions(_ projector: HUDProjector) {
        guard !captions.isEmpty else { return }
        let column = projector.mapped(
            HUDRect(x: 596, y: 112, width: 224, height: 110),
            hudScale: hudScale,
            informational: true
        )
        // Preserve the reviewed D-134 caption floor even though V1 moves the
        // badge upward. Reusing its new bottom would pull text into world cues.
        let badge = projector.mapped(HUDElement.upgradeBadge.topLeftReferenceRect(handedness: handedness),
                                     hudScale: hudScale, informational: true)
        let top = CGFloat(max(column.y, badge.y + badge.height + 10))
        var rightEdge = CGFloat(min(column.x + column.width, projector.safeWidth - 12))
        let stackHeight = CGFloat((min(captions.count, CaptionBoard.maxVisible) - 1) * 13 + 10)
        if let layout = controlLayout {
            let stick = CGRect(x: layout.stickCentre.x - layout.stickRadius,
                               y: layout.stickCentre.y - layout.stickRadius,
                               width: layout.stickRadius * 2, height: layout.stickRadius * 2)
            for control in [stick, layout.dodgeRect] {
                if top + stackHeight > control.minY && top - 5 < control.maxY,
                   rightEdge > control.minX && rightEdge - CGFloat(column.width) < control.maxX {
                    rightEdge = min(rightEdge, control.minX - 10)
                }
            }
        }
        let right = projector.scenePoint(fromPoints: CGPoint(x: rightEdge, y: top))
        let line = projector.sceneLength(points: 13)
        for (index, caption) in captions.prefix(CaptionBoard.maxVisible).enumerated() {
            let safety = caption.captionClass == .safety
            label(
                key: "caption-\(index)",
                text: (safety ? "▌ " : "") + caption.text.uppercased(),
                at: CGPoint(x: right.x, y: right.y - line * CGFloat(index)),
                size: 8,
                colour: safety ? HUDPalette.text : HUDPalette.dim,
                alignment: .right
            )
            if let lbl = nodes["caption-\(index)"] as? SKLabelNode {
                lbl.zPosition = 0.35
                drawTextPill(
                    key: "caption-bg-\(index)",
                    around: lbl,
                    padX: 5 * Self.framingScale,
                    padY: 1.8 * Self.framingScale,
                    stroke: safety ? HUDPalette.caution.withAlphaComponent(0.68) : HUDPalette.pillStroke,
                    fill: HUDPalette.captionFill
                )
            }
        }
    }

    private func drawTextPill(
        key: String,
        around labelNode: SKLabelNode,
        padX: CGFloat,
        padY: CGFloat,
        stroke: SKColor,
        extraLeft: CGFloat = 0,
        fill: SKColor = HUDPalette.pillFill
    ) {
        let frame = labelNode.calculateAccumulatedFrame()
        guard frame.width > 0.5, frame.height > 0.5 else { return }
        let width = frame.width + padX * 2 + extraLeft
        let height = frame.height + padY * 2
        let pill = node(key) { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.zPosition = -0.25
            return shape
        }
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let radius = min(4 * Self.framingScale, height / 2)
        pill.path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        pill.fillColor = fill
        pill.strokeColor = stroke
        pill.lineWidth = 0.9 * Self.framingScale
        pill.position = CGPoint(x: frame.midX - extraLeft / 2, y: frame.midY)
    }

    // MARK: - Controls

    private func drawControls(
        _ snap: PresentationSnapshot,
        _ projector: HUDProjector,
        paused: Bool
    ) {
        guard let layout = controlLayout else { return }

        func scene(_ rect: CGRect) -> (centre: CGPoint, size: CGSize) {
            let centre = projector.scenePoint(fromPoints: CGPoint(x: rect.midX, y: rect.midY))
            return (
                centre,
                CGSize(
                    width: projector.sceneLength(points: Int(rect.width)),
                    height: projector.sceneLength(points: Int(rect.height))
                )
            )
        }

        let effectiveStickCentrePoints = activeStickCentrePoints ?? layout.stickCentre
        let stickCentre = projector.scenePoint(fromPoints: effectiveStickCentrePoints)
        let stickRadius = projector.sceneLength(points: Int(layout.stickRadius))
        let base = node("control-stick-base") { () -> SKShapeNode in
            let shape = SKShapeNode(circleOfRadius: stickRadius)
            shape.name = RuntimeAssetRegistry.HUD.stickBase
            shape.fillColor = HUDPalette.controlFill
            shape.strokeColor = HUDPalette.controlStroke
            shape.lineWidth = 2 * Self.framingScale
            return shape
        }
        base.position = stickCentre
        base.isAccessibilityElement = true
        base.accessibilityLabel = "Movement stick"

        let knob = node("control-stick-knob") { () -> SKShapeNode in
            let shape = SKShapeNode(circleOfRadius: stickRadius * 0.42)
            shape.name = RuntimeAssetRegistry.HUD.stickKnob
            shape.fillColor = HUDPalette.controlKnob
            shape.strokeColor = HUDPalette.controlStroke
            return shape
        }
        knob.position = projector.scenePoint(
            fromPoints: CGPoint(
                x: effectiveStickCentrePoints.x + knobOffsetPoints.x,
                y: effectiveStickCentrePoints.y + knobOffsetPoints.y
            )
        )

        let dodge = scene(layout.dodgeRect)
        let dodgeNode = node("control-dodge") { () -> SKShapeNode in
            let shape = SKShapeNode(circleOfRadius: dodge.size.width / 2)
            shape.name = RuntimeAssetRegistry.HUD.dodge
            shape.strokeColor = HUDPalette.controlStroke
            shape.lineWidth = 2 * Self.framingScale
            return shape
        }
        dodgeNode.position = dodge.centre
        dodgeNode.fillColor = dodgePressed ? HUDPalette.controlKnob : HUDPalette.controlFill
        dodgeNode.isAccessibilityElement = true
        dodgeNode.accessibilityLabel = "Dodge"
        label(key: "control-dodge-label", text: "DODGE", at: dodge.centre, size: 10, colour: HUDPalette.text)
        nodes["control-dodge-label"]?.zPosition = 0.35

        let pause = scene(layout.pauseRect)
        let pauseNode = node("control-pause") { () -> SKShapeNode in
            let shape = SKShapeNode(rectOf: pause.size, cornerRadius: 5 * Self.framingScale)
            shape.name = RuntimeAssetRegistry.HUD.pause
            shape.fillColor = HUDPalette.pillFill
            shape.strokeColor = HUDPalette.controlStroke
            shape.lineWidth = 1.4 * Self.framingScale
            return shape
        }
        pauseNode.position = pause.centre
        pauseNode.isAccessibilityElement = true
        pauseNode.accessibilityLabel = paused ? "Resume" : "Pause"
        let pauseIcon = node("control-pause-icon") { () -> SKShapeNode in
            let shape = SKShapeNode()
            shape.strokeColor = .clear
            shape.zPosition = 0.35
            return shape
        }
        if lastPauseIconPaused != paused || pauseIcon.path == nil {
            let ps = Self.framingScale
            let pausePath = CGMutablePath()
            if paused {
                pausePath.move(to: CGPoint(x: -3.2 * ps, y: 4.8 * ps))
                pausePath.addLine(to: CGPoint(x: 4.6 * ps, y: 0))
                pausePath.addLine(to: CGPoint(x: -3.2 * ps, y: -4.8 * ps))
                pausePath.closeSubpath()
            } else {
                let barW = 2.6 * ps
                let barH = 9.4 * ps
                let barGap = 2.2 * ps
                pausePath.addRoundedRect(
                    in: CGRect(x: -barGap / 2 - barW, y: -barH / 2, width: barW, height: barH),
                    cornerWidth: 0.9 * ps,
                    cornerHeight: 0.9 * ps
                )
                pausePath.addRoundedRect(
                    in: CGRect(x: barGap / 2, y: -barH / 2, width: barW, height: barH),
                    cornerWidth: 0.9 * ps,
                    cornerHeight: 0.9 * ps
                )
            }
            pauseIcon.path = pausePath
            lastPauseIconPaused = paused
        }
        pauseIcon.fillColor = HUDPalette.text
        pauseIcon.position = pause.centre

        if paused {
            label(
                key: "paused-banner",
                text: "PAUSED",
                at: CGPoint(x: 0, y: 0),
                size: 20,
                colour: HUDPalette.text
            )
            if let lbl = nodes["paused-banner"] as? SKLabelNode {
                lbl.zPosition = 0.35
                drawTextPill(key: "paused-banner-pill", around: lbl, padX: 16 * Self.framingScale, padY: 8 * Self.framingScale, stroke: HUDPalette.frame)
            }
        }
    }

    /// Set by `GameScene` each frame from the live controller.
    var activeStickCentrePoints: CGPoint?
    var knobOffsetPoints: CGPoint = .zero
    var dodgePressed = false
    /// audio-haptics-001 §Accessibility: "Every safety-critical audio event has
    /// a visual caption/event equivalent." D-094: the visible stack from
    /// `CaptionBoard` (at most three, safety-critical first, per the caption
    /// setting); this only draws it.
    var captions: [CaptionBoard.Entry] = []
    /// D-083 heat caption from `HeatCaptionProjector`, or nil. This only draws it.
    var reinforcementCopy: String?
    /// D-101 quiet-approach tag and caption from `QuietApproachProjector`.
    /// This only draws it.
    var quietFrame = QuietApproachProjector.Frame(tagVisible: false, caption: nil)
    /// D-098: the combat objective copy, nil before its encounter activates.
    var objectiveCopy: String?
    /// D-098: the one tutorial line to draw this frame, or nil.
    var tutorialLine: String?
    /// D-097: `TAKEDOWN ×n`, or nil.
    var takedownStreakCopy: String?
    /// camera-destruction.md: the Camera counter may be pinned through settings.
    var pinCameraCounter = false
    /// hud-tutorial-001: "Tutorial completion is a local setting." It governs
    /// tutorial cards only — Lockdown and Extraction share the card but are
    /// safety messages and are never suppressed by it.
    var tutorialsEnabled = true
    /// `run-shell.md` § 11: the run card, set once the run is terminal.
    var runCard: RunCard?
    /// `run-shell.md` § 14.1: Rehearse Court is offered on this terminal surface.
    var rehearsalAvailable = false

    /// Terminal surface geometry comes from `HUDLayout`, which owns HUD layout
    /// maths and can be tested without the App target.
    private func rect(_ hud: HUDRect) -> CGRect {
        CGRect(x: CGFloat(hud.x), y: CGFloat(hud.y), width: CGFloat(hud.width), height: CGFloat(hud.height))
    }

    func terminalPanelRect(projector: HUDProjector) -> CGRect {
        rect(HUDLayout.terminalPanel(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
    }

    /// The restart control. The only thing on screen that restarts a run.
    func terminalRestartRect(projector: HUDProjector) -> CGRect {
        let base = rect(HUDLayout.terminalRestart(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
        guard !rehearsalAvailable && !(runCard?.isRehearsal ?? false) else { return base }
        let panel = terminalPanelRect(projector: projector)
        let share = rect(HUDLayout.terminalShare(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
        let gap = max(8, share.minX - base.maxX)
        let startX = panel.midX - (base.width + gap + share.width) / 2
        return CGRect(x: startX, y: base.minY, width: base.width, height: base.height)
    }

    func terminalRestartHit(atPoints point: CGPoint, projector: HUDProjector) -> Bool {
        terminalRestartRect(projector: projector).contains(point)
    }

    /// `run-shell.md` § 11: the Share control, beside Restart.
    func terminalShareRect(projector: HUDProjector) -> CGRect {
        let baseShare = rect(HUDLayout.terminalShare(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
        guard !rehearsalAvailable && !(runCard?.isRehearsal ?? false) else { return baseShare }
        let panel = terminalPanelRect(projector: projector)
        let baseRestart = rect(HUDLayout.terminalRestart(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
        let gap = max(8, baseShare.minX - baseRestart.maxX)
        let startX = panel.midX - (baseRestart.width + gap + baseShare.width) / 2
        return CGRect(x: startX + baseRestart.width + gap, y: baseShare.minY, width: baseShare.width, height: baseShare.height)
    }

    func terminalShareHit(atPoints point: CGPoint, projector: HUDProjector) -> Bool {
        guard !(runCard?.isRehearsal ?? false) else { return false }
        return terminalShareRect(projector: projector).contains(point)
    }

    /// `run-shell.md` § 14: Rehearse Court, left of Restart, only when offered.
    func terminalRehearseRect(projector: HUDProjector) -> CGRect {
        rect(HUDLayout.terminalRehearse(safeWidth: projector.safeWidth, safeHeight: projector.safeHeight))
    }

    func terminalRehearseHit(atPoints point: CGPoint, projector: HUDProjector) -> Bool {
        rehearsalAvailable && terminalRehearseRect(projector: projector).contains(point)
    }

    /// Drawn once the run is over, so a finished run says so instead of looking
    /// like a game that stopped responding.
    private func drawTerminal(_ snap: PresentationSnapshot, _ projector: HUDProjector) {
        let rehearsal = runCard?.isRehearsal ?? false
        guard let title = rehearsal
            ? HUDLayout.terminalRehearsalCopy(for: snap.outcome)
            : HUDLayout.terminalCopy(for: snap.outcome)
        else { return }
        let panel = terminalPanelRect(projector: projector)
        let panelCentre = projector.scenePoint(fromPoints: CGPoint(x: panel.midX, y: panel.midY))

        let panelWidth = projector.sceneLength(points: Int(panel.width))
        let panelHeight = projector.sceneLength(points: Int(panel.height))
        let accentColour: SKColor = switch snap.outcome {
        case .success: HUDPalette.accolade
        case .failure: HUDPalette.critical
        default: HUDPalette.caution
        }

        let scrim = node("terminal-scrim") { () -> SKShapeNode in
            let shape = SKShapeNode(
                rectOf: CGSize(
                    width: projector.sceneLength(points: projector.safeWidth) * 1.35,
                    height: projector.sceneLength(points: projector.safeHeight) * 1.35
                )
            )
            shape.fillColor = HUDPalette.scrim
            shape.strokeColor = .clear
            shape.zPosition = 1.0
            return shape
        }
        scrim.position = projector.scenePoint(
            fromPoints: CGPoint(x: CGFloat(projector.safeWidth) / 2, y: CGFloat(projector.safeHeight) / 2)
        )

        let backdrop = node("terminal-backdrop") { () -> SKShapeNode in
            let shape = SKShapeNode(
                rectOf: CGSize(width: panelWidth, height: panelHeight),
                cornerRadius: 6 * Self.framingScale
            )
            shape.fillColor = HUDPalette.panel
            shape.strokeColor = accentColour.withAlphaComponent(0.75)
            shape.lineWidth = 1.6 * Self.framingScale
            shape.zPosition = 1.1
            return shape
        }
        backdrop.position = panelCentre

        let accentBar = node("terminal-accent") { () -> SKSpriteNode in
            let bar = SKSpriteNode(color: accentColour, size: CGSize(width: panelWidth - 8 * Self.framingScale, height: 3 * Self.framingScale))
            bar.zPosition = 1.2
            return bar
        }
        accentBar.color = accentColour
        accentBar.position = CGPoint(x: panelCentre.x, y: panelCentre.y + panelHeight / 2 - 4 * Self.framingScale)

        let safeWidth = projector.safeWidth
        let safeHeight = projector.safeHeight
        let titlePoint = projector.scenePoint(
            fromPoints: CGPoint(
                x: panel.midX,
                y: CGFloat(HUDLayout.terminalTitleCentreY(safeWidth: safeWidth, safeHeight: safeHeight))
            )
        )
        label(
            key: "terminal-title",
            text: title,
            at: titlePoint,
            size: 18,
            colour: snap.outcome == .success ? HUDPalette.accolade : HUDPalette.text
        )
        nodes["terminal-title"]?.zPosition = 1.3

        let divider = node("terminal-divider") { () -> SKSpriteNode in
            let line = SKSpriteNode(color: HUDPalette.pillStroke, size: CGSize(width: panelWidth - 28 * Self.framingScale, height: 1 * Self.framingScale))
            line.zPosition = 1.2
            return line
        }
        divider.position = CGPoint(x: panelCentre.x, y: titlePoint.y - 16 * Self.framingScale)

        // § 11 run card: label left, value right, one row per line.
        let rows = runCard?.rows ?? []
        let inset = CGFloat(HUDLayout.terminalCardInset)
        for (index, row) in rows.prefix(HUDLayout.terminalCardRowCapacity).enumerated() {
            let y = CGFloat(HUDLayout.terminalCardRowCentreY(index, safeWidth: safeWidth, safeHeight: safeHeight))
            label(
                key: "terminal-card-label-\(index)",
                text: row.label,
                at: projector.scenePoint(fromPoints: CGPoint(x: panel.minX + inset, y: y)),
                size: 11,
                colour: HUDPalette.dim,
                alignment: .left
            )
            nodes["terminal-card-label-\(index)"]?.zPosition = 1.3
            label(
                key: "terminal-card-value-\(index)",
                text: row.value,
                at: projector.scenePoint(fromPoints: CGPoint(x: panel.maxX - inset, y: y)),
                size: 12,
                colour: row.value == "NEW BEST" || (row.label == RunCard.medalsLabel && row.value.contains("NEW"))
                    ? HUDPalette.accolade
                    : HUDPalette.text,
                alignment: .right
            )
            nodes["terminal-card-value-\(index)"]?.zPosition = 1.3
            // § 12: five medals, each possibly `NEW`, can outgrow the row;
            // shrink that one value to fit beside its label.
            if row.label == RunCard.medalsLabel,
               let value = nodes["terminal-card-value-\(index)"] as? SKLabelNode
            {
                if fittedTerminalMedalsValue != row.value {
                    value.fontSize = 12 * Self.framingScale
                    let room = projector.sceneLength(points: Int(panel.width - inset * 2) - 64)
                    while value.frame.width > room, value.fontSize > 6 {
                        value.fontSize -= 0.5
                    }
                    fittedTerminalMedalsValue = row.value
                }
            }
        }

        drawTerminalControl(
            key: "terminal-restart",
            text: HUDLayout.restartControlCopy,
            rect: terminalRestartRect(projector: projector),
            projector: projector,
            primary: true,
            accentColour: accentColour
        )
        // § 14.3: a rehearsal cannot be shared.
        if !rehearsal {
            drawTerminalControl(
                key: "terminal-share",
                text: "SHARE",
                rect: terminalShareRect(projector: projector),
                projector: projector
            )
        }
        if rehearsalAvailable {
            drawTerminalControl(
                key: "terminal-rehearse",
                text: HUDLayout.rehearseControlCopy,
                rect: terminalRehearseRect(projector: projector),
                projector: projector,
                textSize: 10
            )
        }
    }

    private func drawTerminalControl(
        key: String,
        text: String,
        rect button: CGRect,
        projector: HUDProjector,
        textSize: CGFloat = 13,
        primary: Bool = false,
        accentColour: SKColor = HUDPalette.accolade
    ) {
        let buttonCentre = projector.scenePoint(fromPoints: CGPoint(x: button.midX, y: button.midY))
        let plate = node(key) { () -> SKShapeNode in
            let shape = SKShapeNode(
                rectOf: CGSize(
                    width: projector.sceneLength(points: Int(button.width)),
                    height: projector.sceneLength(points: Int(button.height))
                ),
                cornerRadius: 4 * Self.framingScale
            )
            shape.zPosition = 1.25
            return shape
        }
        plate.fillColor = primary ? accentColour : HUDPalette.secondaryButton
        plate.strokeColor = primary ? HUDPalette.text.withAlphaComponent(0.9) : HUDPalette.frame.withAlphaComponent(0.75)
        plate.lineWidth = (primary ? 1.5 : 1.1) * Self.framingScale
        plate.position = buttonCentre
        label(
            key: "\(key)-label",
            text: text,
            at: buttonCentre,
            size: textSize,
            colour: primary ? HUDPalette.darkText : HUDPalette.text
        )
        nodes["\(key)-label"]?.zPosition = 1.35
    }

    // MARK: - Text

    private func label(
        key: String,
        text: String,
        at position: CGPoint,
        size: CGFloat,
        colour: SKColor,
        alignment: SKLabelHorizontalAlignmentMode = .center,
        leftEdge: CGFloat? = nil
    ) {
        let node = node(key) { () -> SKLabelNode in
            let node = SKLabelNode(fontNamed: "Menlo-Bold")
            node.verticalAlignmentMode = .center
            return node
        }
        if node.text != text { node.text = text }
        if key.hasPrefix("terminal-card-value-"), fittedTerminalMedalsValue == text {
            // Keep cached fitted fontSize for the medals row.
        } else if node.fontSize != size * Self.framingScale {
            node.fontSize = size * Self.framingScale
        }
        node.fontColor = colour
        node.horizontalAlignmentMode = alignment
        if alignment == .left, let leftEdge {
            node.position = CGPoint(x: leftEdge, y: position.y)
        } else {
            node.position = position
        }
    }
}

enum HUDPalette {
    static let text = SKColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 1)
    static let darkText = SKColor(red: 0.06, green: 0.08, blue: 0.10, alpha: 1)
    static let dim = SKColor(red: 0.76, green: 0.80, blue: 0.84, alpha: 1)
    static let frame = SKColor(red: 0.78, green: 0.82, blue: 0.86, alpha: 0.82)
    static let panel = SKColor(red: 0.09, green: 0.11, blue: 0.14, alpha: 0.96)
    static let pillFill = SKColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 0.86)
    static let captionFill = SKColor(red: 0.04, green: 0.06, blue: 0.09, alpha: 0.92)
    static let pillStroke = SKColor(red: 0.56, green: 0.62, blue: 0.68, alpha: 0.48)
    static let meterTrack = SKColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 0.88)
    static let secondaryButton = SKColor(red: 0.15, green: 0.18, blue: 0.22, alpha: 0.96)
    static let scrim = SKColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.84)
    static let integrity = SKColor(red: 0.30, green: 0.80, blue: 0.62, alpha: 0.96)
    static let caution = SKColor(red: 0.94, green: 0.72, blue: 0.26, alpha: 0.96)
    static let critical = SKColor(red: 0.95, green: 0.36, blue: 0.28, alpha: 0.98)
    static let boss = SKColor(red: 0.88, green: 0.32, blue: 0.24, alpha: 0.96)
    static let accolade = SKColor(red: 0.42, green: 0.88, blue: 0.72, alpha: 1)
    static let controlFill = SKColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 0.48)
    static let controlKnob = SKColor(red: 0.88, green: 0.91, blue: 0.94, alpha: 0.68)
    static let controlStroke = SKColor(red: 0.86, green: 0.90, blue: 0.94, alpha: 0.72)
    static let patternInk = SKColor(white: 0.96, alpha: 0.50)

    static func exposure(for state: DetectionState) -> SKColor {
        switch state {
        case .hidden: SKColor(red: 0.44, green: 0.54, blue: 0.60, alpha: 0.88)
        case .observed: SKColor(red: 0.58, green: 0.68, blue: 0.74, alpha: 0.90)
        case .tracked: SKColor(red: 0.92, green: 0.76, blue: 0.28, alpha: 0.94)
        case .hunted: SKColor(red: 0.94, green: 0.54, blue: 0.24, alpha: 0.95)
        case .lockdown: SKColor(red: 0.95, green: 0.34, blue: 0.26, alpha: 0.98)
        }
    }
}
