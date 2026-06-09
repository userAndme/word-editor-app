import SwiftUI

struct EditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var documents: DocumentStore

    @State var draft: EditableDocument
    @State private var wordAttributedText: NSAttributedString
    @State private var pendingRichTextCommand: RichTextCommand?
    @State private var showingColorPanel = false
    @State private var colorTarget: ColorTarget = .text
    @State private var selectedTextColor = UIColor.label
    @State private var selectedHighlightColor = UIColor.clear
    @State private var selectedFontName = "Arial"
    @State private var selectedFontSize: CGFloat = 17
    @State private var selectedPage = 0
    @State private var saveError: String?

    init(draft: EditableDocument) {
        _draft = State(initialValue: draft)
        _wordAttributedText = State(initialValue: draft.attributedWordText ?? Self.initialAttributedText(from: draft.wordText))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch draft.kind {
                case .word:
                    wordEditor
                case .excel:
                    spreadsheetEditor
                case .powerpoint:
                    slideEditor
                default:
                    Text("Unsupported editor")
                }
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle(draft.kind == .word ? "Home" : "Light Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Label("Cancel", systemImage: "chevron.left")
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Menu {
                        Button {
                            save()
                        } label: {
                            Label("Save Copy", systemImage: "doc.badge.plus")
                        }
                        Button {
                            showingColorPanel = true
                        } label: {
                            Label("Colors", systemImage: "paintpalette")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .foregroundStyle(AppTheme.blue)
                    }
                }
            }
        }
        .alert("Save failed", isPresented: Binding(get: { saveError != nil }, set: { _ in saveError = nil })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
        .onAppear {
            AnalyticsService.page("editor", parameters: ["document_type": draft.kind.rawValue])
        }
    }

    private var titleField: some View {
        TextField("Document title", text: $draft.title)
            .textFieldStyle(.roundedBorder)
            .font(.headline)
    }

    private var wordEditor: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                wordFormattingToolbar
                Divider()
                HStack(spacing: 0) {
                    pageRail
                    Divider()
                    documentCanvas
                }
            }
            bottomEditorDock
        }
        .sheet(isPresented: $showingColorPanel) {
            colorPanel
                .presentationDetents([.height(430), .large])
                .presentationDragIndicator(.visible)
        }
    }

    private var wordFormattingToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Menu {
                    ForEach(["Arial", "AvenirNext-Regular", "Georgia", "HelveticaNeue", "TimesNewRomanPSMT"], id: \.self) { fontName in
                        Button(displayName(for: fontName)) {
                            selectedFontName = fontName
                            pendingRichTextCommand = .fontName(fontName)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(displayName(for: selectedFontName))
                            .frame(width: 72, alignment: .leading)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                }

                Menu {
                    ForEach([11, 13, 15, 17, 20, 24, 30, 36, 44], id: \.self) { size in
                        Button("\(size)") {
                            selectedFontSize = CGFloat(size)
                            pendingRichTextCommand = .fontSize(CGFloat(size))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("\(Int(selectedFontSize))")
                            .frame(width: 28)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                }

                formatButton("bold", isText: false) { pendingRichTextCommand = .bold }
                formatButton("italic", isText: false) { pendingRichTextCommand = .italic }
                formatButton("underline", isText: false) { pendingRichTextCommand = .underline }
                formatButton("strikethrough", isText: false) { pendingRichTextCommand = .strikethrough }
                colorButton(color: selectedTextColor, icon: "textformat") {
                    colorTarget = .text
                    showingColorPanel = true
                }
                colorButton(color: selectedHighlightColor == .clear ? .systemYellow : selectedHighlightColor, icon: "highlighter") {
                    colorTarget = .highlight
                    showingColorPanel = true
                }
                formatButton("eraser", isText: false) { pendingRichTextCommand = .clearFormatting }
                Divider().frame(height: 24)
                formatButton("text.alignleft", isText: false) { pendingRichTextCommand = .alignment(.left) }
                formatButton("text.aligncenter", isText: false) { pendingRichTextCommand = .alignment(.center) }
                formatButton("text.alignright", isText: false) { pendingRichTextCommand = .alignment(.right) }
                formatButton("text.justify", isText: false) { pendingRichTextCommand = .alignment(.justified) }
                Divider().frame(height: 24)
                formatButton("arrow.uturn.backward", isText: false) { pendingRichTextCommand = .undo }
                formatButton("arrow.uturn.forward", isText: false) { pendingRichTextCommand = .redo }
            }
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color(.systemGray))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(Color.white)
    }

    private var pageRail: some View {
        VStack(spacing: 14) {
            ForEach(0..<pageCount, id: \.self) { page in
                Button {
                    selectedPage = page
                } label: {
                    VStack(spacing: 6) {
                        documentThumbnail(page: page)
                        Text("\(page + 1)")
                            .font(.caption.bold())
                            .foregroundStyle(selectedPage == page ? AppTheme.blue : AppTheme.ink)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .frame(width: 88)
        .padding(.top, 14)
        .background(Color(.systemGray5))
    }

    private var documentCanvas: some View {
        ZStack(alignment: .top) {
            Color(.systemGray5)
            ScrollView {
                VStack(spacing: 22) {
                    editablePage
                    previewPage
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 18)
                .padding(.bottom, 88)
            }
        }
    }

    private var editablePage: some View {
        VStack(alignment: .leading, spacing: 10) {
            titleField
                .padding(.horizontal, 24)
                .padding(.top, 20)
            RichTextEditorView(
                attributedText: $wordAttributedText,
                pendingCommand: $pendingRichTextCommand
            ) { plainText in
                draft.wordText = plainText
            }
            .frame(minHeight: 720)
        }
        .background(Color.white)
        .overlay(Rectangle().stroke(Color(.systemGray3), lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 2)
    }

    private var previewPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Next page")
                .font(.caption.bold())
                .foregroundStyle(AppTheme.muted)
            Text(draft.wordText.isEmpty ? "Continue writing here." : draft.wordText)
                .font(.body)
                .foregroundStyle(AppTheme.ink)
                .lineLimit(10)
            Spacer(minLength: 180)
        }
        .padding(28)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .topLeading)
        .background(Color.white)
        .overlay(Rectangle().stroke(Color(.systemGray3), lineWidth: 1))
    }

    private var bottomEditorDock: some View {
        HStack {
            dockButton("list.bullet")
            dockButton("doc.on.doc")
            dockButton("magnifyingglass")
            Spacer(minLength: 42)
            dockButton("arrow.up.and.down.and.arrow.left.and.right")
            dockButton("square.and.arrow.up")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 6)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }

    private var colorPanel: some View {
        VStack(spacing: 18) {
            HStack {
                Image(systemName: colorTarget == .text ? "eyedropper.halffull" : "highlighter")
                    .font(.title2)
                Spacer()
                Text("Colors")
                    .font(.title2.bold())
                Spacer()
                Button {
                    showingColorPanel = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.title2.weight(.semibold))
                }
                .buttonStyle(.plain)
            }

            Picker("Target", selection: $colorTarget) {
                Text("Text").tag(ColorTarget.text)
                Text("Highlight").tag(ColorTarget.highlight)
            }
            .pickerStyle(.segmented)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 0) {
                ForEach(editorColors, id: \.self) { color in
                    Button {
                        apply(color)
                    } label: {
                        Rectangle()
                            .fill(Color(color))
                            .aspectRatio(1, contentMode: .fit)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(Color.white, lineWidth: selectedColorMatches(color) ? 3 : 0)
                                    .padding(3)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack(spacing: 18) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(colorTarget == .text ? selectedTextColor : selectedHighlightColor))
                    .frame(width: 78, height: 78)
                Button {
                    apply(.clear)
                } label: {
                    Image(systemName: "plus")
                        .font(.title.bold())
                        .frame(width: 48, height: 48)
                        .background(Color(.systemGray5), in: Circle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .padding(24)
        .background(Color(.systemBackground))
    }

    private var spreadsheetEditor: some View {
        VStack(spacing: 14) {
            titleField
            ScrollView([.horizontal, .vertical]) {
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(draft.spreadsheetRows.indices, id: \.self) { row in
                        GridRow {
                            ForEach(draft.spreadsheetRows[row].indices, id: \.self) { column in
                                TextField("Cell", text: Binding(
                                    get: { draft.spreadsheetRows[row][column] },
                                    set: { draft.spreadsheetRows[row][column] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 140)
                            }
                        }
                    }
                }
                .padding()
            }
            .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            HStack {
                Button("Add Row") {
                    let count = draft.spreadsheetRows.first?.count ?? 3
                    draft.spreadsheetRows.append(Array(repeating: "", count: count))
                }
                Spacer()
                Button("Add Column") {
                    for index in draft.spreadsheetRows.indices {
                        draft.spreadsheetRows[index].append("")
                    }
                }
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
    }

    private var slideEditor: some View {
        VStack(spacing: 14) {
            titleField
            List {
                ForEach($draft.slides) { $slide in
                    Section {
                        TextField("Slide title", text: $slide.title)
                        TextEditor(text: $slide.body)
                            .frame(minHeight: 100)
                    }
                }
                .onDelete { offsets in
                    draft.slides.remove(atOffsets: offsets)
                }
                Button {
                    draft.slides.append(SlideDraft(title: "New Slide", body: ""))
                } label: {
                    Label("Add Slide", systemImage: "plus")
                }
            }
            .scrollContentBackground(.hidden)
        }
        .padding(.top, 16)
    }

    private func save() {
        do {
            if draft.kind == .word {
                draft.attributedWordText = wordAttributedText
                draft.wordText = wordAttributedText.string
            }
            _ = try documents.saveEditedDocument(draft)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }

    private static func initialAttributedText(from text: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        return NSAttributedString(string: text, attributes: [
            .font: UIFont.systemFont(ofSize: 17),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph
        ])
    }

    private var pageCount: Int {
        max(2, min(6, Int(ceil(Double(max(draft.wordText.count, 1)) / 900.0))))
    }

    private var editorColors: [UIColor] {
        [
            .black, .darkGray, .gray, .lightGray, .white, .systemBlue, .systemIndigo, .systemPurple,
            .systemTeal, .systemGreen, .systemMint, .systemYellow, .systemOrange, .systemRed, .systemPink, .brown,
            UIColor(red: 0.10, green: 0.25, blue: 0.44, alpha: 1), UIColor(red: 0.18, green: 0.48, blue: 0.68, alpha: 1), UIColor(red: 0.31, green: 0.66, blue: 0.83, alpha: 1), UIColor(red: 0.80, green: 0.56, blue: 0.18, alpha: 1),
            UIColor(red: 0.95, green: 0.76, blue: 0.22, alpha: 1), UIColor(red: 0.64, green: 0.73, blue: 0.24, alpha: 1), UIColor(red: 0.31, green: 0.51, blue: 0.22, alpha: 1), UIColor(red: 0.91, green: 0.35, blue: 0.22, alpha: 1)
        ]
    }

    private func apply(_ color: UIColor) {
        switch colorTarget {
        case .text:
            selectedTextColor = color == .clear ? .label : color
            pendingRichTextCommand = .textColor(selectedTextColor)
        case .highlight:
            selectedHighlightColor = color
            pendingRichTextCommand = .highlightColor(color)
        }
    }

    private func selectedColorMatches(_ color: UIColor) -> Bool {
        let selected = colorTarget == .text ? selectedTextColor : selectedHighlightColor
        return selected.isEqual(color)
    }

    private func displayName(for fontName: String) -> String {
        switch fontName {
        case "AvenirNext-Regular": return "Avenir"
        case "HelveticaNeue": return "Helvetica"
        case "TimesNewRomanPSMT": return "Times"
        default: return fontName
        }
    }

    private func formatButton(_ systemName: String, isText: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
    }

    private func colorButton(color: UIColor, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .bottom) {
                Image(systemName: icon)
                    .frame(width: 32, height: 30)
                Capsule()
                    .fill(Color(color))
                    .frame(width: 22, height: 3)
                    .offset(y: 2)
            }
        }
        .buttonStyle(.plain)
    }

    private func dockButton(_ systemName: String) -> some View {
        Button {} label: {
            Image(systemName: systemName)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.blue)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
    }

    private func documentThumbnail(page: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            RoundedRectangle(cornerRadius: 2)
                .fill(AppTheme.blue.opacity(0.7))
                .frame(width: 24, height: 3)
            ForEach(0..<6, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index % 3 == 0 ? AppTheme.line : Color(.systemGray3))
                    .frame(width: index % 2 == 0 ? 42 : 34, height: 2)
            }
        }
        .padding(8)
        .frame(width: 58, height: 76, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(selectedPage == page ? AppTheme.blue : Color.clear, lineWidth: 3)
        )
    }

    private enum ColorTarget: String, CaseIterable, Hashable {
        case text
        case highlight
    }
}
