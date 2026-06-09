import Foundation

#if canImport(FirebaseAnalytics)
import FirebaseAnalytics
#endif

enum AnalyticsService {
    static func log(_ event: String, parameters: [String: Any?] = [:]) {
        let cleanParameters = parameters.compactMapValues { value -> Any? in
            guard let value else { return nil }
            if let date = value as? Date { return ISO8601DateFormatter().string(from: date) }
            return value
        }

        #if canImport(FirebaseAnalytics)
        Analytics.logEvent(event, parameters: cleanParameters)
        #else
        debugPrint("[Analytics]", event, cleanParameters)
        #endif
    }

    static func page(_ name: String, parameters: [String: Any?] = [:]) {
        log("page_show", parameters: parameters.merging(["page": name]) { current, _ in current })
    }

    static func action(_ name: String, page: String, parameters: [String: Any?] = [:]) {
        log(name, parameters: parameters.merging(["page": page, "action": name]) { current, _ in current })
    }
}
