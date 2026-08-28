import StoreKit
import SwiftUI

/// Legal links App Review (Guideline 3.1.2) requires on the purchase screen:
/// Apple's standard Terms of Use (EULA) and Volo's hosted privacy policy. The
/// same two links also appear in the App Store description metadata.
enum PaywallLinks {
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://www.kornval.com/volo/privacy")!
}

/// "Redeem code" — opens the system offer code redemption sheet
/// (`.offerCodeRedemption`), so a subscription offer code from App Store Connect
/// can be redeemed without leaving Volo. The sheet runs the whole flow itself,
/// including telling the user about invalid or expired codes; the resulting
/// transaction arrives on `Transaction.updates`.
struct RedeemCodeButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Redeem code")
                .font(.volo(15, weight: .medium))
                .foregroundStyle(Theme.label(0.55))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Enter a subscription offer code")
    }
}

/// The three paid screens, for labeling the gate.
enum PremiumFeature {
    case levels, trends, profile

    var title: String {
        switch self {
        case .levels: return "Levels"
        case .trends: return "Trends"
        case .profile: return "Profile"
        }
    }

    var blurb: String {
        switch self {
        case .levels: return "See exactly where your Cardio Fitness sits across all five levels, with the full age- and sex-adjusted scale."
        case .trends: return "Track how your VO₂ Max moves over 6 months, a year, or all time, with your average and peak."
        case .profile: return "Fine-tune the age and biological sex Volo uses, and review every reading from Apple Health."
        }
    }
}

/// Shown in place of a paid screen when Premium isn't active: a green
/// "Unlock this feature by subscribing" message and a Subscribe button that
/// opens the purchase sheet. Keeps the Home back pill when pushed from Home.
struct LockedFeatureView: View {
    let feature: PremiumFeature
    var showBack: Bool = false
    var onBack: () -> Void = {}

    @EnvironmentObject var subscription: SubscriptionStore
    @State private var showPaywall = false
    @State private var showRedeem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showBack {
                BackToHomeButton(action: onBack)
                    .padding(.bottom, 8)
            }
            Spacer(minLength: 0)
            VStack(spacing: 24) {
                lockBadge

                VStack(spacing: 12) {
                    Text("Unlock this feature by subscribing")
                        .font(.volo(23, weight: .bold))
                        .tracking(23 * -0.02)
                        .foregroundStyle(Theme.accent)
                        .multilineTextAlignment(.center)
                    Text(feature.blurb)
                        .font(.volo(15))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.label(0.6))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 6)

                subscribeButton

