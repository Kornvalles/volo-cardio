import Foundation
import HealthKit
import Combine

// MARK: - Model

/// One completed workout, reduced to what the Trends overlay needs.
struct WorkoutSession: Identifiable, Equatable {
    let id: UUID
    let start: Date
    let end: Date
    let activity: HKWorkoutActivityType
    let duration: TimeInterval
    /// Active energy in kcal, when HealthKit recorded it.
    let activeEnergy: Double?
    /// `HKMetadataKeyIndoorWorkout`. Apple only derives VO₂ Max from *outdoor*
    /// walks, runs, and hikes, so this separates the workouts that can actually
    /// move the trend from the ones that cannot.
    let isIndoor: Bool

    var minutes: Double { duration / 60 }

    /// Whether this is the kind of session that produces a VO₂ Max reading.
    var isVO2Producing: Bool {
        guard !isIndoor else { return false }
        switch activity {
        case .running, .walking, .hiking: return true
        default: return false
        }
    }
}

/// A calendar week of training volume. Weeks with no workouts are present with
/// zeroes — a gap in training is information, and dropping it would silently
/// compress the timeline.
struct TrainingWeek: Identifiable, Equatable {
    let weekStart: Date
    let sessions: Int
    let minutes: Double
    let activeEnergy: Double

    var id: Date { weekStart }
}

/// Training volume over one contiguous stretch of time, paired with what VO₂
/// Max did across the same stretch.
struct TrainingPeriod: Equatable {
    let start: Date
    let end: Date
    let sessions: Int
    let minutes: Double
    /// VO₂ Max change across the period, when there were readings at both ends.
    let vo2Delta: Double?

    var weeks: Double {
        max(end.timeIntervalSince(start) / (7 * 24 * 3600), 0.1)
    }
    var sessionsPerWeek: Double { Double(sessions) / weeks }
    var minutesPerWeek: Double { minutes / weeks }
}

/// The selected range split down the middle: how training and VO₂ Max in the
/// recent half compare with the half before it.
///
/// This is deliberately a *descriptive* side-by-side, not a correlation. With
/// six to twelve VO₂ Max points in a range, any coefficient would be noise
/// dressed up as a finding — a plain comparison of two period means says only
/// what the data can support.
struct TrainingComparison: Equatable {
    let recent: TrainingPeriod
    let previous: TrainingPeriod

    var sessionsPerWeekDelta: Double { recent.sessionsPerWeek - previous.sessionsPerWeek }
    var minutesPerWeekDelta: Double { recent.minutesPerWeek - previous.minutesPerWeek }
    /// True when there is enough on both sides to be worth showing at all.
    var isMeaningful: Bool { recent.sessions + previous.sessions >= 3 }
}

/// One activity type's share of training time in a range.
struct ActivityShare: Identifiable, Equatable {
    let activity: HKWorkoutActivityType
    let sessions: Int
    let minutes: Double
    /// Share of total training minutes, 0…1.
    let fraction: Double

    var id: UInt { activity.rawValue }
    var name: String { activity.voloName }
}

// MARK: - Aggregation (pure)

/// Deterministic rollups of workout history. Pure functions, same input → same
/// output, mirroring `VO2MaxHistory`'s approach: nothing here is estimated or
/// modelled, so every figure shown on the Trends screen is exact.
enum TrainingLoad {

