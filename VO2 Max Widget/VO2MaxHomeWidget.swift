import WidgetKit
import SwiftUI

struct HomeWidgetEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has synced a reading — the widget then asks the user
    /// to open Volo.
    let snapshot: WidgetSnapshot?
}

/// Reads the snapshot the app stored in the App Group; never touches HealthKit
/// (see `WidgetSnapshot` for why).
struct HomeWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HomeWidgetEntry {
        HomeWidgetEntry(date: Date(), snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (HomeWidgetEntry) -> Void) {
        // The gallery shows the design sample until there's a real reading.
        let snapshot = WidgetSnapshot.load() ?? (context.isPreview ? .sample : nil)
        completion(HomeWidgetEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeWidgetEntry>) -> Void) {
        // The app reloads the timeline whenever the reading changes, so the
        // only scheduled work is rolling "Today" → "Yesterday" over at midnight.
        let snapshot = WidgetSnapshot.load()
        let calendar = Calendar.current
        let now = Date()
        let midnights = (1...2).compactMap {
            calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now))
        }
        let entries = ([now] + midnights).map { HomeWidgetEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct HomeWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HomeWidgetEntry

    var body: some View {
        Group {
            if family == .systemSmall { small } else { medium }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// Small: just the ring, with the level name sitting in its bottom opening.
    private var small: some View {
        ZStack(alignment: .bottom) {
            HomeWidgetRing(value: entry.snapshot?.value, fill: entry.snapshot?.fillFraction ?? 0)
            Group {
                if let level = entry.snapshot?.level {
                    Text(level.name)
                        .foregroundStyle(Theme.levelColors[level.rawValue])
                        .widgetAccentable()
                } else {
                    Text("Open Volo")
                        .foregroundStyle(Theme.label(0.55))
                }
            }
            .font(.volo(12, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            HomeWidgetRing(value: entry.snapshot?.value, fill: entry.snapshot?.fillFraction ?? 0)
            VStack(alignment: .leading, spacing: 0) {
                kicker
                if let snapshot = entry.snapshot {
                    reading(snapshot)
                } else {
                    emptyState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var kicker: some View {
        HStack(spacing: 6) {
            Text("CARDIO FITNESS")
                .font(.volo(11, weight: .semibold))
                .tracking(11 * 0.14)
                .foregroundStyle(Theme.white(0.5))
            Spacer(minLength: 0)
            if let date = entry.snapshot?.sampleDate {
                Text(updatedText(for: date))
                    .font(.volo(11))
                    .foregroundStyle(Theme.label(0.45))
            }
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private func reading(_ snapshot: WidgetSnapshot) -> some View {
        Spacer(minLength: 6)
        if let level = snapshot.level {
            levelPill(level)
        }
        Spacer(minLength: 6)
        if let delta = snapshot.sixMonthDelta {
            trendLine(delta)
        }
        Spacer(minLength: 4)
        if snapshot.history.count >= 2 {
            HomeWidgetSparkline(values: snapshot.history)
                .frame(height: 30)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 0)
            Text("No reading yet")
                .font(.volo(15, weight: .semibold))
                .foregroundStyle(.white)
            Text("Open Volo to sync from Apple Health.")
                .font(.volo(13))
                .foregroundStyle(Theme.label(0.55))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func levelPill(_ level: FitnessLevel) -> some View {
        // Tinted to the reading's band, like Home's pill and the ring's tip.
        let color = Theme.levelColors[level.rawValue]
        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(level.name)
                .font(.volo(13, weight: .semibold))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 10)
        .background(color.opacity(0.14), in: Capsule())
        .widgetAccentable()
    }

    private func trendLine(_ delta: Double) -> some View {
        HStack(spacing: 5) {
            Image(systemName: delta >= 0 ? "arrow.up" : "arrow.down")
                .font(.volo(11, weight: .semibold))
                .foregroundStyle(Theme.trendColor(for: delta))
                .widgetAccentable()
            Text("\(delta >= 0 ? "Up" : "Down") \(abs(delta), format: .number.precision(.fractionLength(1))) over 6 months")
                .font(.volo(13))
                .monospacedDigit()
                .foregroundStyle(Theme.label(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    /// "Today" / "Yesterday" / "3 days ago", relative to the entry so the
    /// midnight entries roll it over without a reload.
    private func updatedText(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: entry.date) { return "Today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: entry.date),
           calendar.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: entry.date)
    }

    /// One spoken summary for VoiceOver, e.g. "Cardio fitness 48.2 VO₂ Max,
    /// Above Average, up 1.3 over 6 months, updated Today".
    private var accessibilityText: String {
        guard let snapshot = entry.snapshot else {
            return "Cardio fitness, no reading yet. Open Volo to sync from Apple Health."
        }
        var parts = ["Cardio fitness \(snapshot.value.formatted(.number.precision(.fractionLength(1)))) VO₂ Max"]
        if let level = snapshot.level { parts.append(level.name) }
        if let delta = snapshot.sixMonthDelta {
            parts.append("\(delta >= 0 ? "up" : "down") \(abs(delta).formatted(.number.precision(.fractionLength(1)))) over 6 months")
        }
        parts.append("updated \(updatedText(for: snapshot.sampleDate))")
        return parts.joined(separator: ", ")
    }
}

/// The app's Activity-ring style (`LevelRing`) drawn statically for the widget:
/// same 270° sweep, band gradient, and tinted glow, minus the pulse animation a
/// widget can't run.
struct HomeWidgetRing: View {
    let value: Double?
    let fill: Double

    private static let startAngle: Double = 135 // opening centered on the bottom
    private static let sweep: Double = 270.0 / 360.0

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let lineWidth = s * 0.085
            let tip = Theme.levelColor(for: fill)

            ZStack {
                Circle()
                    .trim(from: 0, to: Self.sweep)
                    .stroke(Theme.white(0.10),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(Self.startAngle))
                    .padding(lineWidth / 2)

                if value != nil {
                    Circle()
                        .fill(RadialGradient(colors: [tip.opacity(0.22), .clear],
                                             center: .center, startRadius: 0, endRadius: s * 0.3))
                        .frame(width: s * 0.6, height: s * 0.6)
                        .blur(radius: s * 0.04)

                    Circle()
                        .trim(from: 0, to: Self.sweep * fill)
                        .stroke(
                            AngularGradient(
                                gradient: Gradient(stops: Theme.levelGradientStops),
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(270)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(Self.startAngle))
                        .padding(lineWidth / 2)
                        .shadow(color: tip.opacity(0.45), radius: lineWidth * 0.4)
                        .widgetAccentable()
                }

                VStack(spacing: s * 0.02) {
                    Group {
                        if let value {
                            Text(value, format: .number.precision(.fractionLength(1)))
                        } else {
                            Text("--")
                        }
                    }
                    .font(.system(size: s * 0.28, weight: .semibold))
                    .tracking(s * 0.28 * -0.03)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)

                    Text("ml/kg·min")
                        .font(.system(size: max(9, s * 0.075)))
                        .foregroundStyle(Theme.label(0.5))
                }
                .frame(width: s * 0.66)
            }
            .frame(width: s, height: s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Six-month trend in the brand accent, matching the complication's sparkline
/// with a soft area fill underneath.
struct HomeWidgetSparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack {
                ChartPath.area(through: pts, baseline: geo.size.height)
                    .fill(LinearGradient(colors: [Theme.accent.opacity(0.28), Theme.accent.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
                ChartPath.line(through: pts)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let last = pts.last {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 6, height: 6)
                        .position(last)
                }
            }
            .widgetAccentable()
        }
    }

    private func points(in size: CGSize) -> [CGPoint] {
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

struct VO2MaxHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.widgetKind, provider: HomeWidgetProvider()) { entry in
            HomeWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("Cardio Fitness")
        .description("Your latest VO₂ Max, fitness level, and six-month trend.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    VO2MaxHomeWidget()
} timeline: {
    HomeWidgetEntry(date: .now, snapshot: .sample)
    HomeWidgetEntry(date: .now, snapshot: nil)
}

#Preview(as: .systemMedium) {
    VO2MaxHomeWidget()
} timeline: {
    HomeWidgetEntry(date: .now, snapshot: .sample)
    HomeWidgetEntry(date: .now, snapshot: nil)
}
