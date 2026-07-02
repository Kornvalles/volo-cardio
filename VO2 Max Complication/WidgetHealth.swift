import Foundation
import HealthKit

/// Reads a single VO2 Max snapshot (latest value + demographics) for the complication.
///
/// The complication is an extension of the main app, so it shares the app's HealthKit
/// authorization — no separate permission prompt is needed here. If the app hasn't been
/// authorized yet, the query simply returns a nil value and the complication shows "--".
enum WidgetHealth {
    static let store = HKHealthStore()
    private static let vo2Unit = HKUnit(from: "ml/(kg*min)")

    static func snapshot(completion: @escaping (VO2Entry) -> Void) {
        guard HKHealthStore.isHealthDataAvailable() else {
            completion(.placeholder(value: nil))
            return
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

        let bands = VO2MaxClassifier.bands(for: sex, age: age)
        let domainMax = (bands[2].upperBound ?? 50) * 1.2
        let median = VO2MaxClassifier.researchMedian(for: sex, age: age)

        let type = HKQuantityType.quantityType(forIdentifier: .vo2Max)!
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
            let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: vo2Unit)
            let level = value.map { VO2MaxClassifier.level(for: $0, sex: sex, age: age) }
            completion(VO2Entry(date: Date(), value: value, level: level, median: median, domainMax: domainMax))
        }
        store.execute(query)
    }
}
