import SwiftUI

/// "Trends" — title, 6M/1Y/All segmented control, big current value with the
/// range delta, the smoothed area chart, and Average/Peak stat cards. When
/// reached via the Home navigation row it shows a "Home" back pill.
struct HistoryView: View {
    @EnvironmentObject var health: HealthKitManager

    enum HistoryRange: String, CaseIterable, Identifiable {
        case sixMonths = "6M"
        case oneYear = "1Y"
        case all = "All"
        var id: String { rawValue }

        var months: Int? {
            switch self {
            case .sixMonths: return 6
            case .oneYear: return 12
            case .all: return nil
            }
        }

        /// Spoken form of the range for VoiceOver ("6M" reads poorly).
        var spokenLabel: String {
            switch self {
            case .sixMonths: return "6 months"
            case .oneYear: return "1 year"
            case .all: return "All time"
            }
        }
    }

    @State private var range: HistoryRange = .sixMonths
    /// Index of the point the finger is currently resting on while scrubbing the
    /// chart, or `nil` when not scrubbing.
    @State private var scrubIndex: Int?

    var showBack: Bool = false
    var onBack: () -> Void = {}
    /// When hosted in a `NavigationStack` (iOS 26 native tab path), the "Trends"
    /// nav title supplies the heading, so the in-content "History" title is
    /// omitted; the one-line subtitle stays for context.
    var inNavStack: Bool = false

    /// Prototype toggle: launch with `-normalizeHistory 1` to feed the chart and
    /// stats through the deterministic `VO2MaxHistory` normalizer instead of the
    /// raw HealthKit samples. Off by default so the shipped design is untouched.
    private var normalizeHistory: Bool {
        UserDefaults.standard.bool(forKey: "normalizeHistory")
    }

    /// Memoizes the (O(n log n)) normalized full history. `points` is read
    /// several times per render pass, so recomputing each time would repeat the
    /// work; this caches the result and only rebuilds it when the underlying
    /// history actually changes. Mutating a reference held in `@State` (rather
    /// than an observed value) is a safe view-local cache — it neither triggers
    /// a re-render nor the "modifying state during update" warning.
    private final class NormalizeCache { var signature = 0; var points: [VO2MaxPoint] = [] }
    @State private var normalizeCache = NormalizeCache()

    /// Change-signal for the history. Hashes every point's date and value so a
    /// mid-series edit or a corrected reading (not just an append) invalidates
    /// the cache — count/endpoints alone could miss those. O(n), but only the
    /// (heavier) normalize it guards is skipped on a cache hit.
    private var historySignature: Int {
        var hasher = Hasher()
        for point in health.history {
            hasher.combine(point.date)
            hasher.combine(point.value)
        }
        return hasher.finalize()
    }

    /// Full history, normalized when the toggle is on, memoized across reads.
    private var sourceHistory: [VO2MaxPoint] {
        guard normalizeHistory else { return health.history }
        let signature = historySignature
        if normalizeCache.signature != signature {
            normalizeCache.signature = signature
            normalizeCache.points = VO2MaxHistory.normalize(health.history)
        }
        return normalizeCache.points
    }

