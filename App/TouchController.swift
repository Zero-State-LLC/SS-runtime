import CoreGraphics
import SurveillanceCore

/// Turns touches into the normalized command `player-controller-001` defines.
///
/// Supports:
/// 1. Floating-origin anchoring when a thumb touches inside `stickZone` outside
///    the resting base circle (returning to the `UI-001` anchor on release),
///    while preserving immediate radial deflection for presses inside the base.
/// 2. Magnitude-preserving `-45°` 2.5D screen-to-world rotation when
///    `rotatesTo25DWorld` is enabled so pushing right/up on screen moves purely
///    right/up on the `+45°` projected 2.5D street plane.
struct TouchController {
    static let deadZonePermille = 150
    static let maximum = 32_767

    var rotatesTo25DWorld: Bool = false

    private(set) var stickTouch: TouchToken?
    private(set) var dodgeTouch: TouchToken?

    /// Active stick base center while held (floating at initial thumb touch when
    /// pressed outside the resting base), or `nil` when idle so the HUD draws at
    /// `layout.stickCentre`.
    private(set) var activeStickCentre: CGPoint?
    /// Current knob offset from the active stick centre, in points.
    private(set) var knobOffset: CGPoint = .zero
    private(set) var moveX: Int16 = 0
    private(set) var moveY: Int16 = 0

    /// Rising edge: true for exactly one command, never buffered.
    private var dodgeEdgePending = false

    struct TouchToken: Equatable {
        let id: ObjectIdentifier
    }

    // MARK: - Command

    mutating func takeCommand() -> (moveX: Int16, moveY: Int16, dodgePressed: Bool) {
        let dodge = dodgeEdgePending
        dodgeEdgePending = false
        return (moveX, moveY, dodge)
    }

    mutating func reset() {
        stickTouch = nil
        dodgeTouch = nil
        activeStickCentre = nil
        knobOffset = .zero
        moveX = 0
        moveY = 0
        dodgeEdgePending = false
    }

    // MARK: - Touch lifecycle

    mutating func began(
        token: TouchToken,
        atPoints point: CGPoint,
        layout: ControlLayout
    ) -> ControlHit {
        if layout.dodgeContains(point) {
            dodgeTouch = token
            dodgeEdgePending = true
            return .dodge
        }
        if layout.pauseContains(point) {
            return .pause
        }
        if stickTouch == nil, layout.stickZoneContains(point) {
            stickTouch = token
            let dx = point.x - layout.stickCentre.x
            let dy = point.y - layout.stickCentre.y
            let dist = (dx * dx + dy * dy).squareRoot()
            // Presses inside the resting capture ring (1.35x radius) deflect
            // immediately around `stickCentre`; presses further out in `stickZone`
            // float the origin to the thumb so off-center placement never lurches.
            activeStickCentre = dist <= layout.stickRadius * 1.35 ? layout.stickCentre : point
            update(toPoints: point, layout: layout)
            return .stick
        }
        return .none
    }

    mutating func moved(token: TouchToken, toPoints point: CGPoint, layout: ControlLayout) {
        guard stickTouch == token else { return }
        update(toPoints: point, layout: layout)
    }

    mutating func ended(token: TouchToken) {
        if stickTouch == token {
            stickTouch = nil
            activeStickCentre = nil
            knobOffset = .zero
            moveX = 0
            moveY = 0
        }
        if dodgeTouch == token {
            dodgeTouch = nil
        }
    }

    // MARK: - Normalization

    private mutating func update(toPoints point: CGPoint, layout: ControlLayout) {
        let centre = activeStickCentre ?? layout.stickCentre
        let dx = point.x - centre.x
        let dy = point.y - centre.y
        let radius = layout.stickRadius
        guard radius > 0 else { return }

        let distance = (dx * dx + dy * dy).squareRoot()
        let clamped = min(distance, radius)
        knobOffset = distance > 0
            ? CGPoint(x: dx / distance * clamped, y: dy / distance * clamped)
            : .zero

        let magnitudePermille = Int((clamped / radius * 1000).rounded())
        guard magnitudePermille > Self.deadZonePermille, distance > 0 else {
            moveX = 0
            moveY = 0
            return
        }
        let remapped = Double(magnitudePermille - Self.deadZonePermille)
            / Double(1000 - Self.deadZonePermille)
        let screenUnitX = Double(dx / distance)
        // Point space is y-down; screen y-up is `-dy`.
        let screenUnitY = Double(-dy / distance)

        let dirX: Double
        let dirY: Double
        if rotatesTo25DWorld {
            let world = WorldProjection.toWorldDirection(screenUnitX: screenUnitX, screenUnitY: screenUnitY)
            dirX = world.wx
            dirY = world.wy
        } else {
            dirX = screenUnitX
            dirY = screenUnitY
        }

        moveX = Self.quantize(dirX * remapped)
        moveY = Self.quantize(dirY * remapped)
    }

    static func quantize(_ value: Double) -> Int16 {
        let scaled = (value * Double(maximum)).rounded(.toNearestOrAwayFromZero)
        return Int16(max(Double(-maximum), min(Double(maximum), scaled)))
    }
}

enum ControlHit {
    case none
    case stick
    case dodge
    case pause
}

struct ControlLayout {
    var stickCentre: CGPoint
    var stickRadius: CGFloat
    var stickZone: CGRect
    var dodgeRect: CGRect
    var pauseRect: CGRect

    func stickZoneContains(_ point: CGPoint) -> Bool { stickZone.contains(point) }
    func dodgeContains(_ point: CGPoint) -> Bool { dodgeRect.contains(point) }
    func pauseContains(_ point: CGPoint) -> Bool { pauseRect.contains(point) }

    static let empty = ControlLayout(
        stickCentre: .zero,
        stickRadius: 0,
        stickZone: .zero,
        dodgeRect: .zero,
        pauseRect: .zero
    )

    static func make(projector: HUDProjector, handedness: Handedness) -> ControlLayout {
        func rect(_ element: HUDElement) -> CGRect {
            let mapped = projector.mappedControl(element.topLeftReferenceRect(handedness: handedness))
            return CGRect(
                x: CGFloat(mapped.x),
                y: CGFloat(mapped.y),
                width: CGFloat(mapped.width),
                height: CGFloat(mapped.height)
            )
        }
        let stick = rect(.stick)
        let dodge = rect(.dodge)
        let safeWidth = CGFloat(projector.safeWidth)
        let safeHeight = CGFloat(projector.safeHeight)

        let zoneTop = safeHeight * 0.30
        let zone = handedness == .right
            ? CGRect(x: 0, y: zoneTop, width: safeWidth / 2, height: safeHeight - zoneTop)
            : CGRect(x: safeWidth / 2, y: zoneTop, width: safeWidth / 2, height: safeHeight - zoneTop)

        return ControlLayout(
            stickCentre: CGPoint(x: stick.midX, y: stick.midY),
            stickRadius: stick.width / 2,
            stickZone: zone.intersection(CGRect(x: 0, y: 0, width: safeWidth, height: safeHeight)),
            dodgeRect: dodge,
            pauseRect: rect(.pause)
        )
    }
}
