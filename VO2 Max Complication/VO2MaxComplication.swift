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

    static func placeholder(value: Double?) -> VO2Entry {
        VO2Entry(date: Date(), value: value, level: value.map { _ in .aboveAverage },
                 gaugeFraction: 0.66, history: [46.9, 47.2, 47.0, 47.7, 48.0, 48.2])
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

    var body: some View {
        switch family {
        case .accessoryCircular:
            circular
        case .accessoryCorner:
            corner
        case .accessoryRectangular:
            rectangular
        case .accessoryInline:
            Label("VO₂ \(decimalText) · \(entry.level?.compactName ?? "No reading")",
                  systemImage: "heart.fill")
        default:
            Text(decimalText)
        }
    }

    // MARK: - Circular: 270° edge gauge with VO₂ + whole number inside

    private var circular: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .trim(from: 0, to: 270.0 / 360.0)
                    .stroke(Theme.white(0.12), style: StrokeStyle(lineWidth: s * 0.067, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(s * 0.034)
                Circle()
                    .trim(from: 0, to: 270.0 / 360.0 * entry.gaugeFraction)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: s * 0.067, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(s * 0.034)
                VStack(spacing: 0) {
                    (Text("VO").font(.system(size: s * 0.087, weight: .semibold))
                        + Text("2").font(.system(size: s * 0.074, weight: .semibold)).baselineOffset(-1))
                        .foregroundStyle(Theme.label(0.55))
                    Text(wholeText)
                        .font(.system(size: s * 0.29, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
            }
            .frame(width: s, height: s)
        }
    }

    // MARK: - Corner: number + caption, arc gauge along the corner

    private var corner: some View {
        VStack(spacing: 0) {
            Text(decimalText)
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            Text("VO₂ MAX")
                .font(.system(size: 7))
                .tracking(0.3)
                .foregroundStyle(Theme.label(0.5))
        }
        .widgetLabel {
            Gauge(value: entry.gaugeFraction, in: 0...1) {
                Text("VO₂ Max")
            }
            .tint(Theme.accent)
        }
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
                    Text("ml/kg·min")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.label(0.45))
                }
                Spacer()
                sparkline
                    .frame(width: 56, height: 26)
            }
        }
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
