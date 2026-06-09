import Foundation
import StoreKit

@MainActor
final class EntitlementStore: ObservableObject {
    @Published var isSubscribed = EntitlementStore.unlocksAdvancedFeaturesForTesting
    @Published var products: [Product] = []
    @Published var purchaseInProgress = false
    @Published var lastError: String?

    private var updatesTask: Task<Void, Never>?

    private static var unlocksAdvancedFeaturesForTesting: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    deinit {
        updatesTask?.cancel()
    }

    func start() async {
        await loadProducts()
        await updateEntitlements()
        listenForTransactions()
    }

    func product(for id: String) -> Product? {
        products.first { $0.id == id }
    }

    func displayPrice(for id: String) -> String {
        product(for: id)?.displayPrice ?? "$0.00"
    }

    func purchase(productID: String) async -> Bool {
        purchaseInProgress = true
        defer { purchaseInProgress = false }
        lastError = nil

        do {
            let product = try await productForPurchase(id: productID)
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await updateEntitlements()
                await transaction.finish()
                AnalyticsService.log("subscription_purchase_success", parameters: ["product_id": productID])
                return true
            case .pending:
                lastError = "Purchase pending approval."
                AnalyticsService.log("subscription_purchase_pending", parameters: ["product_id": productID])
                return false
            case .userCancelled:
                AnalyticsService.log("subscription_purchase_cancel", parameters: ["product_id": productID])
                return false
            @unknown default:
                lastError = "Unknown purchase result."
                return false
            }
        } catch {
            lastError = error.localizedDescription
            AnalyticsService.log("subscription_purchase_fail", parameters: [
                "product_id": productID,
                "reason": error.localizedDescription
            ])
            return false
        }
    }

    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await updateEntitlements()
            AnalyticsService.log("subscription_restore", parameters: ["subscription_status": isSubscribed])
        } catch {
            lastError = error.localizedDescription
            AnalyticsService.log("subscription_restore_fail", parameters: ["reason": error.localizedDescription])
        }
    }

    private func loadProducts() async {
        do {
            products = try await Product.products(for: ProductIDs.all)
        } catch {
            lastError = error.localizedDescription
            AnalyticsService.log("subscription_products_error", parameters: ["reason": error.localizedDescription])
        }
    }

    private func productForPurchase(id: String) async throws -> Product {
        if let product = product(for: id) { return product }
        products = try await Product.products(for: ProductIDs.all)
        if let product = product(for: id) { return product }
        throw StoreError.productUnavailable
    }

    private func listenForTransactions() {
        guard updatesTask == nil else { return }
        updatesTask = Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                guard case .verified(let transaction) = result else { continue }
                await self.updateEntitlements()
                await transaction.finish()
            }
        }
    }

    private func updateEntitlements() async {
        var active = Self.unlocksAdvancedFeaturesForTesting
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               ProductIDs.all.contains(transaction.productID),
               transaction.revocationDate == nil {
                active = true
            }
        }
        if let debugOverride = debugSubscriptionOverride {
            active = debugOverride
        }
        isSubscribed = active
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):
            return safe
        case .unverified(_, let error):
            throw error
        }
    }

    private var debugSubscriptionOverride: Bool? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-debug_subscribed"),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1] == "true"
    }

    enum StoreError: LocalizedError {
        case productUnavailable

        var errorDescription: String? {
            "Product is unavailable."
        }
    }
}
