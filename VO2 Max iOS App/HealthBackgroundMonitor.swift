import Foundation
import HealthKit
import UserNotifications
import UIKit

/// Background HealthKit observation, and the "new reading" notification.
///
/// **Phone-only on purpose.** `HealthKitManager` is compiled into the watch app
/// and the complication as well (see the shared-sources note in CLAUDE.md), so
/// posting notifications from there would fire on both devices and the user
/// would be told twice.
///
/// **What it observes.** VO₂ Max, not workouts. A workout finishing and a new
/// reading appearing are separate events at separate times — Apple only writes
/// a reading after a qualifying outdoor session, often with a lag, sometimes
/// not until the watch syncs. Notifying on workout completion would fire while
/// there is still nothing to report. Workouts are observed too, but only to
/// keep the Trends overlay fresh; they never trigger a notification.
///
/// **Delivery is best-effort.** iOS coalesces background delivery and in
/// practice caps most sample types near hourly regardless of the frequency
/// requested, so the copy promises "when it lands", never immediacy.
@MainActor
final class HealthBackgroundMonitor {
    static let shared = HealthBackgroundMonitor()

    /// Posted after a background wake updates readings, so a foreground UI can
    /// re-read without waiting for the next pull-to-refresh.
    ///
    /// `nonisolated` because the observer callbacks that post it run off the
    /// main actor; it is an immutable `Sendable` value, so reading it from any
    /// context is safe.
    nonisolated static let didUpdateNotification = Notification.Name("HealthBackgroundMonitor.didUpdate")

    private let healthStore = HKHealthStore()
    private let vo2Unit = HKUnit(from: "ml/(kg*min)")
    private var started = false
    private var observers: [HKObserverQuery] = []

    /// Last background-delivery failure, surfaced in DEBUG. The previous code
    /// discarded this entirely, which is why a missing entitlement looked like
    /// working code for so long.
    private(set) var backgroundDeliveryError: String?

    private enum Keys {
        /// End date of the most recent reading we have already notified about,
        /// so a re-delivery of the same sample stays silent.
        static let lastNotifiedSample = "notifications.lastNotifiedSampleDate"
    }

    private var vo2Type: HKQuantityType { HKQuantityType(.vo2Max) }

    private init() {}

    // MARK: - Registration

    /// Register observers. Must be called from `didFinishLaunchingWithOptions`.
    ///
    /// When HealthKit wakes a terminated app it relaunches it in the background
    /// with no UI, so an observer registered from a view's `.onAppear` would
    /// simply not exist to receive the update — the app would wake and do
    /// nothing. This is the bug that made background delivery look flaky.
    func start() {
        guard !started, HKHealthStore.isHealthDataAvailable() else { return }
        started = true

        observe(vo2Type) { [weak self] in
            await self?.handleNewReading()
        }
        // Workouts drive the Trends training overlay. Observed so the data does
        // not sit stale until the next pull-to-refresh — never to notify.
        observe(HKObjectType.workoutType()) {
            NotificationCenter.default.post(name: Self.didUpdateNotification, object: nil)
        }
    }

    private func observe(_ type: HKSampleType, work: @escaping @Sendable () async -> Void) {
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completionHandler, _ in
            // The completion handler must be called *after* the work, not
            // before: HealthKit hands out a short background window and
            // suspends the app once we complete. Completing early (the previous
            // behavior — the fetches were fire-and-forget) could suspend the app
            // mid-read, and repeatedly failing to finish makes HealthKit back
            // off and eventually stop delivering altogether.
            Task {
                await work()
                completionHandler()
            }
        }
        observers.append(query)
        healthStore.execute(query)

