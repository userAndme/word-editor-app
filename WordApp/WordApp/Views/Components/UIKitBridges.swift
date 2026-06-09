import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisionKit

struct DocumentImporterView: UIViewControllerRepresentable {
    var onImport: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types: [UTType] = [.pdf, .text, .rtf, .commaSeparatedText, .item]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onImport: onImport)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onImport: (URL) -> Void

        init(onImport: @escaping (URL) -> Void) {
            self.onImport = onImport
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onImport(url)
        }
    }
}

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        context.coordinator.url = url
        uiViewController.reloadData()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ScannerView: UIViewControllerRepresentable {
    var onComplete: ([UIImage]) -> Void
    var onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard VNDocumentCameraViewController.isSupported else {
            let controller = UIViewController()
            controller.view.backgroundColor = .systemBackground
            return controller
        }
        let scanner = VNDocumentCameraViewController()
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete, onCancel: onCancel)
    }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onComplete: ([UIImage]) -> Void
        let onCancel: () -> Void

        init(onComplete: @escaping ([UIImage]) -> Void, onCancel: @escaping () -> Void) {
            self.onComplete = onComplete
            self.onCancel = onCancel
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var images: [UIImage] = []
            for index in 0..<scan.pageCount {
                images.append(scan.imageOfPage(at: index))
            }
            controller.dismiss(animated: true) {
                self.onComplete(images)
            }
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            controller.dismiss(animated: true) {
                self.onCancel()
            }
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            AnalyticsService.log("scan_error", parameters: ["reason": error.localizedDescription])
            controller.dismiss(animated: true) {
                self.onCancel()
            }
        }
    }
}

enum PrintHelper {
    static func print(url: URL, jobName: String) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        controller.printInfo = info
        controller.printingItem = url
        controller.present(animated: true)
    }
}

enum RichTextCommand {
    case bold
    case italic
    case underline
    case strikethrough
    case textColor(UIColor)
    case highlightColor(UIColor)
    case fontSize(CGFloat)
    case fontName(String)
    case alignment(NSTextAlignment)
    case undo
    case redo
    case clearFormatting
}

struct RichTextEditorView: UIViewRepresentable {
    @Binding var attributedText: NSAttributedString
    @Binding var pendingCommand: RichTextCommand?

