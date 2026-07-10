import Foundation
import Combine

/// Natural-language "what does my trend mean" insight for the Trends screen.
///
/// Design rule (from the on-device-AI research): the language model NEVER
/// computes numbers. Every figure — the delta, average, peak, fitness level —
/// is derived in plain Swift here as `InsightFacts`; the model only *phrases*
/// those facts. On iOS 26+ Apple-Intelligence devices that phrasing comes from
/// the on-device Foundation Models framework; everywhere else (iOS < 26,
/// ineligible device, AI disabled, model still downloading) it falls back to a
/// deterministic template, so the feature always renders something sensible.

// MARK: - Deterministic facts

/// The exact, pre-computed story of a normalized VO₂ Max series. `Sendable` so
/// it can cross into the model actor unchanged.
struct InsightFacts: Sendable, Equatable {
    let rangeLabel: String   // "6 months", "1 year", "All time"
    let start: Double
    let current: Double
    let delta: Double
    let average: Double
    let peak: Double
    let levelName: String    // e.g. "Above Average"
    let improving: Bool

    /// Build from an ascending series (ideally already normalized) plus
    /// demographics. Returns nil when there isn't enough data to say anything.
    static func make(points: [VO2MaxPoint], rangeLabel: String, sex: Biosex, age: Int) -> InsightFacts? {
        guard let first = points.first, let last = points.last, points.count >= 2 else { return nil }
        let values = points.map(\.value)
        let level = VO2MaxClassifier.level(for: last.value, sex: sex, age: age)
        return InsightFacts(
            rangeLabel: rangeLabel,
            start: first.value,
            current: last.value,
            delta: last.value - first.value,
            average: values.reduce(0, +) / Double(values.count),
            peak: values.max() ?? last.value,
            levelName: level.name,
            improving: last.value >= first.value)
    }

    /// Compact factual brief handed to the model as the prompt payload. Only the
    /// numbers here may appear in the output — the model is told not to invent.
    var brief: String {
        """
        Metric: VO2 max (cardio fitness), unit ml/kg·min. Higher is better.
        Window: last \(rangeLabel).
        Start: \(fmt(start)). Current: \(fmt(current)). Change: \(signed(delta)) (\(improving ? "up" : "down")).
        Average: \(fmt(average)). Peak: \(fmt(peak)).
        Current fitness level: \(levelName).
        """
    }

    // Force a POSIX decimal point so the model always sees "43.1", never a
    // locale-formatted "43,1" that could confuse the figures it echoes back.
    private func fmt(_ v: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), v)
    }
    private func signed(_ v: Double) -> String { (v >= 0 ? "+" : "") + fmt(v) }
}

// MARK: - Deterministic fallback phrasing

enum TrendInsightFallback {
    static func phrasing(_ f: InsightFacts) -> (headline: String, detail: String) {
        let mag = String(format: "%.1f", abs(f.delta))
        if f.improving && f.delta >= 0.5 {
            return ("Trending up",
                    "Your cardio fitness climbed +\(mag) over the last \(f.rangeLabel.lowercased()), sitting in the \(f.levelName) range.")
        } else if !f.improving && f.delta <= -0.5 {
            return ("Slightly down",
                    "Your VO₂ Max eased −\(mag) over the last \(f.rangeLabel.lowercased()). A few outdoor workouts can nudge it back up.")
        } else {
            return ("Holding steady",
                    "Your cardio fitness has held around \(String(format: "%.1f", f.average)) over the last \(f.rangeLabel.lowercased()), in the \(f.levelName) range.")
        }
    }
}

// MARK: - Foundation Models output shape (iOS 26+)

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26, *)
@Generable
struct GeneratedTrendInsight {
    // Example-driven descriptions steer the model far better than "2–4 words"
    // alone; `clampHeadline` then hard-guarantees the length. (Regex-constrained
    // decoding was tried but the on-device model rejects the pattern at runtime,
    // and bare regex literals are unavailable in the project's Swift 5 mode.)
    @Guide(description: "A headline of 2 to 4 words describing the trend direction. Examples: \"Trending up\", \"Steady climb\", \"Holding strong\", \"Slightly down\". No numbers, no punctuation, no full sentences.")
    var headline: String

    @Guide(description: "One encouraging, plain-language sentence (max ~22 words) explaining the trend. Use only the figures provided; do not invent numbers.")
    var detail: String
}

