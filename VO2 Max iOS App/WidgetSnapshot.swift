import Foundation

/// The reading the iPhone home-screen widget draws, handed over from the app
/// through the shared App Group.
///
/// **Why the widget doesn't read HealthKit itself.** The Health store is
/// data-protected while the phone is locked — which is when most widget
/// timeline refreshes run — so a direct read would leave the widget on "--"
/// for much of the day. The level also has to honor the Profile age/sex
/// override (`ProfileStore`), which only the app knows. So the app computes
/// everything here and the widget just renders it.
///
/// Compiled into the phone app and the widget extension (see `project.yml`).
struct WidgetSnapshot: Codable, Equatable {
    /// Latest VO₂ Max reading, ml/kg·min.
    let value: Double
    /// When that reading was taken.
    let sampleDate: Date
    /// `FitnessLevel.rawValue` of the reading, after the profile override.
    let levelRaw: Int
    /// Overall 0…1 ring fill across the five bands — same normalization as
    /// `LevelRing` and the watch ring.
    let fillFraction: Double
    /// Change over the trailing six months, or nil without enough history.
    let sixMonthDelta: Double?
    /// Downsampled six-month history for the sparkline, oldest first.
    let history: [Double]

    var level: FitnessLevel? { FitnessLevel(rawValue: levelRaw) }

    /// Same group the watch targets share for `PremiumCache`.
    static let appGroupID = "group.com.kornval.volo"
    /// Widget kind, used by the app to reload just this widget's timeline.
    static let widgetKind = "VO2MaxHomeWidget"

    private static let key = "widgetSnapshot"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    /// The last snapshot the app stored, or nil before the first sync.
    static func load() -> WidgetSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Stores the snapshot. Returns whether it differs from what was stored, so
    /// callers only spend a timeline reload when something changed.
    @discardableResult
    func save() -> Bool {
        guard Self.load() != self, let data = try? JSONEncoder().encode(self) else { return false }
        Self.defaults.set(data, forKey: Self.key)
        return true
    }

    /// Builds a snapshot from a reading and its full history (ascending), using
    /// the effective sex/age — callers apply the Profile override first.
    static func make(value: Double, date: Date, history: [(date: Date, value: Double)],
                     sex: Biosex, age: Int) -> WidgetSnapshot {
        let pos = VO2MaxClassifier.ringPosition(for: value, sex: sex, age: age)
        // Same six-month window and delta rule as Home's trend line.
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
        let window = history.filter { $0.date >= cutoff }.map(\.value)
        let delta = window.count >= 2 ? window[window.count - 1] - window[0] : nil
        return WidgetSnapshot(value: value, sampleDate: date,
                              levelRaw: VO2MaxClassifier.level(for: value, sex: sex, age: age).rawValue,
                              fillFraction: (Double(pos.level.rawValue) + pos.fraction) / 5,
                              sixMonthDelta: delta, history: downsample(window, to: 24))
    }

    /// Keep at most `target` evenly spaced points so the sparkline stays smooth.
    private static func downsample(_ values: [Double], to target: Int) -> [Double] {
        guard values.count > target, target >= 2 else { return values }
        return (0..<target).map { i in
            values[Int((Double(i) * Double(values.count - 1) / Double(target - 1)).rounded())]
        }
    }

    /// Design sample state (matches `-mockHealth 1`) for the widget gallery.
    static var sample: WidgetSnapshot {
        let values = [46.9, 47.2, 47.0, 47.7, 48.0, 48.1, 48.2]
        let history = values.enumerated().map { i, v in
            (date: Calendar.current.date(byAdding: .month, value: i - (values.count - 1), to: Date()) ?? Date(),
             value: v)
        }
        return make(value: 48.2, date: Date(), history: history, sex: .male, age: 34)
    }
}
