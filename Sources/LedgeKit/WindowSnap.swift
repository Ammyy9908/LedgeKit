import Foundation

/// Window Snap: put windows in halves, quarters and thirds of the screen with shortcuts, or by dragging them to a
/// screen's edges and corners. Needs LedgeKit 0.31.0 and `window-snap`.
/// Ledge moves the windows; the add-on only picks the options and never sees a window or its title. Ledge drops the
/// options when the session ends or the capability is revoked.
public struct WindowSnap: Codable, Sendable, Equatable {
    public static let capability = "window-snap"

    /// Keys held with the shortcuts' keys, or while dragging.
    public enum Keys: String, Codable, Sendable, CaseIterable {
        /// ⌃⌥.
        case controlOption
        /// ⌃⌥⌘, for when ⌃⌥ shortcuts are taken.
        case controlOptionCommand
    }

    /// Room kept free at each screen edge, in points, for a custom dock or bar macOS doesn't know about. 0 to 400.
    public struct Edges: Codable, Sendable, Equatable {
        public var top: Double, left: Double, bottom: Double, right: Double

        public init(top: Double = 0, left: Double = 0, bottom: Double = 0, right: Double = 0) {
            (self.top, self.left, self.bottom, self.right) = (top, left, bottom, right)
        }
    }

    /// The keyboard shortcuts, with `shortcutKeys`: arrows for halves, U I J K for quarters, D F G for thirds, E T for
    /// two-thirds, Return to maximize, C to centre and Delete to restore. Pressing a half again moves the window to
    /// the next display that way.
    public var shortcuts: Bool
    public var shortcutKeys: Keys
    /// Holding `dragKeys` and dragging anywhere in a window moves it, and dropping it at an edge or corner snaps it.
    public var dragAnywhere: Bool
    public var dragKeys: Keys
    /// Dragging a window by its title bar to an edge or corner snaps it, with no keys held.
    public var titleBarSnap: Bool
    /// Points around each snapped window and between neighbours. 0 to 40.
    public var gap: Double
    public var reserved: Edges

    public init(shortcuts: Bool = true, shortcutKeys: Keys = .controlOption, dragAnywhere: Bool = true,
                dragKeys: Keys = .controlOption, titleBarSnap: Bool = false, gap: Double = 0, reserved: Edges = .init()) {
        self.shortcuts = shortcuts
        self.shortcutKeys = shortcutKeys
        self.dragAnywhere = dragAnywhere
        self.dragKeys = dragKeys
        self.titleBarSnap = titleBarSnap
        self.gap = gap
        self.reserved = reserved
    }

    public func validate() throws {
        guard (0...40).contains(gap) else { throw SurfaceValidationError.invalid("window snap gap: 0 to 40 points") }
        guard [reserved.top, reserved.left, reserved.bottom, reserved.right].allSatisfy({ (0...400).contains($0) }) else {
            throw SurfaceValidationError.invalid("window snap room at an edge: 0 to 400 points")
        }
    }

    /// What Ledge made of the options.
    public struct Status: Codable, Sendable, Equatable {
        /// Shortcuts another shortcut already uses, in Ledge or another app, like "⌃⌥C". The rest work.
        public var takenShortcuts: [String]

        public init(takenShortcuts: [String] = []) { self.takenShortcuts = takenShortcuts }
    }
}

extension LedgeHost.Method {
    public static let configureWindowSnap = "ledge.windowSnap.configure"
}

extension LedgeHost {
    /// Turns Window Snap on with these options, or off with nil, and says which shortcuts are taken. Requires
    /// `window-snap`. Ledge needs Accessibility to move windows; ask for it from the add-on's settings. Refused when
    /// the options are out of range.
    @discardableResult
    public static func configureWindowSnap(_ options: WindowSnap?) async throws -> WindowSnap.Status {
        if let options { try options.validate() }
        let value = try options.map { try JSONValue(encoding: $0) } ?? .null
        return try await call(Method.configureWindowSnap, ["options": value]).decode(WindowSnap.Status.self)
    }
}
