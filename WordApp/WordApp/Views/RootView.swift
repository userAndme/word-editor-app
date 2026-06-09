import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var paywallRouter: PaywallRouter
    @EnvironmentObject private var entitlements: EntitlementStore
    @EnvironmentObject private var remoteConfig: RemoteConfigStore

    var body: some View {
        Group {
            switch appState.launchRoute {
            case .loading:
                LaunchLoadingView()
            case .onboarding:
                OnboardingView()
            case .main:
                MainShellView()
            }
        }
        .fullScreenCover(item: $paywallRouter.context) { context in
            PaywallView(context: context)
        }
        .onChange(of: entitlements.isSubscribed) { _, subscribed in
            if subscribed {
                paywallRouter.dismiss()
            }
        }
        .onAppear {
            AnalyticsService.page("root", parameters: remoteConfig.analyticsParameters)
        }
    }
}

private struct LaunchLoadingView: View {
    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(AppTheme.blue)
                Text("WordApp")
                    .font(.title.bold())
                    .foregroundStyle(AppTheme.ink)
                ProgressView()
                    .tint(AppTheme.blue)
            }
        }
    }
}

struct MainShellView: View {
    @State private var selectedTab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeView()
                case .scanner:
                    ScanHomeView()
                case .files:
                    FilesView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            GlassTabBar(selection: $selectedTab)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }
}
