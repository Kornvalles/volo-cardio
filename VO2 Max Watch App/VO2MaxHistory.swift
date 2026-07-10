import Foundation

/// Deterministic normalization of raw VO₂ Max history into an evenly-spaced,
/// de-noised monthly series.
///
/// HealthKit only writes VO₂ Max after outdoor workouts, so the raw `history`
/// arrives irregularly spaced, occasionally spiked by a single bad reading, and
/// full of gaps. This turns it into a clean series suitable for charting and
/// stats — no machine learning, just classic signal processing:
///
///   1. sort ascending + collapse duplicate timestamps
///   2. Hampel outlier rejection (median ± k·MAD over a sliding window)
///   3. resample onto a regular monthly grid (mean per calendar month)
///   4. linear gap-fill for months with no readings
///   5. light weighted moving-average smoothing
///
/// Every stage is pure and deterministic: the same input always yields the same
/// output, offline, on every device. It is intentionally *not* an LLM — the
/// numbers that drive the ring, the delta, and Average/Peak must be exact.
enum VO2MaxHistory {

    struct Options {
        /// Sliding-window half-width (in samples) for outlier detection. A value
        /// of `n` looks at `n` neighbours on each side.
        var hampelWindow: Int = 3
        /// How many scaled-MADs a point may deviate from the local median before
        /// it is treated as an outlier and pulled back. Lower = more aggressive.
        /// Set to `.infinity` to disable outlier rejection.
        var hampelThreshold: Double = 3.0
        /// Symmetric, odd-length weighted moving-average kernel applied over the
        /// monthly grid. `[1, 2, 1]` is a gentle default; `[1]` disables
        /// smoothing. Even-length kernels are ignored (no defined center).
        var smoothingKernel: [Double] = [1, 2, 1]

        static let `default` = Options()
        /// Regularize spacing only — skip denoise and smoothing. Useful to A/B
        /// the raw trend against the fully-normalized one.
        static let resampleOnly = Options(hampelThreshold: .infinity, smoothingKernel: [1])
    }

    /// Normalize a raw, possibly-unsorted history into a clean monthly series.
    /// When fewer than two points remain after sorting and collapsing duplicate
    /// timestamps, that short series is returned as-is (no resample/smoothing) —
    /// so a lone reading, or several readings all at one instant, comes back
    /// sorted and de-duplicated but otherwise untouched.
    static func normalize(_ raw: [VO2MaxPoint],
                          options: Options = .default,
                          calendar: Calendar = .current) -> [VO2MaxPoint] {
        let sorted = collapseDuplicates(raw.sorted { $0.date < $1.date })
        guard sorted.count >= 2 else { return sorted }

        let cleaned = hampel(sorted, window: options.hampelWindow, threshold: options.hampelThreshold)
        let monthly = resampleMonthly(cleaned, calendar: calendar)
        let filled = fillGaps(monthly, calendar: calendar)
        return smooth(filled, kernel: options.smoothingKernel)
    }

    // MARK: - Stage 1 — collapse duplicate timestamps

    /// Merge points that share an exact timestamp into their mean. Assumes the
    /// input is already sorted ascending by date.
    private static func collapseDuplicates(_ pts: [VO2MaxPoint]) -> [VO2MaxPoint] {
        guard !pts.isEmpty else { return [] }
        var out: [VO2MaxPoint] = []
        var i = 0
        while i < pts.count {
            var j = i
            var sum = 0.0
            while j < pts.count && pts[j].date == pts[i].date {
                sum += pts[j].value
                j += 1
            }
            out.append(VO2MaxPoint(date: pts[i].date, value: sum / Double(j - i)))
            i = j
        }
        return out
    }

    // MARK: - Stage 2 — Hampel outlier rejection

    /// Replace any point that sits more than `threshold` scaled-MADs from the
    /// median of its local window with that median. This is the classic Hampel
    /// identifier: robust to isolated spikes, but it leaves genuine sustained
    /// trends alone (a whole window has to move for the median to move).
    private static func hampel(_ pts: [VO2MaxPoint], window: Int, threshold: Double) -> [VO2MaxPoint] {
        guard window > 0, threshold.isFinite, pts.count > 2 else { return pts }
        let values = pts.map(\.value)
        let n = values.count
        return pts.enumerated().map { i, p in
            let lo = max(0, i - window)
            let hi = min(n - 1, i + window)
            let neighbourhood = Array(values[lo...hi])
            let med = median(neighbourhood)
            // 1.4826 scales the MAD to estimate σ consistently for normal data.
            let sigma = 1.4826 * median(neighbourhood.map { abs($0 - med) })
            if sigma > 0 && abs(p.value - med) > threshold * sigma {
                return VO2MaxPoint(date: p.date, value: med)
            }
            return p
        }
    }