    var onPlainTextChange: (String) -> Void

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.backgroundColor = .clear
        textView.delegate = context.coordinator
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 24, left: 24, bottom: 24, right: 24)
        textView.font = UIFont.systemFont(ofSize: 17)
        textView.allowsEditingTextAttributes = true
        textView.adjustsFontForContentSizeCategory = true
        textView.attributedText = attributedText
        textView.typingAttributes = [
            .font: UIFont.systemFont(ofSize: 17),
            .foregroundColor: UIColor.label,
            .paragraphStyle: NSMutableParagraphStyle()
        ]
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        if !context.coordinator.isUpdatingFromView, textView.attributedText != attributedText {
            let selectedRange = textView.selectedRange
            textView.attributedText = attributedText
            textView.selectedRange = selectedRange
        }

        guard let command = pendingCommand else { return }
        context.coordinator.apply(command, to: textView)
        DispatchQueue.main.async {
            pendingCommand = nil
            attributedText = textView.attributedText
            onPlainTextChange(textView.text)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: RichTextEditorView
        var isUpdatingFromView = false

        init(parent: RichTextEditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            isUpdatingFromView = true
            parent.attributedText = textView.attributedText
            parent.onPlainTextChange(textView.text)
            isUpdatingFromView = false
        }

        func apply(_ command: RichTextCommand, to textView: UITextView) {
            switch command {
            case .bold:
                toggleSymbolicTrait(.traitBold, in: textView)
            case .italic:
                toggleSymbolicTrait(.traitItalic, in: textView)
            case .underline:
                toggleAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, in: textView)
            case .strikethrough:
                toggleAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, in: textView)
            case .textColor(let color):
                applyAttribute(.foregroundColor, value: color, in: textView)
            case .highlightColor(let color):
                applyAttribute(.backgroundColor, value: color, in: textView)
            case .fontSize(let size):
                applyFontTransform(in: textView) { font in
                    UIFont(descriptor: font.fontDescriptor, size: size)
                }
            case .fontName(let name):
                applyFontTransform(in: textView) { font in
                    let descriptor = UIFontDescriptor(name: name, size: font.pointSize)
                    return UIFont(descriptor: descriptor, size: font.pointSize)
                }
            case .alignment(let alignment):
                let paragraph = currentParagraphStyle(in: textView)
                paragraph.alignment = alignment
                applyAttribute(.paragraphStyle, value: paragraph, in: textView)
            case .undo:
                textView.undoManager?.undo()
            case .redo:
                textView.undoManager?.redo()
            case .clearFormatting:
                clearFormatting(in: textView)
            }
        }

        private func selectedRange(in textView: UITextView) -> NSRange {
            if textView.selectedRange.length > 0 {
                return textView.selectedRange
            }
            return NSRange(location: max(0, textView.selectedRange.location - 1), length: textView.selectedRange.location > 0 ? 1 : 0)
        }

        private func applyAttribute(_ key: NSAttributedString.Key, value: Any, in textView: UITextView) {
            let range = selectedRange(in: textView)
            if range.length > 0 {
                let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
                mutable.addAttribute(key, value: value, range: range)
                textView.attributedText = mutable
                textView.selectedRange = range
            }
            textView.typingAttributes[key] = value
        }

        private func toggleAttribute(_ key: NSAttributedString.Key, value: Any, in textView: UITextView) {
            let range = selectedRange(in: textView)
            guard range.length > 0 else {
                textView.typingAttributes[key] = textView.typingAttributes[key] == nil ? value : nil
                return
            }

            let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
            let existing = mutable.attribute(key, at: range.location, effectiveRange: nil)
            if existing == nil {
                mutable.addAttribute(key, value: value, range: range)
            } else {
                mutable.removeAttribute(key, range: range)
            }
            textView.attributedText = mutable
            textView.selectedRange = range
        }

        private func toggleSymbolicTrait(_ trait: UIFontDescriptor.SymbolicTraits, in textView: UITextView) {
            applyFontTransform(in: textView) { font in
                var traits = font.fontDescriptor.symbolicTraits
                if traits.contains(trait) {
                    traits.remove(trait)
                } else {
                    traits.insert(trait)
                }
                guard let descriptor = font.fontDescriptor.withSymbolicTraits(traits) else { return font }
                return UIFont(descriptor: descriptor, size: font.pointSize)
            }
        }

        private func applyFontTransform(in textView: UITextView, transform: (UIFont) -> UIFont) {
            let range = selectedRange(in: textView)
            if range.length > 0 {
                let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
                mutable.enumerateAttribute(.font, in: range) { value, subrange, _ in
                    let font = (value as? UIFont) ?? UIFont.systemFont(ofSize: 17)
                    mutable.addAttribute(.font, value: transform(font), range: subrange)
                }
                textView.attributedText = mutable
                textView.selectedRange = range
            }

            let currentFont = (textView.typingAttributes[.font] as? UIFont) ?? UIFont.systemFont(ofSize: 17)
            textView.typingAttributes[.font] = transform(currentFont)
        }

        private func clearFormatting(in textView: UITextView) {
            let range = selectedRange(in: textView)
            guard range.length > 0 else { return }
            let mutable = NSMutableAttributedString(attributedString: textView.attributedText)
            mutable.setAttributes([
                .font: UIFont.systemFont(ofSize: 17),
                .foregroundColor: UIColor.label
            ], range: range)
            textView.attributedText = mutable
            textView.selectedRange = range
        }

        private func currentParagraphStyle(in textView: UITextView) -> NSMutableParagraphStyle {
            let location = min(textView.selectedRange.location, max(textView.attributedText.length - 1, 0))
            let style = textView.attributedText.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle
            return style?.mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
        }
    }
}
