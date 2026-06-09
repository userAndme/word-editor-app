import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home
    case scanner
    case files
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .scanner: return "Scan"
        case .files: return "Files"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .scanner: return "doc.viewfinder.fill"
        case .files: return "folder.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct GlassTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    selection = tab
                    AnalyticsService.action("tab_click", page: "main", parameters: ["tab": tab.rawValue])
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(selection == tab ? AppTheme.blue : AppTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(tabBackground)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.08), radius: 24, x: 0, y: 10)
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var tabBackground: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Color.white.opacity(0.18)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 28))
        } else {
            fallbackBackground
        }
        #else
        fallbackBackground
        #endif
    }

    private var fallbackBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.65), lineWidth: 1)
        }
    }
}