    private var points: [VO2MaxPoint] {
        // Normalize over the *full* history first so the outlier and smoothing
        // windows have context, then trim to the selected range.
        let source = sourceHistory
        guard let months = range.months else { return source }
        let cutoff = Calendar.current.date(byAdding: .month, value: -months, to: Date()) ?? Date()
        return source.filter { $0.date >= cutoff }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if showBack {
                    BackToHomeButton(action: onBack)
                        .padding(.bottom, 18)
                }

                if !inNavStack {
                    Text("History")
                        .font(.volo(28, weight: .bold))
                        .tracking(28 * -0.02)
                        .foregroundStyle(.white)
                        .padding(.bottom, 4)
                }

                Text("Your VO₂ Max over time")
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.55))
                    .padding(.bottom, 22)

                segmentedControl
                    .padding(.bottom, 26)

                if points.count >= 2 {
                    currentReadout
                        .padding(.bottom, 18)

                    chart

                    statCards
                        .padding(.top, 30)

                    if let facts = InsightFacts.make(points: points, rangeLabel: range.spokenLabel,
                                                     sex: health.biologicalSex, age: health.age) {
                        TrendInsightView(facts: facts)
                            .padding(.top, 12)
                    }
                } else {
                    Text("Not enough history yet — VO₂ Max readings appear after outdoor workouts tracked with Apple Watch.")
                        .font(.volo(15))
                        .lineSpacing(15 * 0.5)
                        .foregroundStyle(Theme.label(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollIndicators(.hidden)
        .refreshable { await health.refresh() }
        .onChange(of: range) { scrubIndex = nil }
        .sensoryFeedback(trigger: scrubIndex) { _, new in new != nil ? .selection : nil }
        .sensoryFeedback(.selection, trigger: range)
    }

    // MARK: - Segmented control

    private var segmentedControl: some View {
        GeometryReader { geo in
            let thumbWidth = (geo.size.width - 6) / CGFloat(HistoryRange.allCases.count)
            let index = CGFloat(HistoryRange.allCases.firstIndex(of: range) ?? 0)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Theme.white(0.14))
                    .frame(width: thumbWidth)
                    .offset(x: 3 + index * thumbWidth)

                HStack(spacing: 0) {
                    ForEach(HistoryRange.allCases) { item in
                        Button {
                            withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.28)) {
                                range = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.volo(14, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.spokenLabel)
                        .accessibilityAddTraits(item == range ? [.isSelected] : [])
                    }
                }
            }
            .padding(.vertical, 3)
        }
        .frame(height: 14 + 16 + 6 + 6) // label + padding + track inset
        .background(Theme.white(0.06), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Current value + delta

    private var currentReadout: some View {
        let last = points.last?.value ?? 0
        let delta = last - (points.first?.value ?? last)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(last, format: .number.precision(.fractionLength(1)))
                    .font(.volo(46, weight: .semibold))
                    .tracking(46 * -0.02)
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("ml/kg·min")
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.5))
            }
            HStack(spacing: 6) {
                Image(systemName: delta >= 0 ? "arrow.up" : "arrow.down")
                    .font(.volo(11, weight: .semibold))
                    .accessibilityHidden(true)
                Text("\(delta >= 0 ? "+" : "−")\(abs(delta), format: .number.precision(.fractionLength(1)))")
                    .font(.volo(14, weight: .semibold))
                    .monospacedDigit()
                Text("this range")
                    .font(.volo(14))
                    .foregroundStyle(Theme.label(0.55))
            }
            .foregroundStyle(Theme.accent)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Current reading")
    }

    // MARK: - Chart

    private var chart: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let baseline = h * (118.0 / 152.0)
                let top = h * (16.0 / 152.0)
                let pad = w * (6.0 / 328.0)
                let pts = chartPoints(width: w, top: top, bottom: baseline, pad: pad)
                let active = scrubIndex.flatMap { i in pts.indices.contains(i) ? i : nil }

                ZStack {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: baseline))
                        p.addLine(to: CGPoint(x: w, y: baseline))
                    }
                    .stroke(Theme.white(0.08), lineWidth: 1)

                    ChartPath.area(through: pts, baseline: baseline)
                        .fill(LinearGradient(colors: [Theme.accent.opacity(0.28), Theme.accent.opacity(0)],
                                             startPoint: .top, endPoint: .bottom))

                    ChartPath.line(through: pts)
                        .stroke(Theme.accent,
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                    // Scrubbing crosshair: a vertical guide plus a highlighted dot
                    // tracking the finger, and a readout pill above it.
                    if let i = active {
                        let point = pts[i]
                        Path { p in
                            p.move(to: CGPoint(x: point.x, y: top))
                            p.addLine(to: CGPoint(x: point.x, y: baseline))
                        }
                        .stroke(Theme.white(0.22), lineWidth: 1)

                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(.black, lineWidth: 2.5))
                            .position(point)

                        scrubReadout(index: i)
                            .position(x: min(max(point.x, 42), w - 42), y: max(top - 4, 12))
                    } else if let last = pts.last {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(.black, lineWidth: 2.5))
                            .position(last)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard !pts.isEmpty else { return }
                            let nearest = pts.indices.min(by: {
                                abs(pts[$0].x - value.location.x) < abs(pts[$1].x - value.location.x)
                            })
                            scrubIndex = nearest
                        }
                        .onEnded { _ in scrubIndex = nil }
                )
            }
            .aspectRatio(328.0 / 152.0, contentMode: .fit)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("VO₂ Max trend over \(range.spokenLabel)")
            .accessibilityValue(Text(chartAccessibilitySummary))

            HStack {
                ForEach(Array(axisLabels.enumerated()), id: \.offset) { item in
                    if item.offset > 0 { Spacer() }
                    Text(item.element)
                        .font(.volo(12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.label(0.55))
                }
            }
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
        }
    }

    /// Floating pill showing the value and date of the scrubbed point.
    private func scrubReadout(index: Int) -> some View {
        let point = points[index]
        return VStack(spacing: 1) {
            Text(point.value, format: .number.precision(.fractionLength(1)))
                .font(.volo(15, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
            Text(point.date, format: .dateTime.month(.abbreviated).year())
                .font(.volo(11))
                .monospacedDigit()
                .foregroundStyle(Theme.label(0.55))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.white(0.10), in: RoundedRectangle(cornerRadius: 10))
        .fixedSize()
    }

    /// Spoken summary of the trend line for VoiceOver: the start and end values
    /// plus the range's low and high.
    private var chartAccessibilitySummary: String {
        let values = points.map(\.value)
        guard let first = values.first, let last = values.last,
              let low = values.min(), let high = values.max() else {
            return "No data"
        }
        func f(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(1))) }
        return "From \(f(first)) to \(f(last)). Low \(f(low)), high \(f(high))."
    }

    private func chartPoints(width: CGFloat, top: CGFloat, bottom: CGFloat, pad: CGFloat) -> [CGPoint] {
        let values = points.map(\.value)
        guard values.count >= 2 else { return [] }
        let minV = (values.min() ?? 0) - 0.7
        let maxV = (values.max() ?? 1) + 0.7
        let n = values.count
        return values.enumerated().map { i, v in
            let x = pad + CGFloat(i) * (width - 2 * pad) / CGFloat(n - 1)
            let y = top + CGFloat(1 - (v - minV) / (maxV - minV)) * (bottom - top)
            return CGPoint(x: x, y: y)
        }
    }

    private var axisLabels: [String] {
        guard let first = points.first?.date, let last = points.last?.date, points.count >= 2 else { return [] }
        let formatter = DateFormatter()
        formatter.dateFormat = range == .all ? "''yy" : "MMM"
        let count = 6
        return (0..<count).map { i in
            let t = first.timeIntervalSince1970
                + (last.timeIntervalSince1970 - first.timeIntervalSince1970) * Double(i) / Double(count - 1)
            return formatter.string(from: Date(timeIntervalSince1970: t))
        }
    }

    // MARK: - Stats

    private var statCards: some View {
        let values = points.map(\.value)
        let avg = values.reduce(0, +) / Double(max(values.count, 1))
        let peak = values.max() ?? 0
        return HStack(spacing: 10) {
            statCard(title: "AVERAGE", value: avg)
            statCard(title: "PEAK", value: peak)
        }
    }

    private func statCard(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.volo(12))
                .tracking(12 * 0.06)
                .foregroundStyle(Theme.label(0.55))
            Text(value, format: .number.precision(.fractionLength(1)))
                .font(.volo(22, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
