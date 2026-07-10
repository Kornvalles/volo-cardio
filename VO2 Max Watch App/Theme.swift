import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension Font {
    /// A design-spec point size that scales with the reader's Dynamic Type
    /// setting. On iOS the size runs through `UIFontMetrics` so the whole UI
    /// grows together; on watchOS (no `UIFontMetrics`) it falls back to the fixed
    /// size the tightly-packed glance is tuned for.
    static func volo(_ size: CGFloat, weight: Font.Weight = .regular,
                     relativeTo style: Font.TextStyle = .body) -> Font {
        #if canImport(UIKit)
        let base = UIFont.systemFont(ofSize: size, weight: weight.uiKit)
        return Font(UIFontMetrics(forTextStyle: style.uiKit).scaledFont(for: base))
        #else
        return .system(size: size, weight: weight)
        #endif
    }
}

#if canImport(UIKit)
private extension Font.Weight {
    var uiKit: UIFont.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .thin: return .thin
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        case .black: return .black
        default: return .regular
        }
    }
}

private extension Font.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .largeTitle: return .largeTitle
        case .title: return .title1
        case .title2: return .title2
        case .title3: return .title3
        case .headline: return .headline
        case .subheadline: return .subheadline
        case .callout: return .callout
        case .footnote: return .footnote
        case .caption: return .caption1
        case .caption2: return .caption2
        default: return .body
        }
    }
}
#endif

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
