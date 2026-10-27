import SwiftUI

/// "Home" — brand header with a profile button, the five-segment ring around
/// the big score, the level pill and six-month trend, and navigation rows into
/// Levels and Trends. The score, level, and ring all honor the custom-profile
/// override from ProfileStore.
struct HomeView: View {
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore
    @Environment(\.openURL) private var openURL

    var onProfile: () -> Void
    var onLevels: () -> Void
    var onTrends: () -> Void
    /// When hosted in a `NavigationStack` (iOS 26 native tab path), the standard
    /// large "Cardio Fitness" nav title supplies the heading, so the in-content
    /// brand row and the "CARDIO FITNESS" kicker line are omitted to avoid a
    /// duplicate title. The Profile shortcut is dropped too — Profile is a peer
    /// tab there.
    var inNavStack: Bool = false

    private var sex: Biosex { profile.effectiveSex(healthSex: health.biologicalSex) }
    private var age: Int { profile.effectiveAge(healthAge: health.age) }
    private var level: FitnessLevel? {
        health.latestVO2Max.map { VO2MaxClassifier.level(for: $0, sex: sex, age: age) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if !inNavStack {
                    brandRow
                        .padding(.bottom, 26)
                }

                kicker
                    .padding(.bottom, 28)

                if let value = health.latestVO2Max {
                    LevelRing(value: value, sex: sex, age: age)
                        .frame(width: 300, height: 300)
                        .frame(maxWidth: .infinity)

                    VStack(spacing: 14) {
                        levelPill
                        trendLine
                        missingDemographicsNote
                    }
                    .padding(.top, 32)
                    .padding(.bottom, 30)
                }

                navRows

                healthSource
                    .padding(.top, 26)
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await health.refresh() }
    }

    // MARK: - Header

    private var brandRow: some View {
        HStack {
            HStack(spacing: 10) {
                VoloMark(size: 24)
                    .accessibilityHidden(true)
                Text("VOLO")
                    .font(.volo(12, weight: .semibold))
                    .tracking(12 * 0.32)
                    .foregroundStyle(Theme.white(0.42))
            }
            Spacer()
            Button(action: onProfile) {
                PersonIcon(size: 20, color: Theme.label(0.7), lineWidth: 1.7)
                    .frame(width: 38, height: 38)
                    .background(Theme.white(0.06), in: Circle())
                    .overlay(Circle().strokeBorder(Theme.white(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Profile")
        }
    }

    private var kicker: some View {
        // Leading-aligned under the "Cardio Fitness" nav title (native path) to
        // match Levels/Trends/Profile; centered above the ring on the legacy
        // path, where it sits under the centered brand row as originally designed.
        VStack(alignment: inNavStack ? .leading : .center, spacing: 6) {
            if !inNavStack {
                Text("CARDIO FITNESS")
                    .font(.volo(13, weight: .semibold))
                    .tracking(13 * 0.14)
                    .foregroundStyle(Theme.white(0.5))
            }
            Text(updatedText)
                .font(.volo(15))
                .foregroundStyle(Theme.label(0.55))
        }
        .frame(maxWidth: .infinity, alignment: inNavStack ? .leading : .center)
        .accessibilityElement(children: .combine)
    }

    private var updatedText: String {
        guard let date = health.latestSampleDate else { return "Synced from Apple Health" }
        if Calendar.current.isDateInToday(date) { return "Updated today" }
        if Calendar.current.isDateInYesterday(date) { return "Updated yesterday" }
        return "Updated \(date.formatted(.relative(presentation: .named)))"
    }

    // MARK: - Level + trend

    private var levelPill: some View {
        // Tint the pill to the reading's band, matching the ring's color ramp.
        let color = level.map { Theme.levelColors[$0.rawValue] } ?? Theme.accent
        return HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(level?.name ?? "")
                .font(.volo(15, weight: .semibold))
                .foregroundStyle(color)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 16)
        .background(color.opacity(0.14), in: Capsule())
    }

    @ViewBuilder
    private var trendLine: some View {
        if let delta = sixMonthDelta {
            HStack(spacing: 7) {
                Image(systemName: delta >= 0 ? "arrow.up" : "arrow.down")
                    .font(.volo(12, weight: .semibold))
                    .foregroundStyle(Theme.trendColor(for: delta))
                    .accessibilityHidden(true)
                Text("\(delta >= 0 ? "Up" : "Down") \(abs(delta), format: .number.precision(.fractionLength(1))) over 6 months")
                    .font(.volo(15))
                    .monospacedDigit()
                    .foregroundStyle(Theme.label(0.6))
            }
        }
    }

    /// Shown when Health is missing the age or sex the level depends on. Without
    /// it the level silently assumed a 35-year-old man — off by up to two bands
    /// for a woman — and the only other fix (a custom profile) is in Premium.
    @ViewBuilder
    private var missingDemographicsNote: some View {
        if let message = missingDemographicsMessage {
            Button {
                // Current iOS ignores deep links to a specific Health screen,
                // so this opens Health at its Summary — same as Profile's link.
                openURL(URL(string: "x-apple-health://")!)
            } label: {
                (Text(message + " ")
                    .foregroundStyle(Theme.label(0.55))
                 + Text("Add in Health")
                    .foregroundStyle(Theme.accent))
                    .font(.volo(13))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
        }
    }

    private var missingDemographicsMessage: String? {
        guard health.demographicsLoaded, !profile.useManual else { return nil }
        switch (health.healthAge, health.healthSex) {
        case (nil, nil):
            return "Health doesn't have your age or biological sex, so your level assumes age \(health.age) and uses the male ranges."
        case (nil, _):
            return "Health doesn't have your date of birth, so your level assumes age \(health.age)."
        case (_, nil):
            return "Health doesn't have your biological sex, so your level uses the male ranges."
        default:
            return nil
        }
    }

    /// Change over the trailing six months, or nil when there isn't enough history.
    private var sixMonthDelta: Double? {
        let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
        let window = health.history.filter { $0.date >= cutoff }
        guard let first = window.first, let last = window.last, window.count >= 2 else { return nil }
        return last.value - first.value
    }

    private var trendSubtitle: String {
        guard let delta = sixMonthDelta else { return "Your VO₂ Max over time" }
        return "\(delta >= 0 ? "Up" : "Down") \(String(format: "%.1f", abs(delta))) over 6 months"
    }

    // MARK: - Navigation rows

    private var navRows: some View {
        VStack(spacing: 10) {
            navRow(
                title: "Your fitness level",
                subtitle: level.map { "Where \($0.name) sits on the scale" } ?? "See where you sit on the scale",
                action: onLevels
            ) {
                LevelsIcon(size: 20, color: Theme.accent)
            }
            navRow(
                title: "History & trend",
                subtitle: trendSubtitle,
                action: onTrends
            ) {
                TrendsIcon(size: 20, color: Theme.accent)
            }
        }
    }

    @ViewBuilder
    private func navRow<Icon: View>(
        title: String,
        subtitle: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                icon()
                    .frame(width: 38, height: 38)
                    .background(Theme.accent.opacity(0.15),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.volo(16, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.volo(13))
                        .foregroundStyle(Theme.label(0.5))
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.volo(13, weight: .semibold))
                    .foregroundStyle(Theme.label(0.45))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.white(0.06), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Footer

    private var healthSource: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.volo(12))
                .accessibilityHidden(true)
            Text("Synced from Apple Health")
                .font(.volo(13))
        }
        .foregroundStyle(Theme.label(0.5))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
