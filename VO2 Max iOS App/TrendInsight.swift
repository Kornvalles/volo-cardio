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

// MARK: - Persistent cache

/// A previously generated insight, persisted so the on-device model isn't re-run
/// for facts we've already phrased. Keyed by `InsightFacts.brief`, which encodes
/// every number — so a cache hit is always valid for the same underlying data.
struct CachedInsight: Codable, Equatable {
    var headline: String
    var detail: String
    var savedAt: Date
}

/// A tiny `UserDefaults`-backed store of model-generated insights. Only real
/// on-device output is cached (the deterministic fallback is already instant),
/// so a hit always represents genuine model phrasing. Capacity-bounded with
/// oldest-first eviction to stay small.
enum InsightCache {
    private static let key = "trendInsightCache.v1"
    private static let capacity = 24

    static func lookup(_ brief: String) -> CachedInsight? { load()[brief] }

    static func store(_ insight: CachedInsight, for brief: String) {
        var map = load()
        map[brief] = insight
        if map.count > capacity {
            let newest = map.sorted { $0.value.savedAt > $1.value.savedAt }.prefix(capacity)
            map = Dictionary(uniqueKeysWithValues: newest.map { ($0.key, $0.value) })
        }
        save(map)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    private static func load() -> [String: CachedInsight] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let map = try? JSONDecoder().decode([String: CachedInsight].self, from: data)
        else { return [:] }
        return map
    }

    private static func save(_ map: [String: CachedInsight]) {
        if let data = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(data, forKey: key)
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
    /// True while showing on-device model output (generating, or a cached model
    /// result) — drives the "· on-device" hint.
    @Published private(set) var usingModel = false
    /// Whether on-device generation is possible on this device. Gates the
    /// "Regenerate" control (regenerating the deterministic fallback is pointless).
    @Published private(set) var isModelAvailable = false

    /// Brief of the most recent request, used only to skip redundant reloads.
    private var lastBrief: String?
    /// Monotonic currency token. Every async write is gated on it still being
    /// current, so a stale generation (a quick range switch, or a superseded
    /// regenerate on the *same* brief) can never overwrite a newer one.
    private var currentToken = 0
    private var generationTask: Task<Void, Never>?
    /// Whether the experimental cache-and-regenerate behavior is on (Profile
    /// toggle). When off, insights are generated fresh every time and nothing is
    /// persisted — the original always-generate behavior.
    private var cachingEnabled = false

    /// Produce an insight for `facts`. With caching on, serves a persisted result
    /// instantly when one exists; otherwise generates on-device (or falls back
    /// deterministically). Pass `forceRegenerate` to bypass both the no-op guard
    /// and the cache and request a fresh model phrasing.
    func load(_ facts: InsightFacts, cachingEnabled: Bool = false, forceRegenerate: Bool = false) {
        let modeChanged = cachingEnabled != self.cachingEnabled
        self.cachingEnabled = cachingEnabled
        refreshModelAvailability()

        // A pure toggle flip on the same facts: don't re-run the model (the shown
        // insight is still valid for this data).
        if !forceRegenerate, lastBrief == facts.brief {
            guard modeChanged, cachingEnabled else { return }
            if let cached = InsightCache.lookup(facts.brief) {
                // Caching just turned on and we have a stored result — adopt it,
                // and invalidate any in-flight generation so it can't land later
                // and clobber the cached result we're showing now.
                currentToken += 1
                generationTask?.cancel()
                usingModel = true
                state = .ready(headline: cached.headline, detail: cached.detail)
            } else if usingModel, case let .ready(headline, detail) = state {
                // Caching just turned on and we're already showing model output
                // that was generated while caching was off — persist it now so a
                // revisit doesn't re-run the model.
                InsightCache.store(CachedInsight(headline: headline, detail: detail, savedAt: Date()),
                                   for: facts.brief)
            }
            // Otherwise (no cache, nothing to persist) let any in-flight
            // generation finish — with caching now on it will persist normally.
            return
        }

        lastBrief = facts.brief
        currentToken += 1
        let token = currentToken
        generationTask?.cancel()   // supersede any in-flight generation

        // Serve a persisted (model-generated) insight immediately — no re-run.
        if cachingEnabled, !forceRegenerate, let cached = InsightCache.lookup(facts.brief) {
            usingModel = true
            state = .ready(headline: cached.headline, detail: cached.detail)
            return
        }

        #if canImport(FoundationModels)
        if #available(iOS 26, *), isModelAvailable {
            state = .loading
            usingModel = true
            let brief = facts.brief
            generationTask = Task { await generate(facts, brief: brief, token: token) }
            return
        }
        #endif
        applyFallback(facts)
    }

    private func refreshModelAvailability() {
        #if canImport(FoundationModels)
        if #available(iOS 26, *), case .available = SystemLanguageModel.default.availability {
            isModelAvailable = true
            return
        }
        #endif
        isModelAvailable = false
    }

    private func applyFallback(_ facts: InsightFacts) {
        usingModel = false   // template output — no "· on-device" tag
        let f = TrendInsightFallback.phrasing(facts)
        state = .ready(headline: f.headline, detail: f.detail)
    }

    #if canImport(FoundationModels)
    @available(iOS 26, *)
    private func generate(_ facts: InsightFacts, brief: String, token: Int) async {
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
            // Bail if a newer request has since superseded this one.
            guard token == currentToken else { return }
            let headline = clampHeadline(result.content.headline)
            let detail = result.content.detail
            state = .ready(headline: headline, detail: detail)
            // Persist so this brief never needs the model again (until regenerated)
            // — only when the experimental cache is enabled.
            if cachingEnabled {
                InsightCache.store(CachedInsight(headline: headline, detail: detail, savedAt: Date()),
                                   for: brief)
            }
        } catch {
            guard token == currentToken else { return }
            // Guardrails tripped, model unloaded mid-flight, etc. — degrade cleanly.
            applyFallback(facts)
        }
        // On success `usingModel` stays true — the shown insight is on-device
        // output (fresh or cached), so the "· on-device" tag is consistent. The
        // spinner is driven by `state`, not this flag, and `applyFallback` clears
        // it when we degrade.
    }
    #endif
}
