import SwiftUI

/// Root of the iPhone app: the four design screens (Home, Levels, Trends,
/// Profile) behind a floating glass tab bar. Home can also push into Levels or
/// Trends with a back pill; the tab bar always clears that pushed state.
struct PhoneRootView: View {
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore
    @EnvironmentObject var subscription: SubscriptionStore

    @State private var tab: AppTab = Self.initialTab
    @State private var fromHome = false

    /// Debug aid: launch with "-screen 1|2|3" to open on Levels/Trends/Profile.
    private static var initialTab: AppTab {
        #if DEBUG
        switch UserDefaults.standard.integer(forKey: "screen") {
        case 1: return .levels
        case 2: return .trends
        case 3: return .profile
        default: return .home
        }
        #else
        return .home
        #endif
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            tabbed
        }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        // Honor larger accessibility text sizes, but cap the very largest so the
        // fixed-size ring and chart graphics don't overflow their frames.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var tabbed: some View {
        ZStack {
            content
                .id(tab)
                .transition(.asymmetric(
                    insertion: .offset(x: 30).combined(with: .opacity),
                    removal: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GlassTabBar(tab: tab, showLabels: true, select: select)
                .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .home:
            if health.latestVO2Max != nil {
                HomeView(onProfile: { select(.profile) },
                         onLevels: { push(.levels) },
                         onTrends: { push(.trends) })
            } else {
                // No reading yet: keep the tab bar (and the paywall behind
                // Levels/Trends/Profile) reachable instead of blocking the
                // whole app — otherwise a reviewer with no VO2 Max data can
                // never reach Subscribe. See HealthGateView.
                HealthGateView()
            }
        case .levels:
            gated(.levels) { CategoryView(showBack: fromHome, onBack: { goHome() }) }
        case .trends:
            gated(.trends) { HistoryView(showBack: fromHome, onBack: { goHome() }) }
        case .profile:
            gated(.profile) { ProfileView() }
        }
    }

    /// Home is always free; Levels, Trends, and Profile require Premium. When
    /// locked, show the paywall gate in place of the screen (keeping the Home
    /// back pill when the screen was pushed from Home).
    @ViewBuilder
    private func gated<Content: View>(_ feature: PremiumFeature,
                                      @ViewBuilder content: () -> Content) -> some View {
        if subscription.isSubscribed {
            content()
        } else {
            LockedFeatureView(feature: feature, showBack: fromHome, onBack: { goHome() })
        }
    }

    /// Tab-bar taps: switch instantly and clear any pushed-from-Home state.
    private func select(_ destination: AppTab) {
        fromHome = false
        tab = destination
    }

    /// Home navigation rows: push into a screen with a back pill and slide-in.
    private func push(_ destination: AppTab) {
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.34)) {
            fromHome = true
            tab = destination
        }
    }

    private func goHome() {
        fromHome = false
        tab = .home
    }
}

/// Shown before the first reading loads: a spinner, an empty-state prompt, or an
/// authorization error.
private struct HealthGateView: View {
    @EnvironmentObject var health: HealthKitManager
    /// Fallback so the spinner can never hang forever if the HealthKit
    /// authorization callback is slow or never returns — after a short wait we
    /// fall through to the actionable empty state (with the Open Settings hint).
    @State private var timedOut = false

    var body: some View {
        VStack(spacing: 12) {
            if let error = health.authorizationError {
                Text(error)
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.6))
                    .multilineTextAlignment(.center)
            } else if health.authorizationRequested || timedOut {
                Text("No reading yet")
                    .font(.volo(17, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Take an outdoor walk, run, or hike with your Apple Watch to generate a Cardio Fitness estimate.")
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.55))
                    .multilineTextAlignment(.center)
                Text("Already have data? Make sure Volo can read Cardio Fitness in Settings › Health › Data Access & Devices.")
                    .font(.volo(13))
                    .foregroundStyle(Theme.label(0.55))
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings")
                        .font(.volo(15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.top, 8)
            } else {
                ProgressView()
                    .tint(Theme.label(0.6))
                Text("Reading Health data…")
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.6))
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            timedOut = true
        }
    }
}
