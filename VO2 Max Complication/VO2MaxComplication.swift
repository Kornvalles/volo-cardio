import WidgetKit
import SwiftUI

struct VO2Entry: TimelineEntry {
    let date: Date
    let value: Double?
    let level: FitnessLevel?
    /// Ring position 0…1 across the five bands, for gauge-style faces.
    let gaugeFraction: Double
    /// Recent history for the rectangular sparkline, oldest first.
    let history: [Double]
    /// Whether Volo Premium is active. The small circular face is always free;
    /// the corner, rectangular, and inline faces show a locked state without it.
    let isPremium: Bool

    static func placeholder(value: Double?, isPremium: Bool = true) -> VO2Entry {
        VO2Entry(date: Date(), value: value, level: value.map { _ in .aboveAverage },
                 gaugeFraction: 0.66, history: [46.9, 47.2, 47.0, 47.7, 48.0, 48.2],
                 isPremium: isPremium)
    }
}

struct VO2Provider: TimelineProvider {
    func placeholder(in context: Context) -> VO2Entry {
        .placeholder(value: 48.2)
    }

    func getSnapshot(in context: Context, completion: @escaping (VO2Entry) -> Void) {
        WidgetHealth.snapshot(completion: completion)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VO2Entry>) -> Void) {
        WidgetHealth.snapshot { entry in
            // VO2 Max updates infrequently (after outdoor workouts), so refresh a few times a day.
            let next = Calendar.current.date(byAdding: .hour, value: 3, to: Date()) ?? Date().addingTimeInterval(3 * 3600)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }
}

struct VO2ComplicationEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VO2Entry

    private var wholeText: String {
        guard let v = entry.value else { return "--" }
        return String(Int(v.rounded()))
    }

    private var decimalText: String {
        entry.value.map { String(format: "%.1f", $0) } ?? "--"
    }

    /// One spoken summary of the reading for VoiceOver on the graphic faces.
    private var accessibilityText: String {
        guard let v = entry.value else { return "VO₂ Max, no reading" }
        let reading = v.formatted(.number.precision(.fractionLength(1)))
        if let level = entry.level {
            return "VO₂ Max \(reading), \(level.name)"
        }
        return "VO₂ Max \(reading)"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            // The small circular face is free.
            circular
        case .accessoryCorner:
            if entry.isPremium { corner } else { lockedCorner }
        case .accessoryRectangular:
            if entry.isPremium { rectangular } else { lockedRectangular }
        case .accessoryInline:
            if entry.isPremium {
                Label("VO₂ \(decimalText) · \(entry.level?.compactName ?? "No reading")",
                      systemImage: "heart.fill")
            } else {
                Label("VO₂ Premium — subscribe in Volo", systemImage: "lock.fill")
            }
        default:
            Text(decimalText)
        }
    }

    // MARK: - Locked (non-circular Premium faces)

    private var lockedCorner: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .widgetAccentable()
            .widgetLabel("Volo Premium")
    }

    private var lockedRectangular: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 2) {
                Text("Volo Premium")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Subscribe to unlock")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.label(0.5))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Circular: 270° edge gauge with the whole number filling the dial

    private var circular: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .trim(from: 0, to: 270.0 / 360.0)
                    .stroke(Theme.white(0.12), style: StrokeStyle(lineWidth: s * 0.08, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(s * 0.04)
                Circle()
                    .trim(from: 0, to: 270.0 / 360.0 * entry.gaugeFraction)
                    .stroke(Theme.levelColor(for: entry.gaugeFraction),
                            style: StrokeStyle(lineWidth: s * 0.08, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(s * 0.04)
                    // The fill takes the reading's band color (red→green ramp),
                    // matching the app ring's tip. On a tinted watch face it
                    // instead inherits the face's bright tint; the track circle
                    // above stays in the dimmer companion tint.
                    .widgetAccentable()
                // Single large number filling the dial — the tiny "VO₂" caption
                // was illegible at this size and only shrank the reading.
                Text(wholeText)
                    .font(.system(size: s * 0.5, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, s * 0.18)
                    .widgetAccentable()
            }
            .frame(width: s, height: s)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // MARK: - Corner: number + caption, arc gauge along the corner

    private var corner: some View {
        VStack(spacing: 0) {
            Text(decimalText)
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .widgetAccentable()
            Text("VO₂ MAX")
                .font(.system(size: 7))
                .tracking(0.3)
                .foregroundStyle(Theme.label(0.5))
        }
        .widgetLabel {
            Gauge(value: entry.gaugeFraction, in: 0...1) {
                Text("VO₂ Max")
            }
            .tint(Theme.levelColor(for: entry.gaugeFraction))
        }
        .accessibilityLabel(accessibilityText)
    }

    // MARK: - Rectangular: header row, big number, sparkline

    private var rectangular: some View {
        VStack(spacing: 0) {
            HStack {
                (Text("VO").font(.system(size: 11, weight: .bold))
                    + Text("2").font(.system(size: 9, weight: .bold)).baselineOffset(-1)
                    + Text(" MAX").font(.system(size: 11, weight: .bold)))
                    .tracking(11 * 0.1)
                    .foregroundStyle(Theme.accent)
                    .widgetAccentable()
                Spacer()
                Text(entry.level?.compactName ?? "No reading")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.label(0.45))
            }
            Spacer(minLength: 2)
            HStack(alignment: .bottom) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(decimalText)
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .widgetAccentable()
                    Text("ml/kg·min")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.label(0.45))
                }
                Spacer()
                sparkline
                    .frame(width: 56, height: 26)
                    .accessibilityHidden(true)
                    .widgetAccentable()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var sparkline: some View {
        if entry.history.count >= 2 {
            GeometryReader { geo in
                let pts = sparkPoints(in: geo.size)
                ZStack {
                    ChartPath.line(through: pts)
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    if let last = pts.last {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 5, height: 5)
                            .position(last)
                    }
                }
            }
        }
    }

    private func sparkPoints(in size: CGSize) -> [CGPoint] {
        let values = entry.history
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let span = max(maxV - minV, 0.1)
        let n = values.count
        return values.enumerated().map { i, v in
            CGPoint(x: 3 + CGFloat(i) * (size.width - 6) / CGFloat(n - 1),
                    y: 3 + CGFloat(1 - (v - minV) / span) * (size.height - 6))
        }
    }
}

struct VO2MaxComplication: Widget {
    let kind = "VO2MaxComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VO2Provider()) { entry in
            VO2ComplicationEntryView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("VO2 Max")
        .description("Your latest VO2 Max and cardio fitness level.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryInline,
            .accessoryRectangular,
            .accessoryCorner,
        ])
    }
}