/// Trailing filler words dropped so a clamped headline reads as a phrase, not a
/// dangling fragment ("Great progress in your" → "Great progress").
private let headlineStopWords: Set<String> = [
    "in", "the", "your", "a", "an", "and", "of", "to", "that", "with",
    "is", "are", "for", "on", "at", "as", "my", "you", "we", "so", "its",
]

/// Guarantee a clean 2–4 word headline regardless of what the model returns.
/// The model reliably leads with a punchy phrase, then a dash/period and more
/// ("Fantastic progress — you're unlocking…"), so we keep only that first
/// clause, cap it at four words, and trim trailing filler.
@available(iOS 26, *)
func clampHeadline(_ s: String) -> String {
    let punct = CharacterSet(charactersIn: ".,!?;:\"'()")
    func words(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })   // any whitespace, incl. tabs/newlines
            .map { $0.trimmingCharacters(in: punct) }
            .filter { !$0.isEmpty }
    }

    // Prefer the model's leading clause (up to the first dash/period).
    let boundaries = CharacterSet(charactersIn: "—–-.,!?;:\n")
    let head: String
    if let idx = s.unicodeScalars.firstIndex(where: { boundaries.contains($0) }) {
        head = String(String.UnicodeScalarView(s.unicodeScalars[..<idx]))
    } else {
        head = s
    }

    // If the clause is too short to satisfy the 2-word minimum, fall back to the
    // whole string before clamping.
    var w = words(in: head)
    if w.count < 2 { w = words(in: s) }
    w = Array(w.prefix(4))
    while w.count > 2, let last = w.last, headlineStopWords.contains(last.lowercased()) {
        w.removeLast()
    }
    // Hard-guarantee the 2–4 word contract; a degenerate 0–1 word result (model
    // returned almost nothing) becomes a safe two-word default.
    return w.count >= 2 ? w.joined(separator: " ") : "Your trend"
}
#endif

// MARK: - Engine

/// Drives the insight for a set of facts and publishes its state. Reused across
/// range changes; identical facts are not recomputed.
@MainActor
final class InsightEngine: ObservableObject {
    enum State: Equatable {
        case loading
        case ready(headline: String, detail: String)
    }

    @Published private(set) var state: State = .loading
    /// True while the on-device model is generating (drives the "thinking" hint).
    @Published private(set) var usingModel = false

    /// The brief of the most recent request; also the "is this still current?"
    /// token. Every async state write is gated on matching it, so a stale
    /// generation (e.g. from a quick range switch) can never overwrite a newer
    /// one. Updated on the main actor, read on the main actor — no data race.
    private var lastBrief: String?
    private var generationTask: Task<Void, Never>?

    /// Produce an insight for `facts`. No-op if the facts are unchanged.
    func load(_ facts: InsightFacts) {
        guard lastBrief != facts.brief else { return }
        lastBrief = facts.brief
        generationTask?.cancel()   // supersede any in-flight generation

        #if canImport(FoundationModels)
        if #available(iOS 26, *), case .available = SystemLanguageModel.default.availability {
            state = .loading
            usingModel = true
            let brief = facts.brief
            generationTask = Task { await generate(facts, brief: brief) }
            return
        }
        #endif
        usingModel = false
        applyFallback(facts)
    }

    private func applyFallback(_ facts: InsightFacts) {
        let f = TrendInsightFallback.phrasing(facts)
        state = .ready(headline: f.headline, detail: f.detail)
    }

    #if canImport(FoundationModels)
    @available(iOS 26, *)
    private func generate(_ facts: InsightFacts, brief: String) async {
        let session = LanguageModelSession {
            """
            You are a concise, encouraging fitness coach inside a VO2 max app.
            You are given factual stats about the user's cardio fitness. Write a
            short, plain-language insight. Never invent, round, or alter numbers —
            use only the figures provided, and prefer describing direction and
            fitness level over reciting digits. Stay positive and specific.
            """
        }
        do {
            let result = try await session.respond(
                to: Prompt(brief),
                generating: GeneratedTrendInsight.self,
                includeSchemaInPrompt: false,
                options: GenerationOptions(temperature: 0.4))
            // Bail if a newer request has since superseded this one — it owns
            // `state`/`usingModel` now.
            guard brief == lastBrief else { return }
            state = .ready(headline: clampHeadline(result.content.headline),
                           detail: result.content.detail)
        } catch {
            guard brief == lastBrief else { return }
            // Guardrails tripped, model unloaded mid-flight, etc. — degrade cleanly.
            applyFallback(facts)
        }
        // Only the current generation clears the spinner.
        if brief == lastBrief { usingModel = false }
    }
    #endif
}