                VStack(spacing: 12) {
                    Button {
                        Task { await subscription.restore() }
                    } label: {
                        Text("Restore purchase")
                            .font(.volo(15, weight: .medium))
                            .foregroundStyle(Theme.label(0.55))
                    }
                    .buttonStyle(.plain)

                    RedeemCodeButton { showRedeem = true }

                    if let message = subscription.errorMessage {
                        Text(message)
                            .font(.volo(13))
                            .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.42))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showPaywall) {
            PaywallSheet()
        }
        .offerCodeRedemption(isPresented: $showRedeem) { result in
            Task { await subscription.handleOfferCodeRedemption(result) }
        }
        #if DEBUG
        // Debug aid: launch with "-openPaywall 1" to present the purchase sheet
        // straight away (for QA / screenshots), same spirit as "-screen".
        .onAppear {
            if UserDefaults.standard.bool(forKey: "openPaywall") { showPaywall = true }
        }
        #endif
    }

    private var lockBadge: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(0.16))
                .frame(width: 92, height: 92)
            Circle()
                .fill(Theme.accent.opacity(0.12))
                .frame(width: 92, height: 92)
                .blur(radius: 18)
            Image(systemName: "lock.fill")
                .font(.volo(38, weight: .semibold))
                .foregroundStyle(Theme.accent)
        }
    }

    @ViewBuilder
    private var subscribeButton: some View {
        if #available(iOS 26.0, *) {
            // Prominent Liquid Glass CTA — the accent tint carries the brand;
            // the glass material and capsule come from the style.
            Button { showPaywall = true } label: {
                Text("Subscribe")
                    .font(.volo(17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .controlSize(.large)
            .padding(.top, 4)
        } else {
            Button { showPaywall = true } label: {
                Text("Subscribe")
                    .font(.volo(17, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }
}

/// The purchase sheet: what Premium includes, the plan options, and a Subscribe
/// button that bills the user's Apple account. Dismisses itself once the
/// subscription becomes active.
struct PaywallSheet: View {
    @EnvironmentObject var subscription: SubscriptionStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: String?
    @State private var retrying = false
    @State private var showRedeem = false

    var body: some View {
        sheetContent
            .preferredColorScheme(.dark)
            .presentationDragIndicator(.visible)
            .onChange(of: subscription.isSubscribed) { _, active in
                if active { dismiss() }
            }
            .onChange(of: planOptions.map(\.id)) { _, _ in syncSelection() }
            .onAppear { syncSelection() }
            .offerCodeRedemption(isPresented: $showRedeem) { result in
                Task { await subscription.handleOfferCodeRedemption(result) }
            }
    }

    /// On iOS 26 the sheet keeps the system's Liquid Glass background — no custom
    /// fill — per Apple's "remove custom backgrounds from sheets" guidance, which
    /// also earns the increased corner radius and edge treatment. On iOS 17–25 it
    /// keeps the pure-black surface behind the scroll content.
    @ViewBuilder
    private var sheetContent: some View {
        if #available(iOS 26.0, *) {
            scrollBody
        } else {
            ZStack {
                Color.black.ignoresSafeArea()
                scrollBody
            }
        }
    }

    private var scrollBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                benefits.padding(.bottom, 26)
                plans.padding(.bottom, 14)
                if let message = subscription.errorMessage {
                    Text(message)
                        .font(.volo(13))
                        .foregroundStyle(Color(red: 1, green: 0.42, blue: 0.42))
                        .padding(.bottom, 12)
                }
                if !planOptions.isEmpty {
                    subscribeButton.padding(.bottom, 14)
                }
                footer
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
    }

    /// One row in the plan picker — a real StoreKit product, or a DEBUG
    /// placeholder (`product == nil`) so the flow is demoable without a store.
    private struct Plan: Identifiable {
        let id: String
        let title: String
        let price: String
        let bestValue: Bool
        let product: Product?
        /// e.g. "1 month free" when the user is still eligible for the intro
        /// free trial, else nil.
        var trial: String? = nil
    }

    /// Real products when available, else DEBUG placeholders.
    private var planOptions: [Plan] {
        #if DEBUG
        // QA aid: "-mockPlans 1" forces the placeholder plans (with a sample
        // trial) so the paywall UI can be previewed without a live StoreKit
        // offer — real products under simctl carry no intro offer.
        if UserDefaults.standard.bool(forKey: "mockPlans") { return debugPlans }
        #endif
        if !subscription.products.isEmpty {
            return subscription.products.map { product in
                Plan(id: product.id,
                     title: planTitle(product),
                     price: "\(product.displayPrice)\(periodSuffix(product))",
                     bestValue: product.id == subscription.yearly?.id,
                     product: product,
                     trial: trialLabel(product))
            }
        }
        if subscription.canUseDebugMocks {
            return debugPlans
        }
        return []
    }

    /// Placeholder plans for DEBUG previews — carry a sample free trial so the
    /// trial UI is demoable without a live StoreKit offer.
    private var debugPlans: [Plan] {
        [
            Plan(id: "debug.monthly", title: "Monthly", price: "$1.99 / month", bestValue: false, product: nil, trial: "1 month free"),
            Plan(id: "debug.yearly", title: "Yearly", price: "$14.99 / year", bestValue: true, product: nil, trial: "1 month free"),
        ]
    }

    /// Default the selection to the best-value plan, else the first.
    private func syncSelection() {
        let available = planOptions
        guard selectedID == nil || !available.contains(where: { $0.id == selectedID }) else { return }
        selectedID = available.first(where: \.bestValue)?.id ?? available.first?.id
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Volo Premium")
                .font(.volo(30, weight: .bold))
                .tracking(30 * -0.02)
                .foregroundStyle(.white)
            Text("Unlock every screen and get the full picture of your Cardio Fitness.")
                .font(.volo(16))
                .foregroundStyle(Theme.label(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 26)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefitRow("chart.bar.fill", "Levels", "The full five-level fitness scale for your age and sex")
            benefitRow("chart.xyaxis.line", "Trends", "6-month, 1-year, and all-time history with average and peak")
            benefitRow("person.fill", "Profile", "Custom age and sex, plus every Health reading")
            benefitRow("applewatch", "Watch complications", "The larger corner, rectangular, and inline faces")
        }
    }

    private func benefitRow(_ symbol: String, _ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.volo(15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.volo(16, weight: .semibold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.volo(13))
                    .foregroundStyle(Theme.label(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var plans: some View {
        let list = planOptions
        if !list.isEmpty {
            VStack(spacing: 10) {
                ForEach(list) { plan in
                    planRow(plan)
                }
            }
        } else if !subscription.didAttemptLoad || retrying {
            HStack(spacing: 10) {
                ProgressView().tint(Theme.label(0.6))
                Text("Loading plans…")
                    .font(.volo(15))
                    .foregroundStyle(Theme.label(0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        } else {
            unavailablePlans
        }
    }

    /// Products finished loading but none came back — usually the App Store has
    /// no purchasable subscriptions yet (e.g. the Paid Apps agreement isn't
    /// active, or they haven't propagated). Show a clear message with a retry
    /// instead of an endless spinner.
    private var unavailablePlans: some View {
        VStack(spacing: 14) {
            Text("Subscriptions aren’t available right now. Please check your connection and try again in a little while.")
                .font(.volo(14))
                .foregroundStyle(Theme.label(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task {
                    retrying = true
                    await subscription.loadProducts()
                    await subscription.refreshEntitlement()
                    retrying = false
                    syncSelection()
                }
            } label: {
                Text("Try again")
                    .font(.volo(15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private func planRow(_ plan: Plan) -> some View {
        let isSelected = plan.id == selectedID
        return Button { selectedID = plan.id } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.volo(20))
                    .foregroundStyle(isSelected ? Theme.accent : Theme.label(0.5))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.title)
                        .font(.volo(16, weight: .semibold))
                        .foregroundStyle(.white)
                    if let trial = plan.trial {
                        Text(trial)
                            .font(.volo(13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                        Text("then \(plan.price)")
                            .font(.volo(12))
                            .foregroundStyle(Theme.label(0.5))
                    } else {
                        Text(plan.price)
                            .font(.volo(13))
                            .foregroundStyle(Theme.label(0.55))
                    }
                }
                Spacer(minLength: 0)
                if plan.bestValue {
                    Text("BEST VALUE")
                        .font(.volo(10, weight: .bold))
                        .tracking(0.4)
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.accent.opacity(0.16), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isSelected ? Theme.accent : Theme.white(0.08), lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        // Read the whole row as one option and speak its selected state, since
        // the radio glyph is the only visual selection cue.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var subscribeButton: some View {
        let plan = planOptions.first { $0.id == selectedID }
        let busy = subscription.purchasing != nil
        let title = plan?.trial != nil ? "Start free trial" : "Subscribe"
        if #available(iOS 26.0, *) {
            // Prominent Liquid Glass CTA; the style supplies the capsule/material
            // and its own disabled appearance, so no manual background/opacity.
            Button(action: startPurchase) {
                subscribeLabel(title: title, busy: busy)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .controlSize(.large)
            .disabled(plan == nil || busy)
        } else {
            Button(action: startPurchase) {
                subscribeLabel(title: title, busy: busy)
                    .frame(height: 52)
                    .background(Theme.accent, in: Capsule())
                    .opacity(plan == nil || busy ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(plan == nil || busy)
        }
    }

    @ViewBuilder
    private func subscribeLabel(title: String, busy: Bool) -> some View {
        ZStack {
            if busy {
                ProgressView().tint(.black)
            } else {
                Text(title)
                    .font(.volo(17, weight: .semibold))
                    .foregroundStyle(.black)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func startPurchase() {
        guard let plan = planOptions.first(where: { $0.id == selectedID }) else { return }
        if let product = plan.product {
            Task { await subscription.purchase(product) }
        } else {
            subscription.debugUnlock()
        }
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Button {
                Task { await subscription.restore() }
            } label: {
                Text("Restore purchase")
                    .font(.volo(15, weight: .medium))
                    .foregroundStyle(Theme.label(0.6))
            }
            .buttonStyle(.plain)

            RedeemCodeButton { showRedeem = true }

            Text(disclosureText)
                .font(.volo(11))
                .foregroundStyle(Theme.label(0.5))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            legalLinks
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    /// Functional Terms of Use (EULA) and Privacy Policy links, required on the
    /// purchase screen by App Review Guideline 3.1.2.
    private var legalLinks: some View {
        HStack(spacing: 6) {
            Link("Terms of Use", destination: PaywallLinks.terms)
            Text("·").foregroundStyle(Theme.label(0.45))
            Link("Privacy Policy", destination: PaywallLinks.privacy)
        }
        .font(.volo(11, weight: .medium))
        .tint(Theme.label(0.55))
    }

    /// App Review requires the offer terms be shown on the paywall: when the
    /// selected plan carries a trial, spell out the length, the price after, and
    /// how to cancel.
    private var disclosureText: String {
        let plan = planOptions.first { $0.id == selectedID }
        if let plan, let trial = plan.trial {
            return "\(trial), then \(plan.price). Cancel anytime in Settings before the trial ends to avoid charges. Billed to your Apple account."
        }
        return "Billed to your Apple account. Renews automatically until cancelled; manage or cancel anytime in Settings."
    }

    private func planTitle(_ product: Product) -> String {
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: return "Yearly"
        case .month: return "Monthly"
        case .week: return "Weekly"
        case .day: return "Daily"
        default: return product.displayName
        }
    }

    private func periodSuffix(_ product: Product) -> String {
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: return " / year"
        case .month: return " / month"
        case .week: return " / week"
        case .day: return " / day"
        default: return ""
        }
    }

    /// "1 month free" when the user is still eligible for the product's
    /// introductory free trial, else nil. Gated on `trialEligibleProductIDs` so
    /// we never promise a trial to someone who has already used one.
    private func trialLabel(_ product: Product) -> String? {
        guard subscription.trialEligibleProductIDs.contains(product.id),
              let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        return "\(periodText(offer.period)) free"
    }

    /// A subscription period as human text, e.g. `P1M` → "1 month", `P7D` →
    /// "7 days".
    private func periodText(_ period: Product.SubscriptionPeriod) -> String {
        let n = period.value
        let unit: String
        switch period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: unit = "period"
        }
        return "\(n) \(unit)\(n == 1 ? "" : "s")"
    }
}
