import Foundation
import Combine

/// The custom-profile override that feeds the level calculation. By default the
/// classifier uses the age and biological sex read from HealthKit; when
/// `useManual` is on, the user's manually chosen values are substituted instead.
/// Choices persist across launches.
final class ProfileStore: ObservableObject {
    @Published var useManual: Bool { didSet { defaults.set(useManual, forKey: Keys.useManual) } }
    @Published var manualAge: Int { didSet { defaults.set(manualAge, forKey: Keys.manualAge) } }
    @Published var manualSexMale: Bool { didSet { defaults.set(manualSexMale, forKey: Keys.manualSexMale) } }

    /// Experimental: when on, the Trends AI insight is cached (so it loads
    /// instantly on revisit instead of re-running the on-device model) and gains
    /// a "regenerate" control. Off by default. See `InsightEngine`.
    @Published var cacheInsights: Bool { didSet { defaults.set(cacheInsights, forKey: Keys.cacheInsights) } }

    /// When on, Volo posts a local notification once a new VO₂ Max reading
    /// lands in Health. Off by default and opt-in from Profile — notification
    /// permission is only requested at the moment the user asks for this, not
    /// at first launch. Read from `UserDefaults` directly by
    /// `HealthBackgroundMonitor`, which runs on background relaunches where no
    /// `ProfileStore` instance exists.
    @Published var notifyNewReadings: Bool { didSet { defaults.set(notifyNewReadings, forKey: Keys.notifyNewReadings) } }

    private let defaults: UserDefaults
    private enum Keys {
        static let useManual = "profile.useManual"
        static let manualAge = "profile.manualAge"
        static let manualSexMale = "profile.manualSexMale"
        static let cacheInsights = "experimental.cacheInsights"
        /// Also read by `HealthBackgroundMonitor` — keep the two in sync.
        static let notifyNewReadings = "notifications.newReadings"
    }

    /// The notification preference, readable without building a `ProfileStore`
    /// (a background relaunch has no view hierarchy and no injected store).
    static var notifyNewReadingsEnabled: Bool {
        UserDefaults.standard.bool(forKey: Keys.notifyNewReadings)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.useManual = defaults.bool(forKey: Keys.useManual)
        let storedAge = defaults.integer(forKey: Keys.manualAge)
        self.manualAge = storedAge == 0 ? 42 : storedAge
        self.manualSexMale = defaults.object(forKey: Keys.manualSexMale) as? Bool ?? true
        self.cacheInsights = defaults.bool(forKey: Keys.cacheInsights)   // default off
        self.notifyNewReadings = defaults.bool(forKey: Keys.notifyNewReadings)   // default off
    }

    /// Age used for classification, honoring the manual override.
    func effectiveAge(healthAge: Int) -> Int { useManual ? manualAge : healthAge }

    /// Biological sex used for classification, honoring the manual override.
    func effectiveSex(healthSex: Biosex) -> Biosex {
        useManual ? (manualSexMale ? .male : .female) : healthSex
    }

    /// The manual override, or nil when classification uses Health's values.
    /// Mirrored to the watch by `WatchSubscriptionBridge`.
    var manualOverride: ProfileOverride? {
        useManual ? ProfileOverride(age: manualAge, sex: manualSexMale ? .male : .female) : nil
    }
}
