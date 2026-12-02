import Foundation

/// Window previews: hover an app's Dock icon to see its windows as pictures, and a switcher that steps through
/// every window while a key is held, with search. Needs LedgeKit 0.30.0 and `window-previews`.
/// Ledge finds the windows, draws the pictures and switches; the add-on only picks the options and never sees a
/// window, its title or its picture. Ledge drops the options when the session ends or the capability is revoked.
public struct WindowPreviews: Codable, Sendable, Equatable {
    public static let capability = "window-previews"

    /// The switcher's keys. Hold the modifiers and press Tab to step through every window, or ` for the front app's;
    /// add Shift to step back. ⌘Tab stays macOS's app switcher.
    public enum Shortcut: String, Codable, Sendable, CaseIterable {
        /// ⌥Tab and ⌥`.
        case optionTab
        /// ⌃⌥Tab and ⌃⌥`, for when ⌥Tab is taken.
        case controlOptionTab
    }

    /// How big the window pictures are.
    public enum Size: String, Codable, Sendable, CaseIterable {
        case small, medium, large
    }

    /// Previews over the Dock icon the pointer is on.
    public var dockPreviews: Bool
    /// The window switcher on `shortcut`.
    public var switcher: Bool
    public var shortcut: Shortcut
    public var size: Size
    /// Whether each picture has its window's title above it.
    public var showsTitles: Bool

    public init(dockPreviews: Bool = true, switcher: Bool = true, shortcut: Shortcut = .optionTab, size: Size = .medium,
                showsTitles: Bool = true) {
        self.dockPreviews = dockPreviews
        self.switcher = switcher
        self.shortcut = shortcut
        self.size = size
        self.showsTitles = showsTitles
    }
}

extension LedgeHost.Method {
    public static let configureWindowPreviews = "ledge.windowPreviews.configure"
}

extension LedgeHost {
    /// Turns window previews on with these options, or off with nil. Requires `window-previews`. Ledge needs
    /// Accessibility to find and switch windows and Screen Recording for the pictures; ask for both from the add-on's
    /// settings. Without Screen Recording the cards show app icons. Refused when another app owns the shortcut, so
    /// catch the error and say so on the page.
    public static func configureWindowPreviews(_ options: WindowPreviews?) async throws {
        let value = try options.map { try JSONValue(encoding: $0) } ?? .null
        _ = try await call(Method.configureWindowPreviews, ["options": value])
    }
}
