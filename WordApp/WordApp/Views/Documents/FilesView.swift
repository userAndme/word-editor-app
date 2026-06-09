import SwiftUI

struct FilesView: View {
    @EnvironmentObject private var documents: DocumentStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(DocumentKind.allCases) { kind in
                    if kind != .other {
                        Section(kind.title) {
                            ForEach(documents.documents.filter { $0.kind == kind }) { item in
                                NavigationLink(value: item) {
                                    Label(item.title, systemImage: item.kind.systemImage)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Files")
            .navigationDestination(for: DocumentItem.self) { item in
                DocumentDetailView(document: item)
            }
            .onAppear {
                AnalyticsService.page("files")
            }
        }
    }
}
