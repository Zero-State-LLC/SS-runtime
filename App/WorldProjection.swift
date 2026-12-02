import CoreGraphics
import SurveillanceCore

/// Authoritative world-to-screen and screen-to-world 2.5D projection (`visual-language-002`,
/// `arena-presentation-001`): `+45°` ground rotation followed by `0.5` Y-scale.
enum WorldProjection {
    static let invSqrt2: CGFloat = CGFloat(0.5.squareRoot())
    static let invSqrt2Double: Double = 0.5.squareRoot()
    static let groundRotationRadians: CGFloat = .pi / 4
    static let groundYScale: CGFloat = 0.5

    /// Maps authoritative world `(x, y)` to 2.5D projected scene coordinates.
    static func toScreen(worldX x: CGFloat, worldY y: CGFloat) -> CGPoint {
        CGPoint(
            x: (x - y) * invSqrt2,
            y: (x + y) * invSqrt2 * groundYScale
        )
    }

    static func toScreen(_ point: CGPoint) -> CGPoint {
        toScreen(worldX: point.x, worldY: point.y)
    }

    /// Magnitude-preserving `-45°` inverse rotation from screen-space stick
    /// deflection `(ux, uy)` (y-up) to world-space command unit vector `(wx, wy)`.
    /// Pushing pure `+X` right on screen yields `(+√0.5, -√0.5)` in world space,
    /// which projects to `(+1, 0)` on screen; pushing pure `+Y` up yields
    /// `(+√0.5, +√0.5)`, which projects to `(0, +0.5)` straight up on screen.
    static func toWorldDirection(screenUnitX ux: Double, screenUnitY uy: Double) -> (wx: Double, wy: Double) {
        (
            wx: (ux + uy) * invSqrt2Double,
            wy: (-ux + uy) * invSqrt2Double
        )
    }

    /// Monotonic depth tie-breaker in `[-0.25, +0.25]` from world `(x, y)`:
    /// lower `x + y` (lower projected screen `Y`, closer to viewer) draws in front
    /// (larger `zPosition`).
    static func depthOffset(worldX x: CGFloat, worldY y: CGFloat) -> CGFloat {
        let sum = max(-512, min(4600, x + y))
        return 0.25 - (sum / 4600.0) * 0.45
    }
}

extension CGPoint {
    init(q8: VecQ8) {
        self.init(
            x: CGFloat(q8.x.raw) / CGFloat(Q8.scale),
            y: CGFloat(q8.y.raw) / CGFloat(Q8.scale)
        )
    }
}
