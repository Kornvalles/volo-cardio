import Foundation

/// Tri-state Premium entitlement plus the cache the watch app and the
/// complication share.
///
/// **Why this exists.** The complication runs in its own short-lived extension
/// process *on the watch*, but Volo Premium is bought *on the iPhone*.
/// `Transaction.currentEntitlements` inside that extension reads the watch's
/// local StoreKit transaction store, which is routinely empty — a widget
/// extension never goes to the network for it. The old gate treated that empty
/// read as "not subscribed" and rendered the locked face, so paying
/// subscribers saw a padlock on their watch face.
///
/// The fix is to stop asking StoreKit from the extension as the primary source
/// and instead read a value that something authoritative has written:
/// `PremiumBridge` on the watch (fed by `WatchSubscriptionBridge` on the
/// phone). The third state matters — "we have not been told yet" has to be
/// distinguishable from "definitely not subscribed", because only the latter
/// should ever draw a lock.
enum PremiumStatus: String {
    /// An authoritative source confirmed an active entitlement.
    case premium
    /// An authoritative source confirmed there is no active entitlement.
    case free
    /// Nothing trustworthy has answered on this device yet. Callers must
    /// **fail open** here — see `PremiumCache.unlocksPaidFaces`.
    case unknown
}

/// App Group–backed store for `PremiumStatus`, shared by the watch app and the
/// complication extension (two separate processes on the watch).
enum PremiumCache {
    /// Must match the App Group on both watch targets in `project.yml`.
    static let appGroupID = "group.com.kornval.volo"

    private static let key = "premiumStatus"

    /// The shared container. If the App Group is missing or misprovisioned this
    /// falls back to the process's own defaults: the two processes then stop
    /// sharing, the complication sees `.unknown`, and — because `.unknown`
    /// fails open — a subscriber still gets their complication rather than a
    /// padlock. Degraded, never locked out.
    private static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static var status: PremiumStatus {
        get {
            defaults.string(forKey: key).flatMap(PremiumStatus.init(rawValue:)) ?? .unknown
        }
        set {
            defaults.set(newValue.rawValue, forKey: key)
        }
    }

    /// Whether the iPhone has ever reported an entitlement to this watch.
    ///
    /// The phone is the authority — it is where the subscription is bought and
    /// where renewals and revocations land first. Once it has spoken, the
    /// watch's own StoreKit must not downgrade the cached status: an ambiguous
    /// local read would otherwise overwrite `.premium` with `.free`, and the
    /// phone's send-side dedup (`WatchSubscriptionBridge.lastSent`) would see
    /// no change to push and never correct it — re-padlocking the subscriber.
    static var phoneHasReported: Bool {
        get { defaults.bool(forKey: phoneKey) }
        set { defaults.set(newValue, forKey: phoneKey) }
    }

    private static let phoneKey = "premiumStatusReportedByPhone"

    /// Whether the paid complication families should render.
    ///
    /// Deliberately **fails open on `.unknown`**: showing a paid face to
    /// someone who has not subscribed yet is a far cheaper mistake than
    /// padlocking someone who has. The state self-corrects the moment either
    /// device reports authoritatively — the phone app pushes `.free` on
    /// launch, which is the common path for a non-subscriber.
    ///
    /// Flip the `.unknown` arm to `false` if you would rather gate strictly.
    static var unlocksPaidFaces: Bool {
        switch status {
        case .premium: return true
        case .free: return false
        case .unknown: return true
        }
    }
}
