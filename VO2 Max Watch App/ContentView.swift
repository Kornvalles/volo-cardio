import SwiftUI

/// The watch app is a single raise-to-read glance: the five-segment level ring
/// runs along the screen edge as a rounded-rect frame, with the number, unit,
/// and level pill centered inside.
struct ContentView: View {
    @EnvironmentObject var health: HealthKitManager

    private var level: FitnessLevel? {
        health.latestVO2Max.map {
            VO2MaxClassifier.level(for: $0, sex: health.biologicalSex, age: health.age)
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let value = health.latestVO2Max, let level {
                edgeRing
                glance(value: value, level: level)
            } else {
                emptyState
            }
        }
    }

    private func glance(value: Double, level: FitnessLevel) -> some View {
        VStack(spacing: 0) {
            (Text("VO").font(.system(size: 11, weight: .semibold))
                + Text("2").font(.system(size: 9, weight: .semibold)).baselineOffset(-2)
                + Text(" MAX").font(.system(size: 11, weight: .semibold)))
                .tracking(11 * 0.12)
                .foregroundStyle(Theme.label(0.5))
                .padding(.bottom, 2)

            Text(value, format: .number.precision(.fractionLength(1)))
                .font(.system(size: 62, weight: .semibold))
                .tracking(62 * -0.03)
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text("ml/kg·min")
                .font(.system(size: 11))
                .foregroundStyle(Theme.label(0.45))
                .padding(.top, 4)

            Text(level.compactName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.vertical, 4)
                .padding(.horizontal, 11)
                .background(Theme.accent.opacity(0.16), in: Capsule())
                .padding(.top, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cardio fitness")
        .accessibilityValue(Text(glanceAccessibilityValue(value: value, level: level)))
    }

    /// One spoken summary of the watch glance for VoiceOver.
    private func glanceAccessibilityValue(value: Double, level: FitnessLevel) -> String {
        let reading = value.formatted(.number.precision(.fractionLength(1)))
        return "\(reading) VO₂ Max, \(level.name), \(level.accessibilityRank)"
    }

    /// The design's conic edge ring as a rounded-rect stroke: five 50° segments
    /// with 4° gaps starting at 225° (CSS), i.e. 135° in SwiftUI.
    private var edgeRing: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let active = level?.rawValue ?? 0
            RoundedRectangle(cornerRadius: w * 0.206, style: .continuous)
                .strokeBorder(
                    AngularGradient(gradient: Gradient(stops: ringStops(active: active)),
                                    center: .center,
                                    startAngle: .degrees(135),
                                    endAngle: .degrees(135 + 360)),
                    lineWidth: w * 0.026
                )
                .padding(w * 0.036)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func ringStops(active: Int) -> [Gradient.Stop] {
        var stops: [Gradient.Stop] = []
        for i in 0..<5 {
            let color = Theme.segmentColor(index: i, active: active)
            let start = Double(i) * 54 / 360
            let end = (Double(i) * 54 + 50) / 360
            stops.append(.init(color: color, location: start))
            stops.append(.init(color: color, location: end))
            stops.append(.init(color: .clear, location: end))
            if i < 4 {
                stops.append(.init(color: .clear, location: Double(i + 1) * 54 / 360))
            }
        }
        stops.append(.init(color: .clear, location: 1))
        return stops
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 8) {
            if let error = health.authorizationError {
                Text(error)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.label(0.6))
                    .multilineTextAlignment(.center)
            } else if health.authorizationRequested {
                Text("No reading yet")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Take an outdoor walk or run with your Watch to get one.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.label(0.55))
                    .multilineTextAlignment(.center)
            } else {
                ProgressView()
                    .tint(Theme.label(0.6))
                Text("Reading Health data…")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.label(0.6))
            }
        }
        .padding(.horizontal, 10)
    }
}
