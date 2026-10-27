import SwiftUI

@main
struct VO2MaxApp: App {
    // Registers the HealthKit background observer on the launch path — see
    // `WatchAppDelegate` for why a view's `.onAppear` won't do.
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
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
