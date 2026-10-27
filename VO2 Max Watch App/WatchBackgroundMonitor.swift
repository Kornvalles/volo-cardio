import Foundation
import HealthKit
import WatchKit
import WidgetKit

/// Background VO₂ Max observation on the watch, so the complication picks up a
/// new reading when it lands instead of on its next scheduled refresh (up to
/// three hours later — `VO2Provider`'s refresh policy).
///
/// The watch counterpart of the phone's `HealthBackgroundMonitor`, minus the
/// notification: the phone owns that, so the user is only told once.
@MainActor
final class WatchBackgroundMonitor {
    static let shared = WatchBackgroundMonitor()

    private let healthStore = HKHealthStore()
    private var started = false
    private var observer: HKObserverQuery?

    /// End date of the newest reading the complication was last reloaded for.
    /// An observer also fires once on registration and on edits/deletions, so
    /// only an actually-new reading spends the widget reload budget.
    private static let lastReloadedSampleKey = "complication.lastReloadedSampleDate"

    private var vo2Type: HKQuantityType { HKQuantityType(.vo2Max) }

    private init() {}

    /// Register the observer. Must be called from `applicationDidFinishLaunching`:
    /// a background relaunch builds no UI, so an observer registered from a
    /// view's `.onAppear` would never exist to receive the update.
    func start() {
        guard !started, HKHealthStore.isHealthDataAvailable() else { return }
        started = true

        let query = HKObserverQuery(sampleType: vo2Type, predicate: nil) { [weak self] _, completionHandler, _ in
            // Complete after the work, not before — see HealthBackgroundMonitor.
            Task {
                await self?.reloadIfNewReading()
                completionHandler()
            }
        }
        observer = query
        healthStore.execute(query)

        healthStore.enableBackgroundDelivery(for: vo2Type, frequency: .hourly) { success, error in
            #if DEBUG
            if !success {
                print("[Volo] watch background delivery failed: "
                      + (error?.localizedDescription ?? "unknown error"))
            }
            #endif
        }
    }

    private func reloadIfNewReading() async {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: vo2Type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        guard let sample = try? await descriptor.result(for: healthStore).first else { return }

        let defaults = UserDefaults.standard
        if let last = defaults.object(forKey: Self.lastReloadedSampleKey) as? Date,
           sample.endDate <= last {
            return
        }
        defaults.set(sample.endDate, forKey: Self.lastReloadedSampleKey)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Exists solely to get `WatchBackgroundMonitor.start()` onto the launch path —
/// the watch twin of `PhoneAppDelegate`.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        WatchBackgroundMonitor.shared.start()
    }
}