        healthStore.enableBackgroundDelivery(for: type, frequency: .immediate) { [weak self] success, error in
            guard !success else { return }
            Task { @MainActor in
                self?.backgroundDeliveryError = error?.localizedDescription ?? "unknown error"
                #if DEBUG
                print("[Volo] background delivery failed for \(type.identifier): "
                      + (error?.localizedDescription ?? "unknown error"))
                #endif
            }
        }
    }

    // MARK: - Notification permission

    /// Ask for notification permission. Called when the user turns the Profile
    /// toggle on — not at launch, so the prompt arrives with context.
    /// Returns whether notifications are usable afterwards.
    func requestNotificationPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    /// Treat the reading already in Health as notified. Call when the user turns
    /// alerts on: otherwise the observer's next run — including the one at every
    /// launch — announces a reading that may be weeks old as new.
    func markLatestReadingNotified() async {
        guard let sample = await latestVO2Sample() else { return }
        UserDefaults.standard.set(sample.endDate, forKey: Keys.lastNotifiedSample)
    }

    // MARK: - New reading

    private func handleNewReading() async {
        guard let sample = await latestVO2Sample() else { return }

        // Always let the UI know, even when notifications are off.
        NotificationCenter.default.post(name: Self.didUpdateNotification, object: nil)

        // A background relaunch builds no UI, so `syncsHomeWidget()` never runs
        // — refresh the home-screen widget from here instead.
        await updateWidget(with: sample)

        guard ProfileStore.notifyNewReadingsEnabled else { return }

        // Only notify once per sample. HealthKit can re-deliver the same update,
        // and an observer fires on any change to the type — including edits and
        // deletions — so a bare "something changed" is not enough.
        let defaults = UserDefaults.standard
        if let notified = defaults.object(forKey: Keys.lastNotifiedSample) as? Date,
           sample.endDate <= notified {
            return
        }
        defaults.set(sample.endDate, forKey: Keys.lastNotifiedSample)

        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return }

        await post(reading: sample.quantity.doubleValue(for: vo2Unit))
    }

    private func updateWidget(with latest: HKQuantitySample) async {
        let start = Calendar.current.date(byAdding: .month, value: -6, to: Date())
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: vo2Type,
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)],
            limit: nil)
        guard let samples = try? await descriptor.result(for: healthStore) else { return }
        let unit = vo2Unit
        let (sex, age) = effectiveDemographics()
        WidgetSync.store(WidgetSnapshot.make(
            value: latest.quantity.doubleValue(for: unit), date: latest.endDate,
            history: samples.map { (date: $0.endDate, value: $0.quantity.doubleValue(for: unit)) },
            sex: sex, age: age))
    }

    private func latestVO2Sample() async -> HKQuantitySample? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: vo2Type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        return try? await descriptor.result(for: healthStore).first
    }

    private func post(reading: Double) async {
        let content = UNMutableNotificationContent()
        content.title = "New cardio fitness reading"
        content.body = bodyText(for: reading)
        content.sound = .default

        let request = UNNotificationRequest(identifier: "volo.newReading.\(UUID().uuidString)",
                                            content: content,
                                            trigger: nil)   // deliver now
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// Phrase the reading, honoring the Profile age/sex override so the level
    /// named here matches what the app shows.
    private func bodyText(for reading: Double) -> String {
        let value = reading.formatted(.number.precision(.fractionLength(1)))
        guard let level = classifyLevel(for: reading) else {
            return "Your VO₂ Max is \(value) ml/kg·min."
        }
        return "Your VO₂ Max is \(value) — \(level.name)."
    }

    private func classifyLevel(for reading: Double) -> FitnessLevel? {
        let (sex, age) = effectiveDemographics()
        return VO2MaxClassifier.level(for: reading, sex: sex, age: age)
    }

    /// Health-reported sex and age with the Profile override applied.
    private func effectiveDemographics() -> (sex: Biosex, age: Int) {
        var age = 35
        var sex: Biosex = .male
        if let components = try? healthStore.dateOfBirthComponents(),
           let birthDate = Calendar.current.date(from: components),
           let years = Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year {
            age = years
        }
        if let healthSex = try? healthStore.biologicalSex().biologicalSex {
            if healthSex == .male { sex = .male } else if healthSex == .female { sex = .female }
        }
        let profile = ProfileStore()
        return (profile.effectiveSex(healthSex: sex), profile.effectiveAge(healthAge: age))
    }
}

// MARK: - App delegate

/// Exists solely to get `HealthBackgroundMonitor.start()` onto the launch path.
///
/// A SwiftUI `App`'s scene content is not guaranteed to be built on a
/// background relaunch (there is no UI to show), so `@StateObject` init and
/// `.onAppear` are both unreliable places to register a HealthKit observer.
/// `didFinishLaunchingWithOptions` always runs.
final class PhoneAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        HealthBackgroundMonitor.shared.start()
        return true
    }
}
