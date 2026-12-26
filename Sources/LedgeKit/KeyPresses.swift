import Foundation

/// A key went down or came back up, for add-ons that react to typing, such as keyboard sounds. Needs LedgeKit 0.39.0
/// and `key-presses`.
/// Ledge listens for the keys and says only what kind each one was. The add-on never learns which letter, number or
/// shortcut was typed, or in which app. Ledge stops when the session ends or the capability is revoked.
public struct KeyPress: Codable, Sendable, Equatable {
    public static let capability = "key-presses"

    /// The keys that sound different on a real keyboard. Everything else is `other`.
    public enum Key: String, Codable, Sendable, CaseIterable {
        case space
        /// Return, or Enter on a number pad.
        case `return`
        case delete
        /// ⌘, ⇧, ⌥, ⌃, fn or Caps Lock, without saying which. Caps Lock only goes down.
        case modifier
        /// A button on the mouse or trackpad, wherever it was clicked.
        case click
        case other
    }

    public var key: Key
    /// True as the key goes down, false as it comes back up. A held key goes down once, however long it repeats.
    public var isDown: Bool

    public init(_ key: Key, isDown: Bool) {
        self.key = key
        self.isDown = isDown
    }
}

extension Surface {
    /// Ledge tells the add-on about a key, as a `KeyPress`.
    public static let keyPressMethod = "ledge.keyPress"
}

extension LedgeHost.Method {
    public static let watchKeyPresses = "ledge.keyPresses.watch"
}

extension LedgeHost {
    /// Starts or stops `handlers.onKeyPress`. Requires `key-presses`. Refused while Ledge doesn't have Accessibility,
    /// so catch the error and show it: the person allows it from the add-on's settings. macOS keeps password fields to
    /// itself, so nothing arrives while one has the cursor.
    public static func watchKeyPresses(_ on: Bool) async throws {
        _ = try await call(Method.watchKeyPresses, ["on": .bool(on)])
    }
}