    // MARK: - Stage 3 — resample onto a monthly grid

    /// Collapse all readings within a calendar month into their mean, keyed to
    /// the first instant of that month. The result is sorted ascending but may
    /// still skip months with no readings — `fillGaps` closes those.
    private static func resampleMonthly(_ pts: [VO2MaxPoint], calendar: Calendar) -> [VO2MaxPoint] {
        guard !pts.isEmpty else { return [] }
        var buckets: [Date: (sum: Double, count: Int)] = [:]
        for p in pts {
            let comps = calendar.dateComponents([.year, .month], from: p.date)
            guard let monthStart = calendar.date(from: comps) else { continue }
            let existing = buckets[monthStart] ?? (0, 0)
            buckets[monthStart] = (existing.sum + p.value, existing.count + 1)
        }
        return buckets.keys.sorted().map { key in
            let b = buckets[key]!
            return VO2MaxPoint(date: key, value: b.sum / Double(b.count))
        }
    }

    // MARK: - Stage 4 — linear gap-fill

    /// Walk the full month grid from first to last and linearly interpolate any
    /// month that has no reading, so the series is continuous and evenly spaced.
    /// Months are uniform steps, so interpolation is by grid index.
    private static func fillGaps(_ monthly: [VO2MaxPoint], calendar: Calendar) -> [VO2MaxPoint] {
        guard let first = monthly.first, let last = monthly.last, monthly.count >= 2 else { return monthly }

        var present: [Date: Double] = [:]
        for p in monthly { present[p.date] = p.value }

        var grid: [Date] = []
        var cursor = first.date
        while cursor <= last.date {
            grid.append(cursor)
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
        }

        return grid.enumerated().map { idx, month in
            if let v = present[month] {
                return VO2MaxPoint(date: month, value: v)
            }
            let prev = (0..<idx).reversed().first { present[grid[$0]] != nil }
            let next = (idx + 1..<grid.count).first { present[grid[$0]] != nil }
            switch (prev, next) {
            case let (pI?, nI?):
                let pV = present[grid[pI]]!, nV = present[grid[nI]]!
                let t = Double(idx - pI) / Double(nI - pI)
                return VO2MaxPoint(date: month, value: pV + (nV - pV) * t)
            case let (pI?, nil):
                return VO2MaxPoint(date: month, value: present[grid[pI]]!)
            case let (nil, nI?):
                return VO2MaxPoint(date: month, value: present[grid[nI]]!)
            case (nil, nil):
                return VO2MaxPoint(date: month, value: 0) // unreachable: grid spans present months
            }
        }
    }

    // MARK: - Stage 5 — weighted moving-average smoothing

    /// Convolve the series with a symmetric, odd-length kernel, clamping at the
    /// edges so the endpoints stay anchored. Softens residual month-to-month
    /// jitter without shifting the overall trend. Even-length kernels have no
    /// well-defined center (`radius` would mis-center the window), so they are
    /// rejected and the series is returned unchanged.
    private static func smooth(_ pts: [VO2MaxPoint], kernel: [Double]) -> [VO2MaxPoint] {
        let weightSum = kernel.reduce(0, +)
        guard kernel.count > 1, kernel.count % 2 == 1, weightSum > 0,
              pts.count >= kernel.count else { return pts }
        let radius = kernel.count / 2
        let values = pts.map(\.value)
        let n = values.count
        return pts.enumerated().map { i, p in
            var acc = 0.0, wsum = 0.0
            for (k, w) in kernel.enumerated() {
                let clamped = min(max(i + k - radius, 0), n - 1)
                acc += values[clamped] * w
                wsum += w
            }
            return VO2MaxPoint(date: p.date, value: acc / wsum)
        }
    }

    // MARK: - Helpers

    /// Median of an unsorted array; 0 for empty input.
    private static func median(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return 0 }
        let s = xs.sorted()
        let mid = s.count / 2
        return s.count % 2 == 0 ? (s[mid - 1] + s[mid]) / 2 : s[mid]
    }
}
