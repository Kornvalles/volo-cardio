import StoreKit

/// Shared subscription definitions used by the iPhone app and the watch
/// complication. Physically lives in the watch app folder but is compiled into
/// multiple targets via explicit `sources:` entries in `project.yml` (same
/// pattern as `VO2MaxClassifier` / `Theme`).
///
/// Volo Premium unlocks the Levels, Trends, and Profile screens (and the larger
/// watch complications). The Home glance stays free.
enum PremiumProduct {
    /// App Store Connect product identifiers for the auto-renewable subscription.
    static let monthly = "com.kornval.volo.premium.monthly"
    static let yearly = "com.kornval.volo.premium.yearly"

    /// Every identifier that grants Premium — used for `Product.products(for:)`
    /// and for matching entitlements.
    static let all: [String] = [monthly, yearly]

    /// True when the signed-in Apple ID holds an active Volo Premium
    /// entitlement. Reads directly from StoreKit, so it works app-wide and in
    /// extensions (the complication) without a shared app group.
    static func hasActiveEntitlement() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard all.contains(transaction.productID) else { continue }
            if transaction.revocationDate != nil { continue }
            if let expiry = transaction.expirationDate, expiry < Date() {
                // Past its expiry date but still entitled during a billing
                // grace period — `currentEntitlements` includes those on
                // purpose, and dropping them locked out subscribers whose
                // renewal payment was being retried.
                guard await transaction.subscriptionStatus?.state == .inGracePeriod else { continue }
            }
            return true
        }
        return false
    }
}
