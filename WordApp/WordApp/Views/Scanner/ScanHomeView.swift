import SwiftUI

struct ScanHomeView: View {
    @EnvironmentObject private var documents: DocumentStore
    @State private var showingScanner = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "doc.viewfinder")
                .font(.system(size: 72, weight: .semibold))
                .foregroundStyle(AppTheme.blue)
            VStack(spacing: 8) {
                Text("Scan to PDF")
                    .font(.largeTitle.bold())
                    .foregroundStyle(AppTheme.ink)
                Text("Capture paper documents and keep them in your local library.")
                    .font(.body)
                    .foregroundStyle(AppTheme.muted)
                    .multilineTextAlignment(.center)
            }
            Button {
                showingScanner = true
                AnalyticsService.action("scan_start_click", page: "scan")
            } label: {
                Label("Start Scan", systemImage: "camera.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(AppTheme.blue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 32)
            Spacer()
            Spacer()
        }
        .padding()
        .background(AppTheme.background.ignoresSafeArea())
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
            AnalyticsService.page("scan")
        }
    }
}
