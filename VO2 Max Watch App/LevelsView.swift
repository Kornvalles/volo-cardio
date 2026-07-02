import SwiftUI

struct LevelsView: View {
    @EnvironmentObject var health: HealthKitManager

    private var bands: [FitnessBandDisplay] {
        VO2MaxClassifier.bands(for: health.effectiveSex, age: health.effectiveAge)
    }

    private var currentLevel: FitnessLevel? {
        guard let value = health.latestVO2Max else { return nil }
        return VO2MaxClassifier.level(for: value, sex: health.effectiveSex, age: health.effectiveAge)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your Levels")
                    .font(.system(size: 16, weight: .bold))

                Text("\(health.effectiveSex == .male ? "Male" : "Female") · age \(health.effectiveAge)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 4)

                ForEach(bands) { band in
                    HStack {
                        Circle()
                            .fill(band.level.color)
                            .frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(band.level.rawValue)
                                .font(.system(size: 13, weight: band.level == currentLevel ? .bold : .regular))
                            Text("\(band.rangeLabel) mL/kg/min")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if band.level == currentLevel {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(band.level.color)
                        }
                    }
                    .padding(8)
                    .background(
                        band.level == currentLevel ? band.level.color.opacity(0.15) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                }

                Text("Based on age/sex-adjusted Cardio Fitness thresholds from Apple's Health app and 50th-percentile reference data from the FRIEND Registry (Mayo Clinic Proceedings, 2015).")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Levels")
    }
}
