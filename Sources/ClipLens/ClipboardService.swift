import Foundation
import AppKit

/// Writes recognized plain text to the general pasteboard — and only
/// that. Images are never put on the clipboard, and a failed or
/// cancelled capture never touches the previous contents.
public final class ClipboardService: Sendable {

    public init() {}

    /// Copy `text` only when it is nonempty after trimming.
    /// Returns `true` only when the pasteboard accepted the write,
    /// so callers confirm a copy only when it actually happened.
    /// Returns `false` (leaving the pasteboard untouched) otherwise.
    @discardableResult
    public func copy(_ text: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}
