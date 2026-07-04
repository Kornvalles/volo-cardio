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
        } catch {
            errorMessage = "Couldn’t load subscription options. Check your connection and try again."
        }
        didAttemptLoad = true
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
        #endif
    }

    /// Recompute `isSubscribed` from StoreKit (or the debug override).
    func refreshEntitlement() async {
        if let mock = mockOverride { isSubscribed = mock; return }
        isSubscribed = await PremiumProduct.hasActiveEntitlement()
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

    /// Keep entitlement in sync with renewals, refunds, and purchases made on
    /// other devices.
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
