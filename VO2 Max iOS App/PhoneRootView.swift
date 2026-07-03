import SwiftUI

/// Root of the iPhone app: the three design screens (Today, Category, History)
/// as swipeable pages on pure black.
struct PhoneRootView: View {
    @EnvironmentObject var health: HealthKitManager

    @State private var page = initialPage

    /// Debug aid: launch with "-screen 1|2" to open on Category/History.
    private static var initialPage: Int {
        #if DEBUG
        return UserDefaults.standard.integer(forKey: "screen")
        #else
        return 0
        #endif
    }

    var body: some View {
        Group {
            if health.latestVO2Max != nil {
                TabView(selection: $page) {
                    TodayView().tag(0)
                    CategoryView().tag(1)
                    HistoryView().tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
                .indexViewStyle(.page(backgroundDisplayMode: .never))
            } else {
                TodayView()
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }
}
