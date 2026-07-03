import SwiftUI

/// "iPhone · Today" — the main score screen: kicker, five-segment ring with
/// the big number, level pill, six-month trend line, Apple Health footer.
struct TodayView: View {
    @EnvironmentObject var health: HealthKitManager

    private var level: FitnessLevel? {
        health.latestVO2Max.map {
            VO2MaxClassifier.level(for: $0, sex: health.biologicalSex, age: health.age)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let value = health.latestVO2Max {
                kicker
                    .padding(.bottom, 44)

                LevelRing(value: value, sex: health.biologicalSex, age: health.age)
                    .frame(width: 300, height: 300)

                VStack(spacing: 16) {
                    levelPill
                    trendLine
                }
                .padding(.top, 40)

                Spacer(minLength: 0)

                healthSource
            } else {
                Spacer(minLength: 0)
                emptyState
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 44)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }

    private var kicker: some View {
        VStack(spacing: 6) {
            Text("CARDIO FITNESS")
                .font(.system(size: 13, weight: .semibold))
                .tracking(13 * 0.14)
                .foregroundStyle(Theme.white(0.4))
            Text(updatedText)
                .font(.system(size: 15))
                .foregroundStyle(Theme.label(0.6))
        }
    }

    private var updatedText: String {
        guard let date = health.latestSampleDate else { return "Synced from Apple Health" }
        if Calendar.current.isDateInToday(date) { return "Updated today" }
        if Calendar.current.isDateInYesterday(date) { return "Updated yesterday" }
        return "Updated \(date.formatted(.relative(presentation: .named)))"
    }

    private var levelPill: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Theme.accent)
                .frame(width: 7, height: 7)
            Text(level?.name ?? "")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 16)
        .background(Theme.accent.opacity(0.14), in: Capsule())
    }

    @ViewBuilder
    private var trendLine: some View {
        if let trend = sixMonthTrend {
            HStack(spacing: 7) {
                Image(systemName: trend.delta >= 0 ? "arrow.up" : "arrow.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("\(trend.delta >= 0 ? "Up" : "Down") \(abs(trend.delta), format: .number.precision(.fractionLength(1))) over 6 months")
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .foregroundStyle(Theme.label(0.6))
            }
        }
    }

    private var sixMonthTrend: (delta: Double, first: Double)? {
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
        let window = health.history.filter { $0.date >= cutoff }
        guard let first = window.first, let last = window.last, window.count >= 2 else { return nil }
        return (last.value - first.value, first.value)
    }

    private var healthSource: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.system(size: 12))
            Text("Synced from Apple Health")
                .font(.system(size: 13))
        }
        .foregroundStyle(Theme.label(0.32))
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 12) {
            if let error = health.authorizationError {
                Text(error)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.label(0.6))
                    .multilineTextAlignment(.center)
            } else if health.authorizationRequested {
                Text("No reading yet")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Take an outdoor walk, run, or hike with your Apple Watch to generate a Cardio Fitness estimate.")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.label(0.55))
                    .multilineTextAlignment(.center)
            } else {
                ProgressView()
                    .tint(Theme.label(0.6))
                Text("Reading Health data…")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.label(0.6))
            }
        }
        .padding(.horizontal, 12)
    }
}
