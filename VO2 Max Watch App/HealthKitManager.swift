import Foundation
import HealthKit
import Combine

struct VO2MaxPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

/// Reads VO2 Max ("Cardio Fitness") samples, date of birth, and biological sex from HealthKit.
final class HealthKitManager: ObservableObject {
    private let healthStore = HKHealthStore()
    private let vo2MaxUnit = HKUnit(from: "ml/(kg*min)")

    @Published var latestVO2Max: Double?
    @Published var latestSampleDate: Date?
    @Published var history: [VO2MaxPoint] = []
    @Published var age: Int = 35
    @Published var biologicalSex: Biosex = .male
    @Published var authorizationRequested = false
    @Published var authorizationError: String?

    // Manual profile override, editable in the app and persisted across launches.
    // When enabled, these values are used for level calculations instead of the Health-derived ones.
    @Published var useManualProfile: Bool = UserDefaults.standard.bool(forKey: "useManualProfile") {
        didSet { UserDefaults.standard.set(useManualProfile, forKey: "useManualProfile") }
    }
    @Published var manualAge: Int = (UserDefaults.standard.object(forKey: "manualAge") as? Int) ?? 35 {
        didSet { UserDefaults.standard.set(manualAge, forKey: "manualAge") }
    }
    @Published var manualSexIsMale: Bool = (UserDefaults.standard.object(forKey: "manualSexIsMale") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(manualSexIsMale, forKey: "manualSexIsMale") }
    }

    /// Age used for classification — manual override if enabled, otherwise Health-derived.
    var effectiveAge: Int { useManualProfile ? manualAge : age }
    /// Biological sex used for classification — manual override if enabled, otherwise Health-derived.
    var effectiveSex: Biosex { useManualProfile ? (manualSexIsMale ? .male : .female) : biologicalSex }

    private var vo2MaxType: HKQuantityType {
        HKQuantityType.quantityType(forIdentifier: .vo2Max)!
    }

    func requestAuthorization() {
        guard HKHealthStore.isHealthDataAvailable() else {
            DispatchQueue.main.async {
                self.authorizationError = "Health data isn't available on this device."
            }
            return
        }

        let readTypes: Set<HKObjectType> = [
            vo2MaxType,
            HKObjectType.characteristicType(forIdentifier: .dateOfBirth)!,
            HKObjectType.characteristicType(forIdentifier: .biologicalSex)!,
        ]

        healthStore.requestAuthorization(toShare: nil, read: readTypes) { [weak self] success, error in
            guard let self else { return }
            DispatchQueue.main.async {
                self.authorizationRequested = true
                if let error {
                    self.authorizationError = error.localizedDescription
                }
            }
            self.loadDemographics()
            self.fetchLatest()
            self.fetchHistory()
        }
    }

    private func loadDemographics() {
        var newAge: Int?
        var newSex: Biosex?

        if let components = try? healthStore.dateOfBirthComponents(),
           let birthDate = Calendar.current.date(from: components) {
            newAge = Calendar.current.dateComponents([.year], from: birthDate, to: Date()).year
        }
        if let sex = try? healthStore.biologicalSex().biologicalSex {
            switch sex {
            case .male: newSex = .male
            case .female: newSex = .female
            default: break
            }
        }

        DispatchQueue.main.async {
            if let newAge { self.age = newAge }
            if let newSex { self.biologicalSex = newSex }
        }
    }

    func fetchLatest() {
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let query = HKSampleQuery(sampleType: vo2MaxType, predicate: nil, limit: 1, sortDescriptors: [sort]) { [weak self] _, samples, _ in
            guard let self, let sample = samples?.first as? HKQuantitySample else { return }
            let value = sample.quantity.doubleValue(for: self.vo2MaxUnit)
            DispatchQueue.main.async {
                self.latestVO2Max = value
                self.latestSampleDate = sample.endDate
            }
        }
        healthStore.execute(query)
    }

    func fetchHistory(months: Int = 12) {
        let startDate = Calendar.current.date(byAdding: .month, value: -months, to: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: Date(), options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)
        let query = HKSampleQuery(sampleType: vo2MaxType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { [weak self] _, samples, _ in
            guard let self, let samples = samples as? [HKQuantitySample] else { return }
            let points = samples.map { VO2MaxPoint(date: $0.endDate, value: $0.quantity.doubleValue(for: self.vo2MaxUnit)) }
            DispatchQueue.main.async {
                self.history = points
            }
        }
        healthStore.execute(query)
    }
}
