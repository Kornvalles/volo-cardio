import SwiftUI

/// The watch app is a single raise-to-read glance: the five-segment level ring
/// runs along the screen edge as a rounded-rect frame, with the number, unit,
/// and level pill centered inside.
struct ContentView: View {
    @EnvironmentObject var health: HealthKitManager
    /// Carries the phone's custom profile, so the watch classifies a reading
    /// the same way the phone does.
    @ObservedObject private var bridge = PremiumBridge.shared

    private var sex: Biosex { bridge.profileOverride?.sex ?? health.biologicalSex }
    private var age: Int { bridge.profileOverride?.age ?? health.age }

    private var level: FitnessLevel? {
        health.latestVO2Max.map {
            VO2MaxClassifier.level(for: $0, sex: sex, age: age)
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let value = health.latestVO2Max, let level {
                // Two discrete vertical pages: the ring glance, then the level
                // scale. The Digital Crown snaps between full screens.
                TabView {
                    ringGlance(value: value, level: level)

                    ScrollView {
                        levelsSection(value: value, activeLevel: level)
                            .padding(.horizontal, 4)
                            .padding(.top, 6)
                            .padding(.bottom, 6)
                    }
                }
                .tabViewStyle(.verticalPage)
            } else {
                emptyState
            }
        }
    }

    // MARK: - Levels scale (scrolled below the glance)

    private func levelsSection(value: Double, activeLevel: FitnessLevel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("LEVELS")
                .font(.system(size: 12, weight: .semibold))
                .tracking(12 * 0.12)
                .foregroundStyle(Theme.label(0.5))
                .padding(.leading, 4)

            ForEach(VO2MaxClassifier.bands(for: sex, age: age)) { band in
                levelRow(band, value: value, activeLevel: activeLevel)
            }
        }
    }

    private func levelRow(_ band: FitnessBandDisplay, value: Double, activeLevel: FitnessLevel) -> some View {
        let isActive = band.level == activeLevel
        // The band's own color, matching the ring and pill (and the iPhone scale).
        let color = Theme.levelColors[band.level.rawValue]
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(band.level.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isActive ? color : .white)
                Text(band.rangeLabel)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(isActive ? color.opacity(0.8) : Theme.label(0.5))
            }
            Spacer(minLength: 4)
            if isActive {
                Text(value, format: .number.precision(.fractionLength(1)))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(color)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isActive ? color.opacity(0.16) : Theme.white(0.06),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(color.opacity(0.45), lineWidth: 1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    /// The native Activity-ring–style glance: a thick, round-capped accent arc
    /// that opens at the bottom, wrapping the centered reading, unit, and level.
    /// Full-bleed like the Weather app — the ring spans the whole display width,
    /// its outer edge hugging the screen edge rather than sitting inside the
    /// safe-area inset.
    private func ringGlance(value: Double, level: FitnessLevel) -> some View {
        GeometryReader { geo in
            // Just shy of the full width so the top of the arc clears the
            // status-bar clock in the corner rather than colliding with it.
            let s = geo.size.width * 0.92
            let lineWidth = s * 0.075
            ZStack {
                activityRing(value: value, s: s, lineWidth: lineWidth)
                glance(value: value, level: level, s: s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cardio fitness")
        .accessibilityValue(Text(glanceAccessibilityValue(value: value, level: level)))
    }

    /// A single thick, round-capped arc that opens at the bottom — a 270° sweep,
    /// the same opening as the iPhone `LevelRing`. A dim track spans the full
    /// arc; the accent progress fills to the reading's overall position across
    /// the five fitness bands (level index + within-band fraction, normalized).
    private func activityRing(value: Double, s: CGFloat, lineWidth: CGFloat) -> some View {
        let pos = VO2MaxClassifier.ringPosition(for: value, sex: sex, age: age)
        let fraction = (Double(pos.level.rawValue) + pos.fraction) / 5
        let sweep = 270.0 / 360.0
        return ZStack {
            // Track: the full open arc in a faint white.
            Circle()
                .trim(from: 0, to: sweep)
                .stroke(Theme.white(0.12),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(lineWidth / 2)

            // Progress: fill from the bottom-left up to the reading. The color
            // ramps across the arc — red at the lowest band through orange and
            // yellow to green at the highest — so the tip's hue reflects the
            // reading's level. The glow matches that tip color.
            Circle()
                .trim(from: 0, to: sweep * fraction)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(stops: Theme.levelGradientStops),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(270)),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(lineWidth / 2)
                .shadow(color: Theme.levelColor(for: fraction).opacity(0.45), radius: lineWidth * 0.35)
        }
        .frame(width: s, height: s)
        .accessibilityHidden(true)
    }

    private func glance(value: Double, level: FitnessLevel, s: CGFloat) -> some View {
        VStack(spacing: 0) {
            (Text("VO").font(.system(size: s * 0.052, weight: .semibold))
                + Text("2").font(.system(size: s * 0.043, weight: .semibold)).baselineOffset(-2)
                + Text(" MAX").font(.system(size: s * 0.052, weight: .semibold)))
                .tracking(s * 0.052 * 0.12)
                .foregroundStyle(Theme.label(0.65))
                .padding(.bottom, 2)

            Text(value, format: .number.precision(.fractionLength(1)))
                .font(.system(size: s * 0.29, weight: .semibold))
                .tracking(s * 0.29 * -0.03)
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text("ml/kg·min")
                .font(.system(size: s * 0.055))
                .foregroundStyle(Theme.label(0.6))
                .padding(.top, 3)

            Text(level.compactName)
                .font(.system(size: s * 0.057, weight: .semibold))
                .foregroundStyle(Theme.levelColors[level.rawValue])
                .padding(.vertical, 4)
                .padding(.horizontal, 11)
                .background(Theme.levelColors[level.rawValue].opacity(0.16), in: Capsule())
                .padding(.top, s * 0.045)
        }
        // Keep the stack inside the ring's inner diameter so wide readings and
        // the pill don't collide with the stroke.
        .frame(width: s * 0.66)
    }

    /// One spoken summary of the watch glance for VoiceOver.
    private func glanceAccessibilityValue(value: Double, level: FitnessLevel) -> String {
        let reading = value.formatted(.number.precision(.fractionLength(1)))
        return "\(reading) VO₂ Max, \(level.name), \(level.accessibilityRank)"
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
