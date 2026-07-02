import WidgetKit
import SwiftUI

struct VO2Entry: TimelineEntry {
    let date: Date
    let value: Double?
    let level: FitnessLevel?
    let median: Double?
    let domainMax: Double

    static func placeholder(value: Double?) -> VO2Entry {
        VO2Entry(date: Date(), value: value, level: value.map { _ in .aboveAverage }, median: 42, domainMax: 60)
    }
}

struct VO2Provider: TimelineProvider {
    func placeholder(in context: Context) -> VO2Entry {
        VO2Entry(date: Date(), value: 42.0, level: .aboveAverage, median: 42, domainMax: 60)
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

    private var valueText: String {
        guard let v = entry.value else { return "--" }
        return String(Int(v.rounded()))
    }

    private var tint: Color { entry.level?.color ?? .gray }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(max(entry.value ?? 0, 0), entry.domainMax), in: 0...entry.domainMax) {
                Text("VO2")
            } currentValueLabel: {
                Text(valueText)
                    .minimumScaleFactor(0.6)
            }
            .gaugeStyle(.accessoryCircular)
            .tint(tint)

        case .accessoryInline:
            Label {
                Text(entry.value == nil ? "VO2 Max --" : "VO2 Max \(valueText)")
            } icon: {
                Image(systemName: "lungs.fill")
            }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("VO2 MAX")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(entry.value.map { String(format: "%.1f", $0) } ?? "--")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(tint)
                    Text("mL/kg/min")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                if let level = entry.level {
                    Text(level.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tint)
                } else {
                    Text("No reading yet")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

        case .accessoryCorner:
            Text(valueText)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .widgetLabel {
                    Gauge(value: min(max(entry.value ?? 0, 0), entry.domainMax), in: 0...entry.domainMax) {
                        Text("VO2 Max")
                    }
                    .tint(tint)
                }

        default:
            Text(valueText)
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
