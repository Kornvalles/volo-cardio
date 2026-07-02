import SwiftUI

struct ContentView: View {
    @EnvironmentObject var health: HealthKitManager

    var body: some View {
        TabView {
            OverviewView()
            LevelsView()
            TrendView()
        }
        .tabViewStyle(.page)
    }
}
