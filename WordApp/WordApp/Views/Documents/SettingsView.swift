import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var entitlements: EntitlementStore
    @EnvironmentObject private var paywallRouter: PaywallRouter

    var body: some View {
        NavigationStack {
            List {
                Section("Subscription") {
                    HStack {
                        Label("Status", systemImage: "crown.fill")
                        Spacer()
                        Text(entitlements.isSubscribed ? "Premium" : "Free")
                            .foregroundStyle(entitlements.isSubscribed ? AppTheme.blue : AppTheme.muted)
                    }
                    if !entitlements.isSubscribed {
                        Button("Upgrade") {
                            paywallRouter.showMain(source: .homeNav)
                            AnalyticsService.action("settings_subscribe_click", page: "settings")
                        }
                    }
                    Button("Restore Purchases") {
                        Task { await entitlements.restorePurchases() }
                        AnalyticsService.action("restore_click", page: "settings")
                    }
                }

                Section("Privacy") {
                    Link("Privacy Policy", destination: URL(string: "https://www.whlaimi.com/privacy")!)
                    Link("Terms of Use", destination: URL(string: "https://www.whlaimi.com/terms")!)
                }
            }
            .navigationTitle("Settings")
            .onAppear {
                AnalyticsService.page("settings")
            }
        }
    }
}
