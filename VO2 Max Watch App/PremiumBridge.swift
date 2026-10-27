import Foundation
import StoreKit
import WatchConnectivity
import WidgetKit

/// Keeps the watch's copy of the Premium entitlement current, and pokes the
/// complication whenever it changes.
///
/// Two sources feed it, in order of trust:
///
/// 1. **The iPhone**, over `WCSession` application context. The purchase
///    happens there, so this is the authoritative answer. Application context
///    is delivered even when the watch app is not running and always carries
///    the latest value, which is exactly the semantics we want for a single
///    boolean.
/// 2. **Watch-side StoreKit**, as a fallback for a watch app installed
///    independently of the phone (`WKRunsIndependentlyOfCompanionApp`). This
///    only ever *upgrades* to `.premium`; an empty read is treated as "don't
///    know", never as `.free`, because that is precisely the ambiguity that
///    caused subscribers to see a padlock.
///
/// Writes land in `PremiumCache`, which the complication extension reads.
@MainActor
final class PremiumBridge: NSObject, ObservableObject {
    static let shared = PremiumBridge()

    @Published private(set) var status: PremiumStatus = PremiumCache.status
    /// The phone's custom profile, if it has one. Rides the same application
    /// context as the entitlement — see `ProfileOverride`.
    @Published private(set) var profileOverride: ProfileOverride? = ProfileOverrideCache.value

    private var updatesTask: Task<Void, Never>?

    private override init() {
        super.init()
    }

    /// Call once, from the watch app's entry point.
    func start() {
        activateSession()
        Task { await refreshFromStoreKit() }
        if updatesTask == nil { updatesTask = listenForTransactions() }
    }

    private func activateSession() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        if session.activationState != .activated { session.activate() }
        // Activation may already have happened with a context waiting on it.
        apply(context: session.receivedApplicationContext)
    }

    /// Fallback path: ask the watch's own StoreKit. Only promotes to
    /// `.premium` — see the type doc for why a negative read is not trusted.
    private func refreshFromStoreKit() async {
        if await PremiumProduct.hasActiveEntitlement() {
            record(.premium)
        }
    }

    /// Catch renewals, refunds, and purchases made on this watch.
    private func listenForTransactions() -> Task<Void, Never> {
        Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                guard let self else { return }
                let active = await PremiumProduct.hasActiveEntitlement()
                await MainActor.run {
                    // Only downgrade on a watch that has never heard from a
                    // phone (an independently installed watch app). Otherwise
                    // the phone owns revocation — see `phoneHasReported`.
                    if active {
                        self.record(.premium)
                    } else if !PremiumCache.phoneHasReported {
                        self.record(.free)
                    }
                }
            }
        }
    }

    private func apply(context: [String: Any]) {
        if ProfileOverride.isDescribed(in: context) {
            record(profile: ProfileOverride(context: context))
        }
        guard let isPremium = context["isPremium"] as? Bool else { return }
        PremiumCache.phoneHasReported = true
        record(isPremium ? .premium : .free)
    }

    /// Persist a new status and refresh the complication if it actually moved.
    private func record(_ new: PremiumStatus) {
        guard PremiumCache.status != new else {
            status = new
            return
        }
        PremiumCache.status = new
        status = new
        // Without this the complication keeps serving its cached timeline for
        // up to three hours (`VO2Provider`'s refresh policy) and the padlock
        // lingers long after the entitlement is known.
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Persist the phone's custom profile and re-render the complication with
    /// it if it actually moved.
    private func record(profile new: ProfileOverride?) {
        profileOverride = new
        guard ProfileOverrideCache.value != new else { return }
        ProfileOverrideCache.value = new
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension PremiumBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: (any Error)?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in self.apply(context: context) }
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.apply(context: applicationContext) }
    }
}
