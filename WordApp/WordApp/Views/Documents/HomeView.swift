import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var documents: DocumentStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @EnvironmentObject private var paywallRouter: PaywallRouter
    @EnvironmentObject private var remoteConfig: RemoteConfigStore

    @State private var showingImporter = false
    @State private var showingScanner = false
    @State private var navigationPath: [DocumentItem] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    quickActions
                    categoryFilters
                    recentSection
                    allDocumentsSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 110)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationDestination(for: DocumentItem.self) { item in
                DocumentDetailView(document: item)
            }
            .sheet(isPresented: $showingImporter) {
                DocumentImporterView { url in
                    do {
                        try documents.importDocument(url: url)
                    } catch {
                        AnalyticsService.log("document_import_error", parameters: ["reason": error.localizedDescription])
                    }
                    showingImporter = false
                }
            }
            .fullScreenCover(isPresented: $showingScanner) {
                ScannerView { images in
                    do {
                        _ = try documents.createScannedPDF(images: images)
                    } catch {
                        AnalyticsService.log("scan_pdf_error", parameters: ["reason": error.localizedDescription])
                    }
                    showingScanner = false
                } onCancel: {
                    showingScanner = false
                }
                .ignoresSafeArea()
            }
            .onAppear {
                AnalyticsService.page("home", parameters: analyticsParameters)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Documents")
                    .font(.largeTitle.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("Preview, scan, edit and print business files.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
            }
            Spacer()
            if !entitlements.isSubscribed {
                Button {
                    paywallRouter.showMain(source: .homeNav)
                    AnalyticsService.action("home_subscribe_click", page: "home", parameters: analyticsParameters)
                } label: {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(AppTheme.blue, in: Circle())
                }
                .accessibilityLabel("Subscribe")
            }
        }
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            actionButton(title: "Import", icon: "square.and.arrow.down.fill") {
                showingImporter = true
                AnalyticsService.action("document_import_click", page: "home", parameters: analyticsParameters)
            }
            actionButton(title: "Scan", icon: "doc.viewfinder.fill") {
                showingScanner = true
                AnalyticsService.action("scan_click", page: "home", parameters: analyticsParameters)
            }
        }
    }

    private func actionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(AppTheme.blue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var categoryFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                filterChip(title: "All", selected: documents.selectedFilter == nil) {
                    documents.selectedFilter = nil
                }
                ForEach(DocumentKind.allCases.filter { $0 != .other }) { kind in
                    filterChip(title: kind.title, selected: documents.selectedFilter == kind) {
                        documents.selectedFilter = kind
                    }
                }
            }
        }
    }

    private func filterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? .white : AppTheme.ink)
                .padding(.horizontal, 16)
                .frame(height: 38)
                .background(selected ? AppTheme.blue : Color.white, in: Capsule())
                .overlay(Capsule().stroke(AppTheme.line, lineWidth: selected ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var recentSection: some View {
        if !documents.recentDocuments.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Recent")
                    .font(.title3.bold())
                    .foregroundStyle(AppTheme.ink)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(documents.recentDocuments) { item in
                            Button {
                                navigationPath.append(item)
                            } label: {
                                VStack(alignment: .leading, spacing: 14) {
                                    Image(systemName: item.kind.systemImage)
                                        .font(.system(size: 28, weight: .semibold))
                                        .foregroundStyle(item.kind.accent)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(item.title)
                                            .font(.headline)
                                            .foregroundStyle(AppTheme.ink)
                                            .lineLimit(2)
                                        Text(item.kind.title)
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(AppTheme.muted)
                                    }
                                }
                                .padding(16)
                                .frame(width: 162, height: 138, alignment: .leading)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var allDocumentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("All Files")
                .font(.title3.bold())
                .foregroundStyle(AppTheme.ink)

            if documents.filteredDocuments.isEmpty {
                emptyState
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(documents.filteredDocuments) { item in
                        NavigationLink(value: item) {
                            DocumentCard(document: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(AppTheme.blue)
            Text("No documents yet")
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
            Text("Import office files or scan paper documents to begin.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 38)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var analyticsParameters: [String: Any] {
        remoteConfig.analyticsParameters.merging([
            "subscription_status": entitlements.isSubscribed ? "subscribed" : "free"
        ]) { current, _ in current }
    }
}
