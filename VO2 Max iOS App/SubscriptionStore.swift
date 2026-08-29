import StoreKit
import SwiftUI

/// StoreKit 2 store for Volo Premium, injected via `.environmentObject` like
/// `HealthKitManager` and `ProfileStore`. Publishes the current entitlement so
/// the paywall gate in `PhoneRootView` can show or hide the paid screens, loads
/// the subscription products for the purchase sheet, and drives purchase /
/// restore. Everything bills to the user's Apple account — no backend.
@MainActor
final class SubscriptionStore: ObservableObject {
    /// The loaded subscription products, cheapest first.
    @Published private(set) var products: [Product] = []
    /// Set once `loadProducts()` has run, so the paywall can tell "still
    /// loading" from "loaded but empty."
    @Published private(set) var didAttemptLoad = false
    /// Whether Premium is currently unlocked.
    @Published private(set) var isSubscribed = false
    /// The product id currently being purchased, for per-button spinners.
    @Published var purchasing: String?
    /// A user-facing error from the last purchase / restore attempt.
    @Published var errorMessage: String?
    /// Product ids for which the signed-in Apple ID is still eligible for the
    /// introductory free trial. Drives the trial copy on the paywall — we only
    /// promise a trial to users who will actually receive one (intro offers are
    /// one per subscription group per Apple ID).
    @Published private(set) var trialEligibleProductIDs: Set<String> = []

    /// DEBUG override from `-mockPremium 1|0`, so both states can be previewed
    /// without a real transaction. `nil` in Release and when the arg is absent.
    private let mockOverride: Bool?
    private var updatesTask: Task<Void, Never>?

    init() {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "mockPremium") != nil {
            mockOverride = UserDefaults.standard.bool(forKey: "mockPremium")
        } else {
            mockOverride = nil
        }
        #else
        mockOverride = nil
        #endif

        if let mock = mockOverride { isSubscribed = mock }
        updatesTask = listenForTransactions()
        Task {
            await loadProducts()
            await refreshEntitlement()
        }
    }

    deinit { updatesTask?.cancel() }

    var monthly: Product? { products.first { $0.id == PremiumProduct.monthly } }
    var yearly: Product? { products.first { $0.id == PremiumProduct.yearly } }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: PremiumProduct.all)
            products = loaded.sorted { $0.price < $1.price }
            await refreshIntroEligibility()
        } catch {
            errorMessage = "Couldn’t load subscription options. Check your connection and try again."
        }
        didAttemptLoad = true
    }

    /// Recompute introductory free-trial eligibility for each loaded product.
    /// Eligibility is per subscription group and per Apple ID, so only StoreKit
    /// can answer it — it can't be inferred from the product alone.
    func refreshIntroEligibility() async {
        var eligible: Set<String> = []
        for product in products {
            guard let sub = product.subscription, sub.introductoryOffer != nil else { continue }
            if await sub.isEligibleForIntroOffer { eligible.insert(product.id) }
        }
        trialEligibleProductIDs = eligible
    }

    /// True when there are no real StoreKit products to show but we're in a
    /// DEBUG build — the paywall then shows placeholder plans so the flow can be
    /// demoed on a device without App Store Connect or the Xcode StoreKit config.
    /// Always false in Release.
    var canUseDebugMocks: Bool {
        #if DEBUG
        return didAttemptLoad && products.isEmpty
        #else
        return false
        #endif
    }

    /// DEBUG-only: unlock Premium in-memory for a placeholder "purchase."
    func debugUnlock() {
        #if DEBUG
        isSubscribed = true
        WatchSubscriptionBridge.shared.send(isPremium: true)
        #endif
    }

    /// Recompute `isSubscribed` from StoreKit (or the debug override), and
    /// relay the result to the watch.
    ///
    /// The relay is not optional bookkeeping: the watch complication gates on
    /// this entitlement but cannot resolve it itself (its extension's StoreKit
    /// transaction store is usually empty), so the phone is the only reliable
    /// source. See `WatchSubscriptionBridge`.
    func refreshEntitlement() async {
        if let mock = mockOverride {
            isSubscribed = mock
            WatchSubscriptionBridge.shared.send(isPremium: mock)
            return
        }
        isSubscribed = await PremiumProduct.hasActiveEntitlement()
        WatchSubscriptionBridge.shared.send(isPremium: isSubscribed)
    }

    func purchase(_ product: Product) async {
        errorMessage = nil
        purchasing = product.id
        defer { purchasing = nil }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlement()
                } else {
                    errorMessage = "Your purchase couldn’t be verified."
                }
            case .userCancelled:
                break
            case .pending:
                errorMessage = "Your purchase is pending approval."
            @unknown default:
                break
            }
        } catch {
            errorMessage = "The purchase didn’t go through. Please try again."
        }
    }

    /// Restore purchases via the App Store (Settings-free — uses the Apple ID).
    func restore() async {
        errorMessage = nil
        do {
            try await AppStore.sync()
            await refreshEntitlement()
            if !isSubscribed {
                errorMessage = "No active subscription found for this Apple ID."
            }
        } catch {
            errorMessage = "Restore didn’t complete. Please try again."
        }
    }

    /// Handle the result of the system offer code redemption sheet
    /// (`.offerCodeRedemption`, presented from the paywall).
    ///
    /// A successful redemption entitles the Apple ID to the subscription just
    /// like a purchase does, and StoreKit emits the transaction on
    /// `Transaction.updates` — which `listenForTransactions()` already
    /// finishes. So all we do here is re-check the entitlement (the sheet can
    /// return before the listener has processed the transaction) and surface
    /// failures the sheet itself didn't already explain.
    func handleOfferCodeRedemption(_ result: Result<Void, any Error>) async {
        switch result {
        case .success:
            errorMessage = nil
            await refreshEntitlement()
        case .failure(let error):
            // The sheet reports invalid/expired codes inline; only a genuine
            // failure reaches us. A dismissal isn't an error.
            if let storeError = error as? StoreKitError, case .userCancelled = storeError { return }
            errorMessage = "That code couldn’t be redeemed. Please check it and try again."
        }
    }

    /// Keep entitlement in sync with renewals, refunds, and purchases made on
    /// other devices, and with offer codes redeemed outside the app (in the App
    /// Store or via a redemption URL).
    private func listenForTransactions() -> Task<Void, Never> {
        Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await self?.refreshEntitlement()
            }
        }
    }
}
