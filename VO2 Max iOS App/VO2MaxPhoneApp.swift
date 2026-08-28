import SwiftUI

@main
struct VO2MaxPhoneApp: App {
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var profileStore = ProfileStore()
    @StateObject private var subscriptionStore = SubscriptionStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            PhoneRootView()
                .environmentObject(healthKitManager)
                .environmentObject(profileStore)
                .environmentObject(subscriptionStore)
                .onAppear {
                    healthKitManager.requestAuthorization()
                }
                // Entitlements can change while Volo isn't in front — an offer
                // code redeemed in the App Store or through a redemption URL, a
                // purchase on another device, a lapsed renewal. `SubscriptionStore`
                // listens to `Transaction.updates` for the live case; re-reading
                // `currentEntitlements` on foreground covers the rest.
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task { await subscriptionStore.refreshEntitlement() }
                }
        }
    }
}
