import SwiftUI

struct OverviewView: View {
    @EnvironmentObject var health: HealthKitManager

    private var level: FitnessLevel? {
        guard let value = health.latestVO2Max else { return nil }
        return VO2MaxClassifier.level(for: value, sex: health.effectiveSex, age: health.effectiveAge)
    }

    private var researchMedian: Double {
        VO2MaxClassifier.researchMedian(for: health.effectiveSex, age: health.effectiveAge)
    }

    var body: some View {
        Group {
            if let value = health.latestVO2Max {
                GeometryReader { geo in
                    VStack(spacing: 4) {
                        RadialGauge(value: value, sex: health.effectiveSex, age: health.effectiveAge)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        comparisonRow
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            } else {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 8)
            }
        }
        .sensoryFeedback(.success, trigger: level)
    }

    private var comparisonRow: some View {
        HStack(spacing: 0) {
            statCell(title: "You", value: health.latestVO2Max.map { String(format: "%.0f", $0) } ?? "--", tint: level?.color ?? .primary)
            Divider().frame(height: 20)
            statCell(title: "Avg · age \(health.effectiveAge)", value: String(format: "%.0f", researchMedian), tint: .secondary)
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 11))
    }

    private func statCell(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 8.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 8) {
            if let error = health.authorizationError {
                Image(systemName: "heart.text.square")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                Text(error)
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            } else if health.authorizationRequested {
                Image(systemName: "figure.run.circle")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                Text("No VO2 Max reading yet")
                    .font(.system(size: 13, weight: .semibold))
                Text("Take an outdoor walk or run with your Watch to get one.")
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                Text("Reading Health data…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
