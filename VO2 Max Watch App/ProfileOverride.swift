import Foundation

/// The phone's custom profile (Profile → "Use a custom profile"), mirrored to
/// the watch so the watch glance and the complication classify a reading the
/// same way the phone does. Without it, a user with an override saw one level
/// on the phone and another on their wrist.
///
/// It travels in the same WCSession application context as the Premium flag
/// (`WatchSubscriptionBridge` → `PremiumBridge`) and, on the watch, lands in
/// the App Group via `ProfileOverrideCache` so the complication can read it.
struct ProfileOverride: Equatable {
    let age: Int
    let sex: Biosex

    private enum Key {
        static let enabled = "profileOverride"
        static let age = "profileAge"
        static let male = "profileSexMale"
    }

    /// Application-context entries for `override`; nil means "use Health's values".
    static func contextEntries(for override: ProfileOverride?) -> [String: Any] {
        guard let override else { return [Key.enabled: false] }
        return [Key.enabled: true, Key.age: override.age, Key.male: override.sex == .male]
    }

    /// Whether `context` says anything about the profile at all. A context sent
    /// before the phone has reported its profile carries only the Premium flag,
    /// and must not clear an override the watch already has.
    static func isDescribed(in context: [String: Any]) -> Bool {
        context[Key.enabled] is Bool
    }

    /// The override described by `context`, or nil for "use Health's values".
    init?(context: [String: Any]) {
        guard context[Key.enabled] as? Bool == true,
              let age = context[Key.age] as? Int,
              let male = context[Key.male] as? Bool else { return nil }
        self.init(age: age, sex: male ? .male : .female)
    }

    init(age: Int, sex: Biosex) {
        self.age = age
        self.sex = sex
    }
}

#if os(watchOS)
/// App Group–backed copy of the override, shared by the watch app and the
/// complication extension (two separate processes on the watch).
enum ProfileOverrideCache {
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: PremiumCache.appGroupID) ?? .standard
    }

    private enum Key {
        static let enabled = "profileOverride.enabled"
        static let age = "profileOverride.age"
        static let male = "profileOverride.male"
    }

    static var value: ProfileOverride? {
        get {
            let age = defaults.integer(forKey: Key.age)
            guard defaults.bool(forKey: Key.enabled), age > 0 else { return nil }
            return ProfileOverride(age: age, sex: defaults.bool(forKey: Key.male) ? .male : .female)
        }
        set {
            defaults.set(newValue != nil, forKey: Key.enabled)
            guard let newValue else { return }
            defaults.set(newValue.age, forKey: Key.age)
            defaults.set(newValue.sex == .male, forKey: Key.male)
        }
    }
}
#endif