    /// Bucket sessions into calendar weeks, including empty weeks between the
    /// first and last so the series is evenly spaced for charting.
    static func weekly(_ sessions: [WorkoutSession],
                       from rangeStart: Date? = nil,
                       to rangeEnd: Date = Date(),
                       calendar: Calendar = .current) -> [TrainingWeek] {
        guard let earliest = rangeStart ?? sessions.map(\.start).min() else { return [] }
        guard let firstWeek = calendar.startOfWeek(for: earliest),
              let lastWeek = calendar.startOfWeek(for: rangeEnd),
              firstWeek <= lastWeek else { return [] }

        var buckets: [Date: (sessions: Int, minutes: Double, energy: Double)] = [:]
        for session in sessions {
            guard let week = calendar.startOfWeek(for: session.start),
                  week >= firstWeek, week <= lastWeek else { continue }
            var bucket = buckets[week] ?? (0, 0, 0)
            bucket.sessions += 1
            bucket.minutes += session.minutes
            bucket.energy += session.activeEnergy ?? 0
            buckets[week] = bucket
        }

        var result: [TrainingWeek] = []
        var cursor = firstWeek
        while cursor <= lastWeek {
            let bucket = buckets[cursor] ?? (0, 0, 0)
            result.append(TrainingWeek(weekStart: cursor,
                                       sessions: bucket.sessions,
                                       minutes: bucket.minutes,
                                       activeEnergy: bucket.energy))
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor),
                  next > cursor else { break }
            cursor = next
        }
        return result
    }

    /// Split `[start, end]` in half and describe each side. `vo2` should be the
    /// ascending readings already trimmed to the same range.
    static func comparison(sessions: [WorkoutSession],
                           vo2: [VO2MaxPoint],
                           start: Date,
                           end: Date) -> TrainingComparison? {
        guard end > start else { return nil }
        let midpoint = start.addingTimeInterval(end.timeIntervalSince(start) / 2)

        func period(_ from: Date, _ to: Date) -> TrainingPeriod {
            let inWindow = sessions.filter { $0.start >= from && $0.start < to }
            let readings = vo2.filter { $0.date >= from && $0.date < to }
            let delta: Double?
            if let first = readings.first, let last = readings.last, readings.count >= 2 {
                delta = last.value - first.value
            } else {
                delta = nil
            }
            return TrainingPeriod(start: from, end: to,
                                  sessions: inWindow.count,
                                  minutes: inWindow.reduce(0) { $0 + $1.minutes },
                                  vo2Delta: delta)
        }

        return TrainingComparison(recent: period(midpoint, end),
                                  previous: period(start, midpoint))
    }

    /// Share of training minutes by activity type, largest first. Types below
    /// `minimumFraction` are folded into a single "Other" row so the list stays
    /// readable.
    static func breakdown(_ sessions: [WorkoutSession],
                          minimumFraction: Double = 0.04) -> [ActivityShare] {
        let total = sessions.reduce(0) { $0 + $1.minutes }
        guard total > 0 else { return [] }

        var byType: [HKWorkoutActivityType: (sessions: Int, minutes: Double)] = [:]
        for session in sessions {
            var bucket = byType[session.activity] ?? (0, 0)
            bucket.sessions += 1
            bucket.minutes += session.minutes
            byType[session.activity] = bucket
        }

        var shares = byType.map { type, bucket in
            ActivityShare(activity: type, sessions: bucket.sessions,
                          minutes: bucket.minutes, fraction: bucket.minutes / total)
        }
        .sorted { $0.minutes > $1.minutes }

        // Fold the long tail into one row rather than showing a dozen slivers.
        let tail = shares.filter { $0.fraction < minimumFraction }
        if tail.count > 1 {
            shares.removeAll { $0.fraction < minimumFraction }
            shares.append(ActivityShare(activity: .other,
                                        sessions: tail.reduce(0) { $0 + $1.sessions },
                                        minutes: tail.reduce(0) { $0 + $1.minutes },
                                        fraction: tail.reduce(0) { $0 + $1.fraction }))
        }
        return shares
    }
}

private extension Calendar {
    /// Midnight on the first day of the week containing `date`.
    func startOfWeek(for date: Date) -> Date? {
        dateInterval(of: .weekOfYear, for: date)?.start
    }
}

// MARK: - Activity names

extension HKWorkoutActivityType {
    /// Whether an *outdoor* session of this type can produce a VO₂ Max reading.
    /// Type alone can't know indoor vs outdoor — see `WorkoutSession.isVO2Producing`
    /// for the per-session answer; this is only used to tint the activity mix.
    var producesVO2Reading: Bool {
        switch self {
        case .running, .walking, .hiking: return true
        default: return false
        }
    }

    /// Short, human display name. HealthKit exposes no localized name, so the
    /// types Volo actually cares about are named explicitly and everything else
    /// degrades to "Workout".
    var voloName: String {
        switch self {
        case .running: return "Running"
        case .walking: return "Walking"
        case .hiking: return "Hiking"
        case .cycling: return "Cycling"
        case .swimming: return "Swimming"
        case .rowing: return "Rowing"
        case .elliptical: return "Elliptical"
        case .highIntensityIntervalTraining: return "HIIT"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Strength"
        case .yoga: return "Yoga"
        case .stairClimbing, .stairs: return "Stairs"
        case .dance: return "Dance"
        case .soccer: return "Soccer"
        case .tennis: return "Tennis"
        case .basketball: return "Basketball"
        case .crossTraining: return "Cross Training"
        case .mixedCardio: return "Mixed Cardio"
        case .other: return "Other"
        default: return "Workout"
        }
    }
}

// MARK: - Store

/// Reads workout history from HealthKit for the Trends overlay.
///
/// Deliberately separate from `HealthKitManager`: that type is compiled into
/// the watch app and the complication too (see the shared-sources note in
/// CLAUDE.md), and neither needs workouts — folding this in would make the
/// watch request a HealthKit permission it never uses.
@MainActor
final class WorkoutStore: ObservableObject {
    private let healthStore = HKHealthStore()

    @Published private(set) var sessions: [WorkoutSession] = []
    @Published private(set) var authorizationRequested = false
    /// Set when the user has denied workout access (or it failed), so the
    /// Trends screen can explain the empty overlay instead of just hiding it.
    @Published private(set) var unavailableReason: String?

