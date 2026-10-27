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
    /// Age and biological sex as read from Health — nil when the user hasn't set
    /// them there (or set sex to "Other"). Kept apart from `age`/`biologicalSex`
    /// so the UI can say "not set" instead of passing the fallback off as data
    /// from Health.
    @Published private(set) var healthAge: Int?
    @Published private(set) var healthSex: Biosex?
    /// True once demographics have been read, so a "not set in Health" prompt
    /// doesn't flash up before the first read finishes.
    @Published private(set) var demographicsLoaded = false
    @Published var authorizationRequested = false
    @Published var authorizationError: String?

    /// Age used for classification: Health's value, or a mid-range fallback when
    /// it isn't set. Views that show where the value came from read `healthAge`.
    var age: Int { healthAge ?? 35 }
    /// Biological sex used for classification; same fallback rule as `age`.
    var biologicalSex: Biosex { healthSex ?? .male }

    private var vo2MaxType: HKQuantityType {
        HKQuantityType.quantityType(forIdentifier: .vo2Max)!
    }

    /// Long-lived observer so a reading synced from the Watch appears without a
    /// relaunch. Held so it's only started once.
    private var observerQuery: HKObserverQuery?

    func requestAuthorization() {
        #if DEBUG
        // Simulator/preview aid: launch with "-mockHealth 1" to render the design's sample state.
        if UserDefaults.standard.bool(forKey: "mockHealth") {
            loadMockData()
            return
        }
        // Prototype aid: "-noisyMock 1" loads irregular, spiked, gappy raw samples —
        // the kind HealthKit really produces — to exercise VO2MaxHistory.normalize.
        // Combine with "-normalizeHistory 1" on the Trends screen to see the cleanup.
        if UserDefaults.standard.bool(forKey: "noisyMock") {
            loadNoisyMockData()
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
            self.startObservingVO2Max()
        }
    }

    /// Re-reads demographics, the latest reading, and full history. Backs
    /// pull-to-refresh so a workout finished moments ago shows up immediately
    /// instead of only after the next launch.
    @MainActor
    func refresh() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "mockHealth") { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return }
        loadDemographics()
        await fetchLatestAsync()
        await fetchHistoryAsync()
    }

    /// Starts a one-time observer query so new VO2 Max samples refresh the
    /// published values live while the app is open.
    ///
    /// Background delivery is deliberately *not* enabled here. Each platform
    /// owns it from its launch path (`HealthBackgroundMonitor` on the phone,
    /// `WatchBackgroundMonitor` on the watch); a second
    /// `enableBackgroundDelivery` call from here ran later and silently
    /// replaced the phone monitor's `.immediate` with `.hourly`.
    private func startObservingVO2Max() {
        guard observerQuery == nil else { return }
        let query = HKObserverQuery(sampleType: vo2MaxType, predicate: nil) { [weak self] _, completionHandler, _ in
            guard let self else { completionHandler(); return }
            // Complete *after* the reads, not before. `fetchLatest`/`fetchHistory`
            // are fire-and-forget `Task`s, so calling the handler straight after
            // them told HealthKit we were done while the queries were still in
            // flight — harmless in the foreground, but on a background delivery
            // the app can be suspended mid-read, and an observer that keeps
            // failing to finish makes HealthKit back off and stop delivering.
            Task {
                await self.fetchLatestAsync()
                await self.fetchHistoryAsync()
                completionHandler()
            }
        }
        observerQuery = query
        healthStore.execute(query)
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
        healthAge = 34
        healthSex = .male
        demographicsLoaded = true
        authorizationRequested = true
    }

    /// Realistic *raw* HealthKit-style history: irregular spacing, sensor jitter,
    /// two outlier spikes (an implausible 38.4 and 53.1 from bad workout reads),
    /// and a ~3-month gap with no outdoor workouts. Feed this through
    /// `VO2MaxHistory.normalize` (via "-normalizeHistory 1") to see it cleaned up.
    /// The readings are hardcoded; sample dates are offset back from launch time,
    /// so the shape is fixed each run but absolute timestamps track "now".
    private func loadNoisyMockData() {
        let calendar = Calendar.current
        let now = Date()   // one reference instant for the whole series
        // (days ago, reading). Underlying trend ~43 → ~48 buried in noise.
        let raw: [(Int, Double)] = [
            (545, 43.2), (531, 42.6), (517, 44.1), (498, 43.5), (486, 38.4), // ← low spike
            (470, 44.0), (455, 44.9), (441, 44.3), (420, 45.2), (405, 45.8),
            (392, 44.7), (378, 46.0), (360, 45.5), (349, 46.4), (331, 45.9),
            // ~3-month gap here (no outdoor workouts logged)
            (232, 46.8), (219, 53.1), (205, 46.5), (190, 47.2), (176, 46.9), // ← high spike
            (161, 47.6), (147, 47.1), (133, 48.0), (118, 47.4), (104, 48.3),
            (89, 47.9), (72, 48.6), (58, 48.1), (41, 48.8), (23, 48.2), (6, 48.5),
        ]
        history = raw.map { daysAgo, value in
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            return VO2MaxPoint(date: date, value: value)
        }
        latestVO2Max = raw.last?.1
        // Match the actual last sample (~6 days ago), not "now" — otherwise
        // "last synced" UI misrepresents the mock.
        latestSampleDate = history.last?.date
        healthAge = 34
        healthSex = .male
        demographicsLoaded = true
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
            self.healthAge = newAge
            self.healthSex = newSex
            self.demographicsLoaded = true
        }
    }

    func fetchLatest() {
        Task { await fetchLatestAsync() }
    }

    private func fetchLatestAsync() async {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: vo2MaxType)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        guard let sample = try? await descriptor.result(for: healthStore).first else { return }
        await publishLatest(value: sample.quantity.doubleValue(for: vo2MaxUnit), date: sample.endDate)
    }

    func fetchHistory() {
        Task { await fetchHistoryAsync() }
    }

    private func fetchHistoryAsync() async {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: vo2MaxType)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .forward)],
            limit: nil)
        guard let samples = try? await descriptor.result(for: healthStore) else { return }
        let unit = vo2MaxUnit
        let points = samples.map { VO2MaxPoint(date: $0.endDate, value: $0.quantity.doubleValue(for: unit)) }
        await publishHistory(points)
    }

    @MainActor
    private func publishLatest(value: Double, date: Date) {
        latestVO2Max = value
        latestSampleDate = date
    }

    @MainActor
    private func publishHistory(_ points: [VO2MaxPoint]) {
        history = points
    }
}
