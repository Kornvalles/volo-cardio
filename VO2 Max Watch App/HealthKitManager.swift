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
    /// Full VO2 Max history, ascending by date. Views filter it per range (6M / 1Y / All).
    @Published var history: [VO2MaxPoint] = []
    @Published var age: Int = 35
    @Published var biologicalSex: Biosex = .male
    @Published var authorizationRequested = false
    @Published var authorizationError: String?

    private var vo2MaxType: HKQuantityType {
        HKQuantityType.quantityType(forIdentifier: .vo2Max)!
    }

    func requestAuthorization() {
        #if DEBUG
        // Simulator/preview aid: launch with "-mockHealth 1" to render the design's sample state.
        if UserDefaults.standard.bool(forKey: "mockHealth") {
            loadMockData()
            return
        }
        #endif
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

    #if DEBUG
    private func loadMockData() {
        let calendar = Calendar.current
        let monthly: [Double] = [43.1, 43.8, 44.5, 45.0, 45.8, 46.2, 45.6, 45.9, 46.2, 46.0, 46.8,
                                 46.9, 47.2, 47.0, 47.7, 48.0, 48.1, 46.9, 47.2, 47.0, 47.7, 48.0, 48.2]
        history = monthly.enumerated().map { i, v in
            let date = calendar.date(byAdding: .month, value: i - (monthly.count - 1), to: Date()) ?? Date()
            return VO2MaxPoint(date: date, value: v)
        }
        latestVO2Max = 48.2
        latestSampleDate = Date()
        age = 34
        biologicalSex = .male
        authorizationRequested = true
    }
    #endif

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

    func fetchHistory() {
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: true)
        let query = HKSampleQuery(sampleType: vo2MaxType, predicate: nil, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { [weak self] _, samples, _ in
            guard let self, let samples = samples as? [HKQuantitySample] else { return }
            let points = samples.map { VO2MaxPoint(date: $0.endDate, value: $0.quantity.doubleValue(for: self.vo2MaxUnit)) }
            DispatchQueue.main.async {
                self.history = points
            }
        }
        healthStore.execute(query)
    }
}
