import Foundation

/// Selection actions: a small bar of buttons beside text the user selects with the mouse in any app.
/// Needs LedgeKit 0.37.0 and `selection-actions`.
/// Ledge reads the selection, draws the bar and does what its buttons say; selected text never goes to the add-on.
/// Ledge drops the options when the session ends or the capability is revoked.
public struct SelectionActions: Codable, Sendable, Equatable {
    public static let capability = "selection-actions"

    public enum Button: String, Codable, Sendable, CaseIterable {
        case copy
        /// Opens the selection in `searchEngine`, in the default browser. This sends the text to that search engine,
        /// so say so in the add-on's settings.
        case search
        /// Opens Ledge's on-device translator. Shows only while an add-on allowed `selection-translation` has
        /// configured it.
        case translate
        /// The answer, when the selection is a sum. Pressing it copies the answer.
        case calculate
        /// Opens a card that proofreads, shortens or rewords the selection with Apple's on-device model. Shows only on
        /// macOS 26 or later with Apple Intelligence on, for a language the model supports.
        case rewrite
    }

    /// Where `search` goes. A fixed list, so an add-on can't have selected text sent to an address of its own.
    public enum SearchEngine: String, Codable, Sendable, CaseIterable {
        case google, duckDuckGo, bing, brave
    }

    /// The buttons to show, in this order. At least one, each once.
    public var buttons: [Button]
    public var searchEngine: SearchEngine

    public init(buttons: [Button] = Button.allCases, searchEngine: SearchEngine = .google) {
        self.buttons = buttons
        self.searchEngine = searchEngine
    }

    public func validate() throws {
        guard !buttons.isEmpty, Set(buttons).count == buttons.count else {
            throw SurfaceValidationError.invalid("selection actions buttons: at least one, each once")
        }
    }
}

extension LedgeHost.Method {
    public static let configureSelectionActions = "ledge.selectionActions.configure"
}

extension LedgeHost {
    /// Turns the selection bar on with these options, or off with nil. Requires `selection-actions`. Ledge needs
    /// Accessibility to read selections; ask for it from the add-on's settings. Turn it on only when the user asked
    /// for it. Password fields and oversized selections never show the bar. Refused when the options are invalid.
    public static func configureSelectionActions(_ options: SelectionActions?) async throws {
        try options?.validate()
        let value = try options.map { try JSONValue(encoding: $0) } ?? .null
        _ = try await call(Method.configureSelectionActions, ["options": value])
    }
}
