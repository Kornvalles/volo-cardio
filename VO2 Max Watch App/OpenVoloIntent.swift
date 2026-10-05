import AppIntents

/// Opens Volo from the Control Center / Smart Stack / Action button control.
///
/// Compiled into both the watch app and the complication extension: the system
/// only brings the app forward for an `openAppWhenRun` intent that the app
/// target itself also declares.
@available(watchOS 26.0, *)
struct OpenVoloIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Volo Cardio"
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}
