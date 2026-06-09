import SwiftUI

struct DocumentDetailView: View {
    @EnvironmentObject private var documents: DocumentStore
    @EnvironmentObject private var entitlements: EntitlementStore
    @EnvironmentObject private var paywallRouter: PaywallRouter
    @EnvironmentObject private var remoteConfig: RemoteConfigStore

    let document: DocumentItem

    @State private var showingPreview = false
    @State private var showingShare = false
    @State private var showingRename = false
    @State private var draftTitle = ""
    @State private var editableDocument: EditableDocument?
    @State private var errorMessage: String?

    var currentDocument: DocumentItem {
        documents.documents.first(where: { $0.id == document.id }) ?? document
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                actionGrid
                details
            }
            .padding(20)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle(currentDocument.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingShare = true
                        AnalyticsService.action("document_share_click", page: "document_detail", parameters: analyticsParameters)
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        PrintHelper.print(url: currentDocument.fileURL, jobName: currentDocument.title)
                        AnalyticsService.action("document_print_click", page: "document_detail", parameters: analyticsParameters)
                    } label: {
                        Label("Print", systemImage: "printer.fill")
                    }
                    Button {
                        draftTitle = currentDocument.title
                        showingRename = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        documents.delete(currentDocument)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .foregroundStyle(AppTheme.blue)
                }
            }
        }
        .sheet(isPresented: $showingPreview) {
            QuickLookPreview(url: currentDocument.fileURL)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: [currentDocument.fileURL])
        }
        .sheet(item: $editableDocument) { draft in
            EditorView(draft: draft)
        }
        .alert("Rename", isPresented: $showingRename) {
            TextField("Document name", text: $draftTitle)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                documents.rename(currentDocument, title: draftTitle)
                AnalyticsService.action("document_rename", page: "document_detail", parameters: analyticsParameters)
            }
        }
        .alert("Unable to edit", isPresented: Binding(get: { errorMessage != nil }, set: { _ in errorMessage = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            documents.markOpened(currentDocument)
            AnalyticsService.page("document_detail", parameters: analyticsParameters)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(currentDocument.kind.accent.opacity(0.1))
                Image(systemName: currentDocument.kind.systemImage)
                    .font(.system(size: 68, weight: .semibold))
                    .foregroundStyle(currentDocument.kind.accent)
            }
            .frame(height: 180)

            VStack(alignment: .leading, spacing: 8) {
                Text(currentDocument.title)
                    .font(.title2.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("\(currentDocument.kind.title) · Updated \(currentDocument.displayDate)")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
            }
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var actionGrid: some View {
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                detailAction(title: "Preview", icon: "eye.fill") {
                    showingPreview = true
                    AnalyticsService.action("document_preview_click", page: "document_detail", parameters: analyticsParameters)
                }
                detailAction(title: currentDocument.kind.canLightEdit ? "Edit" : "View only", icon: editIcon) {
                    startEditing()
                }
            }
            GridRow {
                detailAction(title: "Share", icon: "square.and.arrow.up.fill") {
                    showingShare = true
                    AnalyticsService.action("document_share_click", page: "document_detail", parameters: analyticsParameters)
                }
                detailAction(title: "Print", icon: "printer.fill") {
                    PrintHelper.print(url: currentDocument.fileURL, jobName: currentDocument.title)
                    AnalyticsService.action("document_print_click", page: "document_detail", parameters: analyticsParameters)
                }
            }
        }
    }

    private func detailAction(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                Text(title)
                    .font(.headline)
            }
            .foregroundStyle(AppTheme.blue)
            .frame(maxWidth: .infinity)
            .frame(height: 94)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AppTheme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Details")
                .font(.title3.bold())
                .foregroundStyle(AppTheme.ink)
            detailRow("Type", currentDocument.kind.title)
            detailRow("Stored", "On this device")
            detailRow("Editable copy", currentDocument.isEditableCopy ? "Yes" : "No")
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(AppTheme.muted)
            Spacer()
            Text(value)
                .foregroundStyle(AppTheme.ink)
                .fontWeight(.medium)
        }
        .font(.subheadline)
    }

    private func startEditing() {
        guard currentDocument.kind.canLightEdit else {
            AnalyticsService.action("document_edit_unsupported", page: "document_detail", parameters: analyticsParameters)
            errorMessage = "PDF and other files can be previewed, shared and printed in this version."
            return
        }

        guard entitlements.isSubscribed else {
            AnalyticsService.action("edit_paywall_gate_show", page: "document_detail", parameters: analyticsParameters)
            paywallRouter.showMain(source: .documentEdit)
            return
        }

        do {
            editableDocument = try documents.createEditableCopy(document: currentDocument)
            AnalyticsService.action("document_edit_click", page: "document_detail", parameters: analyticsParameters)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var analyticsParameters: [String: Any] {
        remoteConfig.analyticsParameters.merging([
            "document_type": currentDocument.kind.rawValue,
            "subscription_status": entitlements.isSubscribed ? "subscribed" : "free"
        ]) { current, _ in current }
    }

    private var editIcon: String {
        if !currentDocument.kind.canLightEdit {
            return "eye.slash.fill"
        }
        return entitlements.isSubscribed ? "square.and.pencil" : "lock.fill"
    }
}
