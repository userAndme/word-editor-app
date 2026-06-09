import Foundation

#if canImport(FirebaseRemoteConfig)
import FirebaseRemoteConfig
#endif

@MainActor
final class RemoteConfigStore: ObservableObject {
    @Published var onboardingPaywallVariant: OnboardingPaywallVariant = .reviewWeekly
    @Published var mainPaywallVariant: MainPaywallVariant = .reviewWeekly
    @Published var didFetch = false

    private let onboardingKey = "onboarding_paywall_variant"
    private let mainKey = "main_paywall_variant"

    func fetch() async {
        loadCachedValues()

        #if canImport(FirebaseRemoteConfig)
        let remoteConfig = RemoteConfig.remoteConfig()
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 3600
        remoteConfig.configSettings = settings
        remoteConfig.setDefaults([
            onboardingKey: OnboardingPaywallVariant.reviewWeekly.rawValue as NSObject,
            mainKey: MainPaywallVariant.reviewWeekly.rawValue as NSObject
        ])

        do {
            try await remoteConfig.fetchAndActivate()
            apply(
                onboardingRaw: remoteConfig[onboardingKey].stringValue,
                mainRaw: remoteConfig[mainKey].stringValue
            )
        } catch {
            AnalyticsService.log("remote_config_error", parameters: ["reason": error.localizedDescription])
        }
        #endif

        applyDebugOverrides()
        didFetch = true
        cacheValues()
        AnalyticsService.log("remote_config_loaded", parameters: analyticsParameters)
    }

    var analyticsParameters: [String: String] {
        [
            "onboarding_paywall_variant": onboardingPaywallVariant.rawValue,
            "main_paywall_variant": mainPaywallVariant.rawValue
        ]
    }

    private func apply(onboardingRaw: String?, mainRaw: String?) {
        if let onboardingRaw, let value = OnboardingPaywallVariant(rawValue: onboardingRaw) {
            onboardingPaywallVariant = value
        }
        if let mainRaw, let value = MainPaywallVariant(rawValue: mainRaw) {
            mainPaywallVariant = value
        }
    }

    private func loadCachedValues() {
        apply(
            onboardingRaw: UserDefaults.standard.string(forKey: onboardingKey),
            mainRaw: UserDefaults.standard.string(forKey: mainKey)
        )
    }

    private func cacheValues() {
        UserDefaults.standard.set(onboardingPaywallVariant.rawValue, forKey: onboardingKey)
        UserDefaults.standard.set(mainPaywallVariant.rawValue, forKey: mainKey)
    }

    private func applyDebugOverrides() {
        let arguments = ProcessInfo.processInfo.arguments
        if let onboarding = value(after: "-onboarding_paywall_variant", in: arguments),
           let variant = OnboardingPaywallVariant(rawValue: onboarding) {
            onboardingPaywallVariant = variant
        }
        if let main = value(after: "-main_paywall_variant", in: arguments),
           let variant = MainPaywallVariant(rawValue: main) {
            mainPaywallVariant = variant
        }
    }

    private func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
}
