import SwiftUI

/// The five-segment level ring from the design's Today screen: a 270° arc of
/// five 50° segments with 4° gaps, opening at the bottom, drawn from the
/// design's conic gradient starting at 225° (CSS) — 135° in SwiftUI terms.
/// Segments at or below the user's level ramp up in accent opacity; segments
/// beyond it are faint white. A white marker dot sits at the exact value, the
/// active band glows softly behind the big number.
struct LevelRing: View {
    let value: Double
    let sex: Biosex
    let age: Int

    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let startAngle: Double = 135 // CSS conic "from 225deg"
    private static let segmentSweep: Double = 50
    private static let segmentStride: Double = 54 // 50° segment + 4° gap

    private var bands: [FitnessBandDisplay] { VO2MaxClassifier.bands(for: sex, age: age) }
    private var valuePosition: (level: FitnessLevel, fraction: Double) {
        VO2MaxClassifier.ringPosition(for: value, sex: sex, age: age)
    }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let lineWidth = s * 0.04 // 12 of 300
            let active = valuePosition.level.rawValue

            ZStack {
                // segments
                ForEach(0..<5) { i in
                    Circle()
                        .trim(from: Self.segmentStride * Double(i) / 360,
                              to: (Self.segmentStride * Double(i) + Self.segmentSweep) / 360)
                        .stroke(Theme.segmentColor(index: i, active: active),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                        .rotationEffect(.degrees(Self.startAngle))
                        .padding(lineWidth / 2)
                }

                // pulsing glow behind the active band and number
                Circle()
                    .fill(RadialGradient(colors: [Theme.accent.opacity(0.20), .clear],
                                         center: .center, startRadius: 0, endRadius: s * 0.30 * 0.7))
                    .frame(width: s * 0.6, height: s * 0.6)
                    .blur(radius: s * 0.047)
                    .opacity(pulsing ? 0.9 : 0.55)
                    .scaleEffect(pulsing ? 1.06 : 1.0)

                // you-are-here marker
                markerDot(s: s, lineWidth: lineWidth)

                // per-level labels around the arc
                ForEach(bands) { band in
                    ringLabel(for: band, s: s, active: active)
                }

                // big number
                VStack(spacing: s * 0.04) {
                    Text(value, format: .number.precision(.fractionLength(1)))
                        .font(.system(size: s * 0.32, weight: .semibold))
                        .tracking(s * 0.32 * -0.03)
                        .monospacedDigit()
                        .lineLimit(1)
                    Text("ml/kg·min")
                        .font(.system(size: s * 0.0467))
                        .foregroundStyle(Theme.label(0.5))
                }
                .foregroundStyle(.white)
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

    private func markerDot(s: CGFloat, lineWidth: CGFloat) -> some View {
        let pos = valuePosition
        let degrees: Double = Self.startAngle
            + Self.segmentStride * Double(pos.level.rawValue)
            + Self.segmentSweep * pos.fraction
        let radians = degrees * .pi / 180
        let radius = s / 2 - lineWidth / 2
        let k = s / 300 // design drawn in a 300pt box
        return ZStack {
            Circle().fill(Theme.accent).frame(width: 25 * k, height: 25 * k)
            Circle().fill(.black).frame(width: 22 * k, height: 22 * k)
            Circle().fill(.white).frame(width: 16 * k, height: 16 * k)
        }
        .shadow(color: Theme.accent.opacity(0.7), radius: 6 * k)
        .offset(x: CGFloat(cos(radians)) * radius, y: CGFloat(sin(radians)) * radius)
    }

    private func ringLabel(for band: FitnessBandDisplay, s: CGFloat, active: Int) -> some View {
        // Middle labels sit at their segment's midpoint just outside the ring;
        // Low and High hug the two ends of the arc opening (design positions).
        let relAngles: [Double] = [4.5, 79, 133, 187, 266]
        let radii: [CGFloat] = [0.513, 0.573, 0.573, 0.573, 0.508]
        let baseOpacity: [Double] = [0.38, 0.42, 0.50, 0.50, 0.55]
        let i = band.level.rawValue
        let isActive = i == active
        let angle = Angle.degrees(Self.startAngle + relAngles[i])
        let radius = radii[i] * s

        return Text(band.level.ringLabel.uppercased())
            .font(.system(size: s * 0.0367, weight: isActive ? .bold : .semibold))
            .tracking(s * 0.0367 * 0.06)
            .foregroundStyle(isActive ? Theme.accent : Theme.label(baseOpacity[i]))
            .fixedSize()
            .offset(x: cos(angle.radians) * radius, y: sin(angle.radians) * radius)
    }
}
