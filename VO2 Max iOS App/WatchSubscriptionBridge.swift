import Foundation
import WatchConnectivity

/// Pushes the Premium entitlement and the custom profile from the iPhone to
/// the watch.
///
/// Volo Premium is bought here, on the phone, but the complication that gates
/// on it runs on the watch — where StoreKit's local transaction store often
/// has not caught up, and where a widget extension cannot go to the network to
/// find out. So the phone, which knows the real answer, tells the watch. The
/// custom profile rides along so the watch classifies readings the same way
/// (see `ProfileOverride`).
///
/// `updateApplicationContext` is the right transport for this: it holds a
/// single latest-value payload, is delivered in the background even when the
/// watch app is not running, and overwrites rather than queues. Because it
/// overwrites, every send carries the whole `context`, never just the field
/// that changed. See `PremiumBridge` on the watch for the receiving half.
///
/// Main-actor isolated: `send` is called from the main actor while the
/// `WCSessionDelegate` callbacks arrive on a background queue, and both touch
/// `context`/`lastSent`. The delegate methods hop to the main actor.
@MainActor
final class WatchSubscriptionBridge: NSObject {
    static let shared = WatchSubscriptionBridge()

    /// Latest values to mirror on the watch. Kept after a successful send so a
    /// newly paired watch or freshly installed watch app can be brought up to
    /// date from it.
    private var context: [String: Any] = [:]
    /// Last payload successfully handed to WatchConnectivity, so repeated
    /// entitlement refreshes don't churn the context.
    private var lastSent: NSDictionary?

    private override init() {
        super.init()
    }

    /// Call once, from the phone app's entry point.
    func start() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        if session.activationState != .activated { session.activate() }
    }

    /// Tell the watch the current entitlement. Cheap to call on every refresh.
    func send(isPremium: Bool) {
        context["isPremium"] = isPremium
        flush()
    }

    /// Tell the watch the custom profile; nil means "use Health's values".
    func send(profile: ProfileOverride?) {
        context.merge(ProfileOverride.contextEntries(for: profile)) { _, new in new }
        flush()
    }

    private func flush() {
        guard WCSession.isSupported(), !context.isEmpty else { return }
        let session = WCSession.default
        // Not activated, or nothing to talk to yet — `context` is kept and
        // flushed on activation or when a watch shows up.
        guard session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled else { return }

        let payload = context as NSDictionary
        guard lastSent != payload else { return }
        do {
            try session.updateApplicationContext(context)
            lastSent = payload
        } catch {
            // Not actionable, and not worth surfacing: the watch falls back to
            // its own StoreKit check and, failing that, fails open rather than
            // padlocking. `lastSent` is unchanged, so the next flush retries.
        }
    }
}

extension WatchSubscriptionBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: (any Error)?) {
        guard activationState == .activated else { return }
        Task { @MainActor in self.flush() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        // A watch was paired, or the watch app was installed — resend so a
        // freshly set-up watch learns the entitlement immediately.
        Task { @MainActor in
            self.lastSent = nil
            self.flush()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate so a newly paired watch keeps receiving updates.
        Task { @MainActor in self.lastSent = nil }
        session.activate()
    }
}
