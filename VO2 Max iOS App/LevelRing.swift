import SwiftUI

/// The level ring from the design's Today screen, drawn in the native
/// Activity-ring style to match the watch app: a single thick, round-capped arc
/// that opens at the bottom (a 270° sweep). A faint track spans the full arc;
/// the accent progress fills to the reading's overall position across the five
/// fitness bands, with a deep→bright ramp, a soft glow, and the big number and
/// unit centered inside.
struct LevelRing: View {
    let value: Double
    let sex: Biosex
    let age: Int

    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let startAngle: Double = 135 // opening centered on the bottom
    private static let sweep: Double = 270.0 / 360.0

    private var valuePosition: (level: FitnessLevel, fraction: Double) {
        VO2MaxClassifier.ringPosition(for: value, sex: sex, age: age)
    }

    /// Overall 0…1 position across the five bands — band index + within-band
    /// fraction, normalized. Drives how far the accent arc fills. Shared with the
    /// watch ring and the complication gauge.
    private var fillFraction: Double {
        (Double(valuePosition.level.rawValue) + valuePosition.fraction) / 5
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let lineWidth = s * 0.07

            ZStack {
                // Track: the full open arc in a faint white.
                Circle()
                    .trim(from: 0, to: Self.sweep)
                    .stroke(Theme.white(0.10),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(Self.startAngle))
                    .padding(lineWidth / 2)

                // Pulsing glow behind the number, tinted to the reading's band.
                Circle()
                    .fill(RadialGradient(colors: [Theme.levelColor(for: fillFraction).opacity(0.20), .clear],
                                         center: .center, startRadius: 0, endRadius: s * 0.30 * 0.7))
                    .frame(width: s * 0.6, height: s * 0.6)
                    .blur(radius: s * 0.047)
                    .opacity(pulsing ? 0.9 : 0.55)
                    .scaleEffect(pulsing ? 1.06 : 1.0)

                // Progress: fill from the bottom-left up to the reading. The color
                // ramps across the arc — red at the lowest band through orange and
                // yellow to green at the highest — so the tip's hue reflects the
                // reading's level. The glow matches that tip color.
                Circle()
                    .trim(from: 0, to: Self.sweep * fillFraction)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(stops: Theme.levelGradientStops),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(Self.startAngle))
                    .padding(lineWidth / 2)
                    .shadow(color: Theme.levelColor(for: fillFraction).opacity(0.45), radius: lineWidth * 0.4)

                // Big number.
                VStack(spacing: s * 0.04) {
                    Text(value, format: .number.precision(.fractionLength(1)))
                        .font(.system(size: s * 0.32, weight: .semibold))
                        .tracking(s * 0.32 * -0.03)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("ml/kg·min")
                        .font(.system(size: s * 0.0467))
                        .foregroundStyle(Theme.label(0.5))
                }
                .foregroundStyle(.white)
                .frame(width: s * 0.66)
            }
            .frame(width: s, height: s)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            // Respect Reduce Motion: hold the glow steady instead of pulsing.
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.25).repeatForever(autoreverses: true)) {
                pulsing = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cardio fitness")
        .accessibilityValue(Text(ringAccessibilityValue))
    }

    /// One spoken summary of the ring for VoiceOver, e.g.
    /// "48.2 VO₂ Max, Above Average, level 4 of 5".
    private var ringAccessibilityValue: String {
        let reading = value.formatted(.number.precision(.fractionLength(1)))
        let pos = valuePosition.level
        return "\(reading) VO₂ Max, \(pos.name), \(pos.accessibilityRank)"
    }
}
