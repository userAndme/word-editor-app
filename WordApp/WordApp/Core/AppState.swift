import Foundation

@MainActor
final class AppState: ObservableObject {
    enum LaunchRoute {
        case loading
        case onboarding
        case main
    }

    @Published var launchRoute: LaunchRoute = .loading

    private let onboardingCompletedKey = "com.wordapp.onboarding.completed"

    var hasCompletedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: onboardingCompletedKey) }
        set { UserDefaults.standard.set(newValue, forKey: onboardingCompletedKey) }
    }

    func finishLaunch(remoteConfig: RemoteConfigStore, entitlements: EntitlementStore) {
        let shouldHideOnboarding = remoteConfig.onboardingPaywallVariant == .hidden
        if hasCompletedOnboarding || shouldHideOnboarding || entitlements.isSubscribed {
            launchRoute = .main
        } else {
            launchRoute = .onboarding
        }
    }

    func completeOnboarding() {
        hasCompletedOnboarding = true
        launchRoute = .main
    }
}
