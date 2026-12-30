import AppKit

/// Puts recognized text on the clipboard, never a picture.
enum ClipboardService {

    /// Returns false when macOS did not take the text.
    @MainActor static func copy(_ text: String) -> Bool {
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        return clipboard.setString(text, forType: .string)
    }
}
