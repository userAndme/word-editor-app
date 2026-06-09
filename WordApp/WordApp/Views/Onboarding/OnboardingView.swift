import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var remoteConfig: RemoteConfigStore
    @EnvironmentObject private var paywallRouter: PaywallRouter

    @State private var page = 0

    private let pages = [
        ("All business files in one place", "Preview Word, Excel, PPT and PDF files from a clean mobile workspace.", "doc.text.magnifyingglass"),
        ("Scan paper into PDF", "Capture multi-page paper documents and keep them safely on this device.", "doc.viewfinder.fill")
    ]

    var body: some View {
        VStack(spacing: 22) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { index in
                    onboardingPage(pages[index])
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 8) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? AppTheme.blue : AppTheme.blue.opacity(0.18))
                        .frame(width: index == page ? 22 : 8, height: 8)
                }
            }

            Button {
                if page < pages.count - 1 {
                    page += 1
                    AnalyticsService.page("onboarding_guide_\(page + 1)", parameters: remoteConfig.analyticsParameters)
                } else {
                    paywallRouter.showOnboarding()
                }
            } label: {
                Text(page == pages.count - 1 ? "Continue" : "Next")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(AppTheme.blue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)

            Button("Skip") {
                AnalyticsService.action("onboarding_skip", page: "onboarding", parameters: remoteConfig.analyticsParameters)
                appState.completeOnboarding()
            }
            .foregroundStyle(AppTheme.muted)
            .padding(.bottom, 24)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .onAppear {
            AnalyticsService.page("onboarding_guide_1", parameters: remoteConfig.analyticsParameters)
        }
    }

    private func onboardingPage(_ content: (String, String, String)) -> some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.05), radius: 24, x: 0, y: 12)
                Image(systemName: content.2)
                    .font(.system(size: 88, weight: .semibold))
                    .foregroundStyle(AppTheme.blue)
            }
            .frame(maxWidth: 360)
            .frame(height: 320)
            .padding(.horizontal, 24)

            VStack(spacing: 10) {
                Text(content.0)
                    .font(.largeTitle.bold())
                    .foregroundStyle(AppTheme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(content.1)
                    .font(.body)
                    .foregroundStyle(AppTheme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            Spacer()
        }
    }
}
