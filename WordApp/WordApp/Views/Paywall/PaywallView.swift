import SwiftUI

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var entitlements: EntitlementStore
    @EnvironmentObject private var remoteConfig: RemoteConfigStore
    @EnvironmentObject private var paywallRouter: PaywallRouter

    let context: PaywallRouter.PaywallContext

    private var isOnboarding: Bool {
        if case .onboarding = context { return true }
        return false
    }

    private var source: PaywallSource {
        switch context {
        case .onboarding: return .onboarding
        case .main(let source): return source
        }
    }

    private var productID: String {
        isOnboarding ? remoteConfig.onboardingPaywallVariant.productID : remoteConfig.mainPaywallVariant.productID
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 22) {
                    header
                    benefits
                    purchaseCard
                    policyLinks
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, proxy.size.width > 700 ? 64 : 24)
                .padding(.vertical, 24)
            }
            .background(AppTheme.background.ignoresSafeArea())
        }
        .onAppear {
            AnalyticsService.page(isOnboarding ? "onboarding_paywall" : "main_paywall", parameters: analyticsParameters)
            AnalyticsService.log(isOnboarding ? "iap_onboard_show" : "iap_paywall_show", parameters: analyticsParameters)
        }
    }

    private var header: some View {
        VStack(spacing: 18) {
            HStack {
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.ink)
                        .frame(width: 42, height: 42)
                        .background(Color.white.opacity(0.8), in: Circle())
                }
                .accessibilityLabel("Close")
                Spacer()
                if !isOnboarding {
                    Text("Premium")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(AppTheme.blue)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Color.white, in: Capsule())
                }
            }

            Image(systemName: "crown.fill")
                .font(.system(size: 58, weight: .bold))
                .foregroundStyle(AppTheme.blue)
                .frame(width: 110, height: 110)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(spacing: 8) {
                Text(isOnboarding ? "Unlock Your Mobile Office" : "Go Premium")
                    .font(.largeTitle.bold())
                    .foregroundStyle(AppTheme.ink)
                    .multilineTextAlignment(.center)
                Text("Edit Word, Excel and PPT files without limits. Subscription entries disappear after purchase.")
                    .font(.body)
                    .foregroundStyle(AppTheme.muted)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var benefits: some View {
        VStack(spacing: 12) {
            benefit("Light edit Word, Excel and PPT files", icon: "square.and.pencil")
            benefit("Scan paper documents into local PDFs", icon: "doc.viewfinder")
            benefit("Share and print from document details", icon: "printer.fill")
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func benefit(_ title: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(AppTheme.blue)
                .frame(width: 34, height: 34)
                .background(AppTheme.blue.opacity(0.1), in: Circle())
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
            Spacer()
        }
    }

    private var purchaseCard: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(productTitle)
                        .font(.headline)
                        .foregroundStyle(AppTheme.ink)
                    Text(productSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.muted)
                }
                Spacer()
                Text(entitlements.displayPrice(for: productID))
                    .font(.title3.bold())
                    .foregroundStyle(AppTheme.blue)
            }
            .padding(16)
            .background(AppTheme.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button {
                Task { await buy() }
            } label: {
                HStack {
                    if entitlements.purchaseInProgress {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(entitlements.purchaseInProgress ? "Processing" : "Continue")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(AppTheme.blue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(entitlements.purchaseInProgress)

            Button("Restore Purchases") {
                Task { await entitlements.restorePurchases() }
                AnalyticsService.action("paywall_restore_click", page: isOnboarding ? "onboarding_paywall" : "main_paywall", parameters: analyticsParameters)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppTheme.blue)

            if let lastError = entitlements.lastError {
                Text(lastError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var policyLinks: some View {
        HStack(spacing: 18) {
            Link("Terms", destination: URL(string: "https://www.whlaimi.com/terms")!)
            Link("Privacy", destination: URL(string: "https://www.whlaimi.com/privacy")!)
        }
        .font(.footnote)
        .foregroundStyle(AppTheme.muted)
    }

    private var productTitle: String {
        productID.contains("yearly") ? "Yearly Access" : "Weekly Access"
    }

    private var productSubtitle: String {
        productID.contains("3d0") || productID.contains("trial3d") || productID.contains("weeklyV1")
            ? "Includes 3-day trial where available. Auto-renews, cancel anytime."
            : "Auto-renewable subscription, cancel anytime."
    }

    private var analyticsParameters: [String: Any] {
        remoteConfig.analyticsParameters.merging([
            "product_id": productID,
            "src": source.rawValue,
            "subscription_status": entitlements.isSubscribed ? "subscribed" : "free"
        ]) { current, _ in current }
    }

    private func buy() async {
        AnalyticsService.log(isOnboarding ? "iap_onboard_btnbuy" : "iap_paywall_btnbuy", parameters: analyticsParameters)
        let success = await entitlements.purchase(productID: productID)
        if success {
            AnalyticsService.log(isOnboarding ? "iap_onboard_result_success" : "iap_paywall_result_success", parameters: analyticsParameters)
            close()
        } else {
            AnalyticsService.log(isOnboarding ? "iap_onboard_result_fail" : "iap_paywall_result_fail", parameters: analyticsParameters)
        }
    }

    private func close() {
        if isOnboarding {
            AnalyticsService.log("iap_onboard_close", parameters: analyticsParameters)
            appState.completeOnboarding()
        }
        paywallRouter.dismiss()
        dismiss()
    }
}
