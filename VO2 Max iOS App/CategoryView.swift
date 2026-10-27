import SwiftUI

/// "Levels" — headline with the user's level, a five-row scale with the active
/// band highlighted, and a note on where the ranges come from. When reached via
/// the Home navigation row it shows a "Home" back pill. Demographics honor the
/// custom-profile override.
struct CategoryView: View {
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore

    var showBack: Bool = false
    var onBack: () -> Void = {}
    /// When hosted in a `NavigationStack` (iOS 26 native tab path), the "Levels"
    /// nav title supplies the heading, so the big in-content level headline is
    /// dropped and the descriptive line under it serves as the subtitle — matching
    /// Trends and Profile. The active band in the scale still marks the result.
    var inNavStack: Bool = false

    /// Nil until Health has a reading — the scale still shows, with no band
    /// marked, rather than classifying a placeholder 0.0 as "Low".
    private var value: Double? { health.latestVO2Max }
    private var sex: Biosex { profile.effectiveSex(healthSex: health.biologicalSex) }
    private var age: Int { profile.effectiveAge(healthAge: health.age) }

    private var level: FitnessLevel? {
        value.map { VO2MaxClassifier.level(for: $0, sex: sex, age: age) }
    }

    private var bands: [FitnessBandDisplay] {
        VO2MaxClassifier.bands(for: sex, age: age)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if showBack {
                    BackToHomeButton(action: onBack)
                        .padding(.bottom, 18)
                }

                if !inNavStack {
                    if level != nil {
                        Text("Your fitness level is")
                            .font(.volo(15))
                            .foregroundStyle(Theme.label(0.55))
                            .padding(.bottom, 4)
                    }

                    Text(level?.name ?? "No reading yet")
                        .font(.volo(38, weight: .bold))
                        .tracking(38 * -0.02)
                        .foregroundStyle(.white)
                        .padding(.bottom, 6)
                }

                description
                    .padding(.bottom, 32)

                VStack(spacing: 12) {
                    ForEach(bands) { band in
                        scaleRow(band)
                    }
                }

                // Not Apple's thresholds: the classifier uses FRIEND registry
                // quintiles (see VO2MaxClassifier), and Health uses its own
                // four-level scale, so the two can disagree.
                Text("Ranges use age- and sex-adjusted reference standards from the FRIEND registry, as used by the American College of Sports Medicine. The Health app uses its own scale, so its level can differ. Change your profile from the Profile tab.")
                    .font(.volo(13))
                    .lineSpacing(13 * 0.5)
                    .foregroundStyle(Theme.label(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 26)

                raiseTip
                    .padding(.top, 36)
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { await health.refresh() }
    }

    private var description: some View {
        let sexWord = sex == .male ? "men" : "women"
        let ageBand = VO2MaxClassifier.ageBandLabel(for: sex, age: age)
        guard let value, let level else {
            return Text("VO₂ Max readings appear after outdoor walks, runs, and hikes with Apple Watch. Here's the scale for \(sexWord) in the \(ageBand) age band.")
                .font(.volo(15))
                .lineSpacing(15 * 0.5)
                .foregroundStyle(Theme.label(0.55))
                .fixedSize(horizontal: false, vertical: true)
        }
        var text = Text("For \(sexWord) in the \(ageBand) age band, a VO₂ Max of ")
        text = text + Text(value, format: .number.precision(.fractionLength(1)))
            .foregroundStyle(.white)
            .fontWeight(.semibold)
        text = text + Text(" reads as \(level.name.lowercased()).")
        return text
            .font(.volo(15))
            .lineSpacing(15 * 0.5)
            .foregroundStyle(Theme.label(0.55))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Static, general-fitness guidance on improving the reading — plain text on
    /// the black surface (no card). Only the first line varies, for the top band.
    private var raiseTip: some View {
        let lines = [
            level == .high
                ? "You're in the top band. Steady, easy cardio most days is what tends to keep it there."
                : "Do most of your cardio in Zone 2 — an easy effort where you can still hold a conversation.",
            "Add occasional high-intensity intervals: short, hard efforts with easy recovery in between.",
            "Apple Watch estimates VO₂ Max from outdoor walk, run, and hike workouts, so log those to get new readings.",
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text(level == .high ? "How to keep it" : "How to raise it")
                .font(.volo(20, weight: .semibold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)

            ForEach(lines, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle()
                        .fill(level.map { Theme.levelColors[$0.rawValue] } ?? Theme.accent)
                        .frame(width: 6, height: 6)
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                        .accessibilityHidden(true)
                    Text(line)
                        .font(.volo(15))
                        .lineSpacing(15 * 0.35)
                        .foregroundStyle(Theme.label(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func scaleRow(_ band: FitnessBandDisplay) -> some View {
        let isActive = band.level == level
        // The band's own color, matching the ring and the Home pill — a Low
        // reading used to be highlighted in the "good" green accent.
        let color = Theme.levelColors[band.level.rawValue]
        HStack(spacing: 14) {
            Text(band.rangeLabel)
                .font(.volo(13, weight: isActive ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isActive ? .white : Theme.label(0.5))
                .frame(width: 52, alignment: .trailing)

            if isActive, let value {
                HStack {
                    Text(band.level.name)
                        .font(.volo(16, weight: .semibold))
                    Spacer()
                    Text("You · \(value, format: .number.precision(.fractionLength(1)))")
                        .font(.volo(14, weight: .semibold))
                        .monospacedDigit()
                }
                .foregroundStyle(color)
                .padding(.horizontal, 16)
                .frame(height: 58)
                .frame(maxWidth: .infinity)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(color.opacity(0.45), lineWidth: 1)
                )
            } else {
                HStack {
                    Text(band.level.name)
                        .font(.volo(15))
                        .foregroundStyle(Theme.label(0.6))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
                .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }
}
