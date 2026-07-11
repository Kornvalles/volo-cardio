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

    private var value: Double { health.latestVO2Max ?? 0 }
    private var sex: Biosex { profile.effectiveSex(healthSex: health.biologicalSex) }
    private var age: Int { profile.effectiveAge(healthAge: health.age) }

    private var level: FitnessLevel {
        VO2MaxClassifier.level(for: value, sex: sex, age: age)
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
                    Text("Your fitness level is")
                        .font(.volo(15))
                        .foregroundStyle(Theme.label(0.55))
                        .padding(.bottom, 4)

                    Text(level.name)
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

                Text("Ranges use Apple's age- and sex-adjusted Cardio Fitness thresholds. Change your profile from the Profile tab.")
                    .font(.volo(13))
                    .lineSpacing(13 * 0.5)
                    .foregroundStyle(Theme.label(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 26)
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

    @ViewBuilder
    private func scaleRow(_ band: FitnessBandDisplay) -> some View {
        let isActive = band.level == level
        HStack(spacing: 14) {
            Text(band.rangeLabel)
                .font(.volo(13, weight: isActive ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isActive ? .white : Theme.label(0.5))
                .frame(width: 52, alignment: .trailing)

            if isActive {
                HStack {
                    Text(band.level.name)
                        .font(.volo(16, weight: .semibold))
                    Spacer()
                    Text("You · \(value, format: .number.precision(.fractionLength(1)))")
                        .font(.volo(14, weight: .semibold))
                        .monospacedDigit()
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 16)
                .frame(height: 58)
                .frame(maxWidth: .infinity)
                .background(Theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Theme.accent.opacity(0.45), lineWidth: 1)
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
