import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum DocumentKind: String, Codable, CaseIterable, Identifiable {
    case word
    case excel
    case powerpoint
    case pdf
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .word: return "Word"
        case .excel: return "Excel"
        case .powerpoint: return "PPT"
        case .pdf: return "PDF"
        case .other: return "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .word: return "doc.text.fill"
        case .excel: return "tablecells.fill"
        case .powerpoint: return "rectangle.on.rectangle.angled.fill"
        case .pdf: return "doc.richtext.fill"
        case .other: return "doc.fill"
        }
    }

    var accent: Color {
        switch self {
        case .word: return Color(red: 0.11, green: 0.36, blue: 0.89)
        case .excel: return Color(red: 0.06, green: 0.50, blue: 0.29)
        case .powerpoint: return Color(red: 0.78, green: 0.28, blue: 0.12)
        case .pdf: return Color(red: 0.82, green: 0.12, blue: 0.16)
        case .other: return AppTheme.muted
        }
    }

    var canLightEdit: Bool {
        self == .word || self == .excel || self == .powerpoint
    }

    static func infer(from url: URL) -> DocumentKind {
        switch url.pathExtension.lowercased() {
        case "doc", "docx", "rtf", "txt": return .word
        case "xls", "xlsx", "csv": return .excel
        case "ppt", "pptx": return .powerpoint
        case "pdf": return .pdf
        default: return .other
        }
    }

    var editableExtension: String {
        switch self {
        case .word: return "docx"
        case .excel: return "xlsx"
        case .powerpoint: return "pptx"
        case .pdf: return "pdf"
        case .other: return "txt"
        }
    }
}

enum OnboardingPaywallVariant: String, Codable {
    case reviewWeekly = "opv1_review_1sku_3d0_weekly"
    case businessYearly = "opv1.1_business_1sku_3d0_yearly"
    case hidden = "opv1.1_hidden_onboarding_paywall"

    var productID: String {
        switch self {
        case .reviewWeekly: return ProductIDs.weekly3d0
        case .businessYearly: return ProductIDs.yearly3d0
        case .hidden: return ProductIDs.weekly3d0
        }
    }

    var experimentTag: String { "onboarding_paywall_variant:\(rawValue)" }
}

enum MainPaywallVariant: String, Codable {
    case reviewWeekly = "mpv1_review_sku1_weekly"
    case businessYearly = "mpv1.1_business_sku1_3d0_yearly"

    var productID: String {
        switch self {
        case .reviewWeekly: return ProductIDs.weekly
        case .businessYearly: return ProductIDs.yearly3d0
        }
    }

    var experimentTag: String { "main_paywall_variant:\(rawValue)" }
}

enum PaywallSource: String, Codable {
    case homeNav
    case documentEdit
    case onboarding
    case documentDetail
}

enum ProductIDs {
    #if IS_PRODUCT
    static let weekly3d0 = "com.whlaimi.aitranslator.weeklyV1"
    static let yearly3d0 = "com.whlaimi.aitranslator.yearly.trial3d"
    static let weekly = "com.whlaimi.aitranslator.weekly"
    static let yearly = "com.whlaimi.aitranslator.yearlyV1"
    #else
    static let weekly3d0 = "com.sandbox.aitranslator.weekly3d0"
    static let yearly3d0 = "com.sandbox.aitranslator.yearly.trial3d"
    static let weekly = "com.sandbox.aitranslator.weekly"
    static let yearly = "com.sandbox.aitranslator.yearly"
    #endif

    static let all = [weekly3d0, yearly3d0, weekly, yearly]
}
