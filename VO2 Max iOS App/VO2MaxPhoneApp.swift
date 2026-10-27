import SwiftUI

@main
struct VO2MaxPhoneApp: App {
    // Registers the HealthKit background observers on the launch path —
    // see `PhoneAppDelegate` for why a view's `.onAppear` won't do.
    @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var profileStore = ProfileStore()
    @StateObject private var subscriptionStore = SubscriptionStore()
    @StateObject private var workoutStore = WorkoutStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            PhoneRootView()
                .syncsHomeWidget()
                .environmentObject(healthKitManager)
                .environmentObject(profileStore)
                .environmentObject(subscriptionStore)
                .environmentObject(workoutStore)
                .onAppear {
                    healthKitManager.requestAuthorization()
                    workoutStore.requestAuthorization()
                    // Open the channel that carries the Premium entitlement and
                    // the custom profile to the watch.
                    WatchSubscriptionBridge.shared.start()
                    WatchSubscriptionBridge.shared.send(profile: profileStore.manualOverride)
                }
                .onChange(of: profileStore.manualOverride) { _, override in
                    WatchSubscriptionBridge.shared.send(profile: override)
                }
                // Entitlements can change while Volo isn't in front — an offer
                // code redeemed in the App Store or through a redemption URL, a
                // purchase on another device, a lapsed renewal. `SubscriptionStore`
                // listens to `Transaction.updates` for the live case; re-reading
                // `currentEntitlements` on foreground covers the rest.
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    Task { await subscriptionStore.refreshEntitlement() }
                    // Health data can have moved on while the app sat warm in
                    // the background; without this the Trends training overlay
                    // stayed stale until a manual pull-to-refresh.
                    Task {
                        await healthKitManager.refresh()
                        await workoutStore.refresh()
                    }
                }
        }
    }
}
