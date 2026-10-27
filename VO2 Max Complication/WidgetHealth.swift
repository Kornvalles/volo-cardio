import Foundation
import HealthKit

/// Reads a VO2 Max snapshot (latest value, demographics, recent history) for the complication.
///
/// The complication is an extension of the main app, so it shares the app's HealthKit
/// authorization — no separate permission prompt is needed here. If the app hasn't been
/// authorized yet, the query simply returns a nil value and the complication shows "--".
enum WidgetHealth {
    static let store = HKHealthStore()
    private static let vo2Unit = HKUnit(from: "ml/(kg*min)")

    static func snapshot(completion: @escaping (VO2Entry) -> Void) {
        // Entitlement drives whether the larger faces render; resolve it first,
        // then read Health.
        //
        // This deliberately does NOT ask StoreKit first. `currentEntitlements`
        // inside a widget extension reads only the watch's local transaction
        // store, which is normally empty when the subscription was bought on
        // the iPhone — that empty read used to be interpreted as "not
        // subscribed" and padlocked paying users. `PremiumCache` instead holds
        // what the phone (or the watch app) has authoritatively reported, and
        // fails open while nothing has.
        Task {
            var premium = PremiumCache.unlocksPaidFaces

            // If nobody has reported yet, StoreKit on this watch is still worth
            // a try — it can only promote us to unlocked, never lock us out.
            if PremiumCache.status == .unknown, await PremiumProduct.hasActiveEntitlement() {
                PremiumCache.status = .premium
                premium = true
            }

            completion(await readSnapshot(isPremium: premium))
        }
    }

    private static func readSnapshot(isPremium: Bool) async -> VO2Entry {
        guard HKHealthStore.isHealthDataAvailable() else {
            return .placeholder(value: nil, isPremium: isPremium)
        }

        var age = 35
        var sex: Biosex = .male
        if let comps = try? store.dateOfBirthComponents(),
           let birthDate = Calendar.current.date(from: comps),
           let years = Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year {
            age = years
        }
        if let s = try? store.biologicalSex().biologicalSex {
            if s == .male { sex = .male } else if s == .female { sex = .female }
        }
        // The phone's custom profile wins, as it does in the apps.
        if let override = ProfileOverrideCache.value {
            age = override.age
            sex = override.sex
        }

        let type = HKQuantityType(.vo2Max)
        // The latest reading has no date bound, matching the apps: a reading
        // older than the sparkline's window is still the user's current value.
        // (Taking it from the 6-month window showed "--" on the face while the
        // app still showed a number.)
        let latest = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        let start = Calendar.current.date(byAdding: .month, value: -6, to: Date())
        let recent = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type,
                                         predicate: HKQuery.predicateForSamples(withStart: start, end: nil))],
            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)],
            limit: nil)

        let value = (try? await latest.result(for: store))?.first?.quantity.doubleValue(for: vo2Unit)
        let values = ((try? await recent.result(for: store)) ?? []).map { $0.quantity.doubleValue(for: vo2Unit) }

        let level = value.map { VO2MaxClassifier.level(for: $0, sex: sex, age: age) }
        let fraction: Double
        if let value {
            let pos = VO2MaxClassifier.ringPosition(for: value, sex: sex, age: age)
            fraction = (Double(pos.level.rawValue) + pos.fraction) / 5
        } else {
            fraction = 0
        }
        return VO2Entry(date: Date(), value: value, level: level,
                        gaugeFraction: fraction, history: downsample(values, to: 12),
                        isPremium: isPremium)
    }

    /// Keep at most `target` evenly spaced points so the sparkline stays smooth.
    private static func downsample(_ values: [Double], to target: Int) -> [Double] {
        guard values.count > target, target >= 2 else { return values }
        return (0..<target).map { i in
            values[Int(round(Double(i) * Double(values.count - 1) / Double(target - 1)))]
        }
    }
}
