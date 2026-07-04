import SwiftUI

@main
struct VO2MaxPhoneApp: App {
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var profileStore = ProfileStore()
    @StateObject private var subscriptionStore = SubscriptionStore()

    var body: some Scene {
        WindowGroup {
            PhoneRootView()
                .environmentObject(healthKitManager)
                .environmentObject(profileStore)
                .environmentObject(subscriptionStore)
                .onAppear {
                    healthKitManager.requestAuthorization()
                }
        }
    }
}
