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

    /// Per-band ring colors — a red → orange → yellow → green ramp running from
    /// the lowest fitness band to the highest. Indexed by `FitnessLevel.rawValue`
    /// (0…4). Feeds the Activity-ring gradient and the reading's glow so the ring
    /// shifts hue with where the reading sits across the five bands.
    static let levelColors: [Color] = [
        Color(red: 255 / 255, green: 59 / 255, blue: 48 / 255),   // low — red     #FF3B30
        Color(red: 255 / 255, green: 149 / 255, blue: 0 / 255),   // orange        #FF9500
        Color(red: 255 / 255, green: 214 / 255, blue: 10 / 255),  // yellow        #FFD60A
        Color(red: 156 / 255, green: 219 / 255, blue: 51 / 255),  // yellow-green  #9CDB33
        accent,                                                   // high — green  #30D158
    ]

    /// The ring's angular-gradient stops: red at the arc start (lowest band)
    /// through to green at the end (highest band), spread evenly across the sweep.
    static var levelGradientStops: [Gradient.Stop] {
        let last = Double(levelColors.count - 1)
        return levelColors.enumerated().map { index, color in
            Gradient.Stop(color: color, location: Double(index) / last)
        }
    }

    /// The band color for a reading at `fraction` (0…1 across all five bands) —
    /// used for the ring's glow so it matches the color at the arc's tip.
    static func levelColor(for fraction: Double) -> Color {
        let clamped = min(max(fraction, 0), 1)
        let index = min(Int(clamped * Double(levelColors.count)), levelColors.count - 1)
        return levelColors[index]
    }

    /// Color for a trend arrow or delta: the accent when VO₂ Max is holding or
    /// rising, the orange band color when it's falling — so a decline doesn't
    /// read as good news at a glance.
    static func trendColor(for delta: Double) -> Color {
        delta >= 0 ? accent : levelColors[1]
    }

    /// Secondary label tone — rgba(235, 235, 245, opacity).
    static func label(_ opacity: Double) -> Color {
        Color(red: 235 / 255, green: 235 / 255, blue: 245 / 255).opacity(opacity)
    }

    /// White at an opacity — rgba(255, 255, 255, opacity).
    static func white(_ opacity: Double) -> Color {
        Color.white.opacity(opacity)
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
