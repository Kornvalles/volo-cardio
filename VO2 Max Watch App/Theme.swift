import SwiftUI

/// Design tokens from the Volo design canvas ("VO2 Max.dc.html").
/// One accent color everywhere; pure black surfaces; SF Pro type.
enum Theme {
    /// Apple green — #30D158.
    static let accent = Color(red: 48 / 255, green: 209 / 255, blue: 88 / 255)

    /// Secondary label tone — rgba(235, 235, 245, opacity).
    static func label(_ opacity: Double) -> Color {
        Color(red: 235 / 255, green: 235 / 255, blue: 245 / 255).opacity(opacity)
    }

    /// White at an opacity — rgba(255, 255, 255, opacity).
    static func white(_ opacity: Double) -> Color {
        Color.white.opacity(opacity)
    }

    /// Opacity ramp for ring segments at or below the active level, brightest at
    /// the active segment: active, then 0.72, 0.54, 0.38, 0.28 going down.
    private static let segmentRamp: [Double] = [1.0, 0.72, 0.54, 0.38, 0.28]

    /// Color for ring segment `index` when the user's level is `active`:
    /// accent with a falling opacity ramp up to the active segment, then
    /// faint white for segments not yet reached.
    static func segmentColor(index: Int, active: Int) -> Color {
        guard index <= active else { return white(0.07) }
        return accent.opacity(segmentRamp[min(active - index, segmentRamp.count - 1)])
    }
}

/// Smoothed chart paths matching the design's Catmull-Rom-style interpolation
/// (control points at ±(next − previous) / 6).
enum ChartPath {
    static func line(through points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 1 else { return path }
        path.move(to: points[0])
        for i in 0 ..< points.count - 1 {
            let p0 = i > 0 ? points[i - 1] : points[i]
            let p1 = points[i]
            let p2 = points[i + 1]
            let p3 = i + 2 < points.count ? points[i + 2] : p2
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    static func area(through points: [CGPoint], baseline: CGFloat) -> Path {
        var path = line(through: points)
        guard let last = points.last, let first = points.first else { return path }
        path.addLine(to: CGPoint(x: last.x, y: baseline))
        path.addLine(to: CGPoint(x: first.x, y: baseline))
        path.closeSubpath()
        return path
    }
}
