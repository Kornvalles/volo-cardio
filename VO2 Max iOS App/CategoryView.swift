import SwiftUI

/// "iPhone · Category" — headline with the user's level, a five-row scale with
/// the active band highlighted, and the ACSM source note.
struct CategoryView: View {
    @EnvironmentObject var health: HealthKitManager

    private var value: Double { health.latestVO2Max ?? 0 }

    private var level: FitnessLevel {
        VO2MaxClassifier.level(for: value, sex: health.biologicalSex, age: health.age)
    }

    private var bands: [FitnessBandDisplay] {
        VO2MaxClassifier.bands(for: health.biologicalSex, age: health.age)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your fitness level is")
                .font(.system(size: 15))
                .foregroundStyle(Theme.label(0.6))
                .padding(.bottom, 4)

            Text(level.name)
                .font(.system(size: 40, weight: .bold))
                .tracking(40 * -0.02)
                .foregroundStyle(.white)
                .padding(.bottom, 6)

            description
                .padding(.bottom, 40)

            VStack(spacing: 14) {
                ForEach(bands) { band in
                    scaleRow(band)
                }
            }

            Spacer(minLength: 0)

            Text("Ranges follow the American College of Sports Medicine reference tables.")
                .font(.system(size: 13))
                .lineSpacing(13 * 0.5)
                .foregroundStyle(Theme.label(0.4))
        }
        .padding(.horizontal, 28)
        .padding(.top, 40)
        .padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black)
    }

    private var description: some View {
        let sexWord = health.biologicalSex == .male ? "men" : "women"
        let ageBand = VO2MaxClassifier.ageBandLabel(for: health.biologicalSex, age: health.age)
        var text = Text("For \(sexWord) aged \(ageBand), a VO₂ Max of ")
        text = text + Text(value, format: .number.precision(.fractionLength(1)))
            .foregroundStyle(.white)
            .fontWeight(.semibold)
        text = text + Text(" sits \(level.standing).")
        return text
            .font(.system(size: 16))
            .lineSpacing(16 * 0.5)
            .foregroundStyle(Theme.label(0.55))
    }

    @ViewBuilder
    private func scaleRow(_ band: FitnessBandDisplay) -> some View {
        let isActive = band.level == level
        HStack(spacing: 14) {
            Text(band.rangeLabel)
                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(isActive ? .white : Theme.label(0.5))
                .frame(width: 52, alignment: .trailing)

            if isActive {
                HStack {
                    Text(band.level.name)
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text("You · \(value, format: .number.precision(.fractionLength(1)))")
                        .font(.system(size: 15, weight: .semibold))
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
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.label(0.6))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
                .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .opacity(isActive ? 1 : 0.5)
    }
}
