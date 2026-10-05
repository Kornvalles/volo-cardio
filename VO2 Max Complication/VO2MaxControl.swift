import WidgetKit
import SwiftUI
import AppIntents

/// A control for Control Center, the Smart Stack, and the Action button that
/// shows the latest reading and opens Volo when tapped.
@available(watchOS 26.0, *)
struct VO2MaxControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "VO2MaxControl", provider: Provider()) { entry in
            ControlWidgetButton(action: OpenVoloIntent()) {
                Label("VO₂ Max", systemImage: "heart.fill")
                Text(Self.valueText(for: entry))
            }
            .tint(Theme.accent)
        }
        .displayName("VO2 Max")
        .description("See your latest VO2 Max and open Volo.")
    }

    /// The number is free (like the circular face); the level name is Premium,
    /// matching the inline face.
    static func valueText(for entry: VO2Entry) -> String {
        guard let value = entry.value else { return "No reading" }
        let reading = String(format: "%.1f", value)
        if entry.isPremium, let level = entry.level {
            return "\(reading) · \(level.compactName)"
        }
        return reading
    }

    struct Provider: ControlValueProvider {
        var previewValue: VO2Entry { .placeholder(value: 48.2) }

        func currentValue() async throws -> VO2Entry {
            await withCheckedContinuation { continuation in
                WidgetHealth.snapshot { continuation.resume(returning: $0) }
            }
        }
    }
}
