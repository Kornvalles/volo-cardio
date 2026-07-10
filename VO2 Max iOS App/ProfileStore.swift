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

    private let defaults: UserDefaults
    private enum Keys {
        static let useManual = "profile.useManual"
        static let manualAge = "profile.manualAge"
        static let manualSexMale = "profile.manualSexMale"
        static let cacheInsights = "experimental.cacheInsights"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.useManual = defaults.bool(forKey: Keys.useManual)
        let storedAge = defaults.integer(forKey: Keys.manualAge)
        self.manualAge = storedAge == 0 ? 42 : storedAge
        self.manualSexMale = defaults.object(forKey: Keys.manualSexMale) as? Bool ?? true
        self.cacheInsights = defaults.bool(forKey: Keys.cacheInsights)   // default off
    }

    /// Age used for classification, honoring the manual override.
    func effectiveAge(healthAge: Int) -> Int { useManual ? manualAge : healthAge }

    /// Biological sex used for classification, honoring the manual override.
    func effectiveSex(healthSex: Biosex) -> Biosex {
        useManual ? (manualSexMale ? .male : .female) : healthSex
    }
}
