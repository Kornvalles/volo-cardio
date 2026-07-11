import SwiftUI

/// Root of the iPhone app: the four design screens (Home, Levels, Trends,
/// Profile).
///
/// On iOS 26+ these sit in a native `TabView`, which earns the system Liquid
/// Glass tab bar (and scroll-to-minimize) for free; there the Home navigation
/// rows simply switch tabs. On iOS 17–25 we keep the hand-built floating
/// `GlassTabBar`, where Home instead *pushes* into Levels/Trends with a back
/// pill. Both paths share one per-tab content builder (`screen(_:)`).
struct PhoneRootView: View {
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore
    @EnvironmentObject var subscription: SubscriptionStore

    @State private var tab: AppTab = Self.initialTab
    /// Legacy-path only: Levels/Trends were reached by pushing from Home (shows
    /// the back pill). The native `TabView` treats them as peer tabs, so this
    /// stays false there.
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
            if #available(iOS 26.0, *) {
                nativeTabs
            } else {
                legacyTabs
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        // Honor larger accessibility text sizes, but cap the very largest so the
        // fixed-size ring and chart graphics don't overflow their frames.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: iOS 26+ — native TabView with system Liquid Glass

    /// The system tab bar renders its own glass and owns selection tint, so tab
    /// items are SF Symbols (the bespoke `Icons` marks stroke a fixed color and
    /// would ignore that tint — they remain in the legacy `GlassTabBar`).
    @available(iOS 26.0, *)
    private var nativeTabs: some View {
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                navScreen(.home, title: "Cardio Fitness")
            }
            Tab("Levels", systemImage: "chart.bar.fill", value: AppTab.levels) {
                navScreen(.levels, title: "Levels")
            }
            Tab("Trends", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.trends) {
                navScreen(.trends, title: "Trends")
            }
            Tab("Profile", systemImage: "person.fill", value: AppTab.profile) {
                navScreen(.profile, title: "Profile")
            }
        }
        // Content scrolls under the bar, letting it minimize into glass.
        .tabBarMinimizeBehavior(.onScrollDown)
    }

    /// Wraps a tab's content in a `NavigationStack` so it earns a standard large
    /// title that collapses to inline on scroll — and, on iOS 26, the scroll-edge
    /// Liquid Glass under the bar. The screen suppresses its own in-content title
    /// via `inNavStack` so the heading isn't duplicated.
    @available(iOS 26.0, *)
    private func navScreen(_ t: AppTab, title: String) -> some View {
        NavigationStack {
            screen(t, inNavStack: true)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.large)
        }
    }

    // MARK: iOS 17–25 — hand-built floating tab bar

    private var legacyTabs: some View {
        ZStack {
            screen(tab)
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

    // MARK: Shared per-tab content

    @ViewBuilder
    private func screen(_ t: AppTab, inNavStack: Bool = false) -> some View {
        switch t {
        case .home:
            if health.latestVO2Max != nil {
                HomeView(onProfile: { select(.profile) },
                         onLevels: { openFromHome(.levels) },
                         onTrends: { openFromHome(.trends) },
                         inNavStack: inNavStack)
            } else {
                // No reading yet: keep the tab bar (and the paywall behind
                // Levels/Trends/Profile) reachable instead of blocking the
                // whole app — otherwise a reviewer with no VO2 Max data can
                // never reach Subscribe. See HealthGateView.
                HealthGateView()
            }
        case .levels:
            gated(.levels) { CategoryView(showBack: fromHome, onBack: { goHome() }, inNavStack: inNavStack) }
        case .trends:
            gated(.trends) { HistoryView(showBack: fromHome, onBack: { goHome() }, inNavStack: inNavStack) }
        case .profile:
            gated(.profile) { ProfileView(inNavStack: inNavStack) }
        }
    }

    /// Home's Levels/Trends rows: switch tabs on the native path (they are peer
    /// tabs), or push with a back pill on the legacy path.
    private func openFromHome(_ destination: AppTab) {
        if #available(iOS 26.0, *) {
            select(destination)
        } else {
            push(destination)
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
                Group {
                    if #available(iOS 26.0, *) {
                        // Secondary Liquid Glass control; neutral glass with the
                        // accent carried by the tinted label.
                        Button(action: openSettings) {
                            Text("Open Settings")
                                .font(.volo(15, weight: .semibold))
                        }
                        .buttonStyle(.glass)
                        .tint(Theme.accent)
                    } else {
                        Button(action: openSettings) {
                            Text("Open Settings")
                                .font(.volo(15, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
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

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
