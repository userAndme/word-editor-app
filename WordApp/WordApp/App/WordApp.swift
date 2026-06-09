import SwiftUI

#if canImport(FirebaseCore)
import FirebaseCore
#endif

@main
struct WordApp: App {
    @StateObject private var appState = AppState()
    @StateObject private var documents = DocumentStore()
    @StateObject private var entitlements = EntitlementStore()
    @StateObject private var remoteConfig = RemoteConfigStore()
    @StateObject private var paywallRouter = PaywallRouter()

    init() {
        #if canImport(FirebaseCore)
        FirebaseApp.configure()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .environmentObject(documents)
                .environmentObject(entitlements)
                .environmentObject(remoteConfig)
                .environmentObject(paywallRouter)
                .task {
                    await remoteConfig.fetch()
                    await entitlements.start()
                    documents.load()
                    appState.finishLaunch(remoteConfig: remoteConfig, entitlements: entitlements)
                }
        }
    }
}
