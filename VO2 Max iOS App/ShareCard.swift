import SwiftUI

/// A polished summary card rendered to an image for sharing.
struct ShareCard: View {
    let value: Double
    let sex: Biosex
    let age: Int
    let median: Double
    let date: Date?

    private var level: FitnessLevel {
        VO2MaxClassifier.level(for: value, sex: sex, age: age)
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Label("Cardio Fitness", systemImage: "heart.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("VO₂ MAX")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.6))
            }

            RadialGauge(value: value, sex: sex, age: age, animated: false)
                .frame(width: 210, height: 210)
                .environment(\.colorScheme, .dark)

            HStack(spacing: 0) {
                metric(title: "YOU", value: String(format: "%.1f", value), highlight: true)
                Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 34)
                metric(title: "AVG · AGE \(age)", value: String(format: "%.0f", median), highlight: false)
                Rectangle().fill(.white.opacity(0.15)).frame(width: 1, height: 34)
                metric(title: "LEVEL", value: level.rawValue, highlight: false, small: true)
            }

            Text("Measured with Apple Watch")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
        }
        .padding(26)
        .frame(width: 340)
        .background(
            ZStack {
                LinearGradient(colors: [Color(red: 0.10, green: 0.11, blue: 0.16),
                                        Color(red: 0.04, green: 0.04, blue: 0.07)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [level.color.opacity(0.35), .clear],
                               center: .top, startRadius: 0, endRadius: 300)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 32))
        .environment(\.colorScheme, .dark)
    }

    private func metric(title: String, value: String, highlight: Bool, small: Bool = false) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: small ? 15 : 22, weight: .bold, design: .rounded))
                .foregroundStyle(highlight ? level.color : .white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity)
    }
}