    private var didRequest = false
    private var updateObserver: (any NSObjectProtocol)?

    /// Workouts that can actually move VO₂ Max — outdoor walks, runs, hikes.
    var vo2ProducingSessions: [WorkoutSession] {
        sessions.filter(\.isVO2Producing)
    }

    func requestAuthorization() {
        guard !didRequest else { return }
        didRequest = true
        observeBackgroundUpdates()

        #if DEBUG
        if UserDefaults.standard.bool(forKey: "mockHealth")
            || UserDefaults.standard.bool(forKey: "noisyMock") {
            loadMockWorkouts()
            return
        }
        #endif

        guard HKHealthStore.isHealthDataAvailable() else {
            unavailableReason = "Health data isn't available on this device."
            return
        }

        // `statistics(for:)` on a workout needs read access to the underlying
        // quantity type, not just the workout type.
        let readTypes: Set<HKObjectType> = [
            HKObjectType.workoutType(),
            HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!,
        ]

        healthStore.requestAuthorization(toShare: nil, read: readTypes) { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return }
                self.authorizationRequested = true
                if let error { self.unavailableReason = error.localizedDescription }
                await self.fetch()
            }
        }
    }

    /// Refetch whenever `HealthBackgroundMonitor` reports that HealthKit
    /// changed. That monitor owns the workout `HKObserverQuery` (it is on the
    /// launch path, so it survives a background relaunch); this just listens.
    /// Without it, workouts only refreshed on cold launch and pull-to-refresh.
    private func observeBackgroundUpdates() {
        guard updateObserver == nil else { return }
        updateObserver = NotificationCenter.default.addObserver(
            forName: HealthBackgroundMonitor.didUpdateNotification,
            object: nil,
            queue: .main) { [weak self] _ in
                Task { @MainActor in await self?.refresh() }
            }
    }

    /// Re-read workouts. Backs the Trends pull-to-refresh alongside the VO₂ Max
    /// refresh.
    func refresh() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "mockHealth")
            || UserDefaults.standard.bool(forKey: "noisyMock") { return }
        #endif
        guard HKHealthStore.isHealthDataAvailable() else { return }
        await fetch()
    }

    private func fetch() async {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout()],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)],
            limit: nil)

        guard let workouts = try? await descriptor.result(for: healthStore) else {
            // A denied read throws here; leave `sessions` empty and let the
            // overlay stay hidden rather than surfacing a scary error.
            return
        }

        let energyType = HKQuantityType(.activeEnergyBurned)
        sessions = workouts.map { workout in
            WorkoutSession(
                id: workout.uuid,
                start: workout.startDate,
                end: workout.endDate,
                activity: workout.workoutActivityType,
                duration: workout.duration,
                activeEnergy: workout.statistics(for: energyType)?
                    .sumQuantity()?.doubleValue(for: .kilocalorie()),
                isIndoor: workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool ?? false)
        }
    }

    #if DEBUG
    /// Sample workouts for the simulator, where HealthKit has no workout data.
    /// Shaped to match the `-mockHealth` VO₂ Max series: training thins out in
    /// the middle of the window and picks back up, so the overlay has something
    /// to show rather than a flat bar row.
    private func loadMockWorkouts() {
        let calendar = Calendar.current
        let now = Date()
        var generated: [WorkoutSession] = []
        var seed = UInt64(42)
        func next(_ upper: Int) -> Int {   // deterministic LCG — stable across runs
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(max(upper, 1)))
        }

        for weeksAgo in stride(from: 78, through: 0, by: -1) {
            // Fewer sessions mid-window, more recently — mirrors the mock trend.
            let base = weeksAgo > 55 ? 2 : (weeksAgo > 34 ? 1 : 3)
            let count = max(0, base + next(2) - 1)
            for session in 0..<count {
                guard let weekStart = calendar.date(byAdding: .weekOfYear, value: -weeksAgo, to: now),
                      let start = calendar.date(byAdding: .day, value: session * 2, to: weekStart)
                else { continue }
                let minutes = Double(28 + next(38))
                let activity: HKWorkoutActivityType = {
                    switch next(10) {
                    case 0...5: return .running
                    case 6, 7: return .walking
                    case 8: return .cycling
                    default: return .hiking
                    }
                }()
                generated.append(WorkoutSession(
                    id: UUID(),
                    start: start,
                    end: start.addingTimeInterval(minutes * 60),
                    activity: activity,
                    duration: minutes * 60,
                    activeEnergy: minutes * Double(7 + next(4)),
                    isIndoor: activity == .cycling && next(3) == 0))
            }
        }
        sessions = generated.filter { $0.start <= now }.sorted { $0.start < $1.start }
        authorizationRequested = true
    }
    #endif
}
