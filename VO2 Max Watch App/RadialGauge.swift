import SwiftUI

/// A number whose displayed value interpolates smoothly when animated.
struct AnimatedNumber: View, Animatable {
    var value: Double
    var decimals: Int

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(value.formatted(.number.precision(.fractionLength(decimals))))
    }
}

/// A premium, Garmin-style VO2 Max gauge: a 270° arc with vivid colored fitness-level
/// zones and a marker that points to your value. The scale is centered on the meaningful
/// range for your age/sex (not 0), so a below-average value reads as genuinely low.
/// Fully size-relative, so it works on both Watch and iPhone.
struct RadialGauge: View {
    let value: Double?
    let sex: Biosex
    let age: Int
    /// When false (e.g. rendering a static share image), the gauge draws fully without the appear animation.
    var animated: Bool = true

    @State private var animatedFraction: CGFloat = 0
    @State private var animatedValue: Double = 0

    private let sweep: CGFloat = 0.75      // 270° of a full circle
    private let rotationDeg: Double = 135  // opening centered at the bottom

    private var bands: [FitnessBandDisplay] { VO2MaxClassifier.bands(for: sex, age: age) }
    private var level: FitnessLevel? { value.map { VO2MaxClassifier.level(for: $0, sex: sex, age: age) } }
    private var tint: Color { level?.color ?? .gray }

    // Scale spans the meaningful window: from below the "Low" ceiling to above the
    // "Above Average" ceiling, with symmetric padding — mirroring how Garmin frames its dial.
    private var middleLow: Double { bands[0].upperBound ?? 30 }      // start of Below Average
    private var middleHigh: Double { bands[2].upperBound ?? 50 }     // start of High
    private var pad: Double { max((middleHigh - middleLow) * 0.45, 4) }
    private var domainMin: Double { max(0, middleLow - pad) }
    private var domainMax: Double { middleHigh + pad }

    private func frac(_ v: Double) -> CGFloat {
        let f = (v - domainMin) / max(domainMax - domainMin, 1)
        return CGFloat(min(max(f, 0), 1))
    }

    private var targetFraction: CGFloat { value.map { frac($0) } ?? 0 }
    private var displayFraction: CGFloat { animated ? animatedFraction : targetFraction }
    private var displayValue: Double { animated ? animatedValue : (value ?? 0) }

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let lw = s * 0.13
            ZStack {
                softGlow(s: s)
                zoneRing(lw: lw)
                markerDot(s: s, lw: lw)
                centerLabel(s: s)
            }
            .frame(width: s, height: s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear { runAnimation() }
            .onChange(of: targetFraction) { _, _ in runAnimation() }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: - Layers

    private func softGlow(s: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(colors: [tint.opacity(value == nil ? 0 : 0.16), .clear],
                               center: .center, startRadius: 0, endRadius: s * 0.5)
            )
            .blur(radius: s * 0.03)
    }

    private func zoneRing(lw: CGFloat) -> some View {
        ZStack {
            ForEach(bands) { band in
                let seg = segment(band)
                let isCurrent = band.level == level
                Circle()
                    .trim(from: seg.0, to: seg.1)
                    .stroke(band.level.color.opacity(zoneOpacity(band)),
                            style: StrokeStyle(lineWidth: lw, lineCap: .butt))
                    .rotationEffect(.degrees(rotationDeg))
                    .shadow(color: isCurrent ? band.level.color.opacity(0.7) : .clear,
                            radius: isCurrent ? lw * 0.5 : 0)
            }
        }
    }

    private func markerDot(s: CGFloat, lw: CGFloat) -> some View {
        let r = s / 2 - lw / 2
        let ang = (rotationDeg + Double(displayFraction * sweep) * 360) * .pi / 180
        let x = s / 2 + cos(ang) * r
        let y = s / 2 + sin(ang) * r
        return Circle()
            .fill(.white)
            .frame(width: lw * 0.82, height: lw * 0.82)
            .overlay(Circle().stroke(tint, lineWidth: lw * 0.24))
            .shadow(color: .black.opacity(0.35), radius: 2.5)
            .position(x: x, y: y)
            .opacity(value == nil ? 0 : 1)
    }

    private func centerLabel(s: CGFloat) -> some View {
        VStack(spacing: s * 0.012) {
            if value != nil {
                AnimatedNumber(value: displayValue, decimals: 1)
                    .font(.system(size: s * 0.215, weight: .bold, design: .rounded))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                Text("mL·kg⁻¹·min⁻¹")
                    .font(.system(size: s * 0.048, weight: .medium))
                    .foregroundStyle(.secondary)
                if let level {
                    Text(level.rawValue.uppercased())
                        .font(.system(size: s * 0.05, weight: .bold))
                        .tracking(0.5)
                        .padding(.horizontal, s * 0.055)
                        .padding(.vertical, s * 0.022)
                        .background(tint.opacity(0.18), in: Capsule())
                        .foregroundStyle(tint)
                        .padding(.top, s * 0.018)
                }
            } else {
                Text("– –")
                    .font(.system(size: s * 0.2, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                Text("No reading yet")
                    .font(.system(size: s * 0.05))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: s * 0.64)
        .multilineTextAlignment(.center)
    }

    // MARK: - Helpers

    private func zoneOpacity(_ b: FitnessBandDisplay) -> Double {
        guard value != nil else { return 0.22 }
        return b.level == level ? 1.0 : 0.5
    }

    /// Trim start/end for a band's colored zone within the padded domain, with a hairline gap.
    private func segment(_ b: FitnessBandDisplay) -> (CGFloat, CGFloat) {
        let lo = max(b.lowerBound, domainMin)
        let hi = min(b.upperBound ?? domainMax, domainMax)
        let gap: CGFloat = 0.005
        let start = frac(lo) * sweep + gap
        let end = frac(hi) * sweep - gap
        return (start, max(start, end))
    }

    private func runAnimation() {
        guard animated else { return }
        animatedFraction = 0
        animatedValue = 0
        withAnimation(.spring(response: 1.25, dampingFraction: 0.72)) {
            animatedFraction = targetFraction
        }
        withAnimation(.easeOut(duration: 1.0)) {
            animatedValue = value ?? 0
        }
    }
}
