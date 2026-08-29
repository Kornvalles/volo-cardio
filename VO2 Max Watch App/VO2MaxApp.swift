import SwiftUI

@main
struct VO2MaxApp: App {
    @StateObject private var healthKitManager = HealthKitManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(healthKitManager)
                .onAppear {
                    healthKitManager.requestAuthorization()
                    // Receive the Premium entitlement from the phone and keep
                    // the complication's cached copy fresh.
                    PremiumBridge.shared.start()
                }
        }
    }
}
