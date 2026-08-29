import Foundation
import WatchConnectivity

/// Pushes the Premium entitlement from the iPhone to the watch.
///
/// Volo Premium is bought here, on the phone, but the complication that gates
/// on it runs on the watch — where StoreKit's local transaction store often
/// has not caught up, and where a widget extension cannot go to the network to
/// find out. So the phone, which knows the real answer, tells the watch.
///
/// `updateApplicationContext` is the right transport for this: it holds a
/// single latest-value payload, is delivered in the background even when the
/// watch app is not running, and overwrites rather than queues. See
/// `PremiumBridge` on the watch for the receiving half.
final class WatchSubscriptionBridge: NSObject {
    static let shared = WatchSubscriptionBridge()

    /// Set when `send` is called before the session finishes activating.
    private var pending: Bool?
    /// Last value we successfully handed to WatchConnectivity, so repeated
    /// entitlement refreshes don't churn the context.
    private var lastSent: Bool?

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
        guard WCSession.isSupported() else { return }
        let session = WCSession.default

        guard session.activationState == .activated else {
            pending = isPremium
            return
        }
        // Nothing to talk to yet — remember it for when a watch shows up.
        guard session.isPaired, session.isWatchAppInstalled else {
            pending = isPremium
            return
        }
        guard lastSent != isPremium else { return }

        do {
            try session.updateApplicationContext(["isPremium": isPremium])
            lastSent = isPremium
            pending = nil
        } catch {
            // Not actionable, and not worth surfacing: the watch falls back to
            // its own StoreKit check and, failing that, fails open rather than
            // padlocking. Keep it pending for the next attempt.
            pending = isPremium
        }
    }

    private func flushPending() {
        guard let pending else { return }
        send(isPremium: pending)
    }
}

extension WatchSubscriptionBridge: WCSessionDelegate {
    func session(_ session: WCSession,
                 activationDidCompleteWith activationState: WCSessionActivationState,
                 error: (any Error)?) {
        guard activationState == .activated else { return }
        flushPending()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        // A watch was paired, or the watch app was installed — resend so a
        // freshly set-up watch learns the entitlement immediately.
        lastSent = nil
        flushPending()
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        // Reactivate so a newly paired watch keeps receiving updates.
        lastSent = nil
        session.activate()
    }
}
