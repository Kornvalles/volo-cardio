import SwiftUI
import Charts

struct TrendView: View {
    @EnvironmentObject var health: HealthKitManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("12-Month Trend")
                    .font(.system(size: 15, weight: .bold))

                if health.history.count >= 2 {
                    Chart(health.history) { point in
                        LineMark(
                            x: .value("Date", point.date),
                            y: .value("VO2 Max", point.value)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(.blue)

                        PointMark(
                            x: .value("Date", point.date),
                            y: .value("VO2 Max", point.value)
                        )
                        .foregroundStyle(.blue)
                    }
                    .frame(height: 90)
                    .chartXAxis(.hidden)
                    .chartYAxis {
                        AxisMarks(values: .automatic(desiredCount: 3))
                    }

                    if let first = health.history.first, let last = health.history.last {
                        let delta = last.value - first.value
                        Text(String(format: "%@%.1f mL/kg/min over 12 mo", delta >= 0 ? "+" : "", delta))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(delta >= 0 ? .green : .red)
                    }
                } else {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    Text("Not enough history yet. VO2 Max readings appear after outdoor walks, hikes, or runs tracked with Apple Watch.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Trend")
    }
}
