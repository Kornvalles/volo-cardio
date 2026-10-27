import SwiftUI
import WidgetKit

/// Keeps the home-screen widget's `WidgetSnapshot` in step with the app.
///
/// Two writers feed it: `syncsHomeWidget()` while the app is running, and
/// `HealthBackgroundMonitor` when background delivery wakes the app for a new
/// reading with no UI built.
enum WidgetSync {
    /// Stores the snapshot and reloads the widget — only when it changed, since
    /// background reloads count against the widget's refresh budget.
    static func store(_ snapshot: WidgetSnapshot?) {
        guard let snapshot, snapshot.save() else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshot.widgetKind)
    }

    static func snapshot(health: HealthKitManager, profile: ProfileStore) -> WidgetSnapshot? {
        guard let value = health.latestVO2Max, let date = health.latestSampleDate else { return nil }
        return WidgetSnapshot.make(value: value, date: date,
                                   history: health.history.map { (date: $0.date, value: $0.value) },
                                   sex: profile.effectiveSex(healthSex: health.biologicalSex),
                                   age: profile.effectiveAge(healthAge: health.age))
    }
}

private struct HomeWidgetSync: ViewModifier {
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore

    func body(content: Content) -> some View {
        content.onChange(of: WidgetSync.snapshot(health: health, profile: profile), initial: true) { _, snapshot in
            WidgetSync.store(snapshot)
        }
    }
}

extension View {
    /// Mirrors the current reading (with the Profile override) into the
    /// home-screen widget whenever it changes. Needs `HealthKitManager` and
    /// `ProfileStore` in the environment.
    func syncsHomeWidget() -> some View {
        modifier(HomeWidgetSync())
    }
}
