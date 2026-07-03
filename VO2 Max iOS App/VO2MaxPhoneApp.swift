import SwiftUI

@main
struct VO2MaxPhoneApp: App {
    @StateObject private var healthKitManager = HealthKitManager()
    @StateObject private var profileStore = ProfileStore()

    var body: some Scene {
        WindowGroup {
            PhoneRootView()
                .environmentObject(healthKitManager)
                .environmentObject(profileStore)
                .onAppear {
                    healthKitManager.requestAuthorization()
                }
        }
    }
}
