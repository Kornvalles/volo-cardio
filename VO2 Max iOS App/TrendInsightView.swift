import SwiftUI

/// A single on-device AI insight card under the Trends chart: a short headline
/// plus one plain-language sentence about where the user's cardio fitness is
/// heading. Phrasing comes from Apple's on-device Foundation Models on iOS 26+
/// eligible devices, and from a deterministic template everywhere else — the
/// card looks and behaves the same either way. Visuals reuse the app's tokens
/// (pure-black surface, single #30D158 accent, SF Pro) to sit naturally beside
/// the existing Average/Peak cards.
struct TrendInsightView: View {
    let facts: InsightFacts
    @EnvironmentObject private var profile: ProfileStore
    @StateObject private var engine = InsightEngine()

    private var isLoading: Bool {
        if case .loading = engine.state { return true }
        return false
    }

    /// Experimental caching + regenerate (Profile → Experimental).
    private var cachingEnabled: Bool { profile.cacheInsights }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            switch engine.state {
            case .loading:
                placeholder
            case let .ready(headline, detail):
                VStack(alignment: .leading, spacing: 6) {
                    Text(headline)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(detail)
                        .font(.system(size: 14))
                        .lineSpacing(14 * 0.4)
                        .foregroundStyle(Theme.label(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity)
                // Combine only the insight text so the Regenerate button in the
                // header stays an independent, actionable VoiceOver element.
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 16))
        .animation(.easeOut(duration: 0.25), value: engine.state)
        .onAppear { engine.load(facts, cachingEnabled: cachingEnabled) }
        .onChange(of: facts) { engine.load(facts, cachingEnabled: cachingEnabled) }
        .onChange(of: cachingEnabled) { engine.load(facts, cachingEnabled: cachingEnabled, forceRegenerate: false) }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("INSIGHT")
                .font(.system(size: 12))
                .tracking(12 * 0.06)
                .foregroundStyle(Theme.label(0.45))
            if engine.usingModel {
                Text("· on-device")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.label(0.3))
                    .accessibilityHidden(true)
            }

            // Regenerate: request a fresh model phrasing on demand. Part of the
            // experimental cache feature, so only shown when it's enabled and
            // on-device generation is possible (the fallback is fixed text).
            if cachingEnabled && engine.isModelAvailable {
                Spacer(minLength: 8)
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.label(0.5))
                        .accessibilityHidden(true)
                } else {
                    Button {
                        engine.load(facts, cachingEnabled: cachingEnabled, forceRegenerate: true)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.label(0.6))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Generate a new insight")
                }
            }
        }
    }

    /// Skeleton shown while the model is generating (typically a beat or two on
    /// first run). Two dim bars stand in for the headline and sentence.
    private var placeholder: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.white(0.12))
                .frame(width: 130, height: 15)
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.white(0.08))
                .frame(maxWidth: .infinity)
                .frame(height: 13)
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.white(0.08))
                .frame(width: 180, height: 13)
        }
        .redacted(reason: .placeholder)
        .accessibilityLabel("Generating insight")
    }
}
