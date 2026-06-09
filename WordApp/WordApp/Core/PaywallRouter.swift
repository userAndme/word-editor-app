import Foundation

@MainActor
final class PaywallRouter: ObservableObject {
    enum PaywallContext: Identifiable {
        case onboarding
        case main(source: PaywallSource)

        var id: String {
            switch self {
            case .onboarding:
                return "onboarding"
            case .main(let source):
                return "main-\(source.rawValue)"
            }
        }
    }

    @Published var context: PaywallContext?

    func showMain(source: PaywallSource) {
        context = .main(source: source)
    }

    func showOnboarding() {
        context = .onboarding
    }

    func dismiss() {
        context = nil
    }
}
