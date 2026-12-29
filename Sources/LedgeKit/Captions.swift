import Foundation

/// Live captions of what the Mac is playing, under the notch, translated if wanted. Needs LedgeKit 0.41.0, `captions`
/// and macOS 26. Ledge listens to the Mac's sound, never a microphone, turns it into text on the Mac with Apple's
/// speech model and draws it; the add-on only starts, stops and picks the options, and never gets the sound or the
/// words. Nothing is saved. Captions stop when the session ends or the capability is revoked.
public struct Captions: Codable, Sendable, Equatable {
    public static let capability = "captions"

    public enum TextSize: String, Codable, Sendable, CaseIterable { case small, medium, large }

    /// The language being spoken, one of `Status.languages`, or nil for the Mac's own. Ledge can't tell it by itself:
    /// the wrong one gives nonsense.
    public var language: String?
    /// One of `Status.translations`, or nil to show what's said as it is.
    public var translateTo: String?
    /// Keeps what was said as a small line above its translation.
    public var showsOriginal: Bool
    public var textSize: TextSize

    public init(language: String? = nil, translateTo: String? = nil, showsOriginal: Bool = false, textSize: TextSize = .medium) {
        (self.language, self.translateTo, self.showsOriginal, self.textSize) = (language, translateTo, showsOriginal, textSize)
    }

    public func validate() throws {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        for language in [language, translateTo].compactMap({ $0 }) {
            guard (2...35).contains(language.count), language.unicodeScalars.allSatisfy(allowed.contains) else {
                throw SurfaceValidationError.invalid("captions language: an identifier like en-IN")
            }
        }
    }

    public struct Language: Codable, Sendable, Equatable {
        /// Like "en-IN".
        public var id: String
        /// False when macOS downloads it from Apple the first time it's used.
        public var isInstalled: Bool

        public init(id: String, isInstalled: Bool) { (self.id, self.isInstalled) = (id, isInstalled) }
    }

    public struct Status: Codable, Sendable, Equatable {
        public enum State: String, Codable, Sendable {
            case off
            /// Getting ready, which can include macOS downloading the language.
            case starting
            case on
        }
        public var state: State
        /// Why captions stopped or couldn't start, or why they aren't being translated.
        public var problem: String?
        /// The languages Ledge can caption on this Mac.
        public var languages: [Language]
        /// The languages captions can be translated into, like "en".
        public var translations: [String]

        public init(state: State = .off, problem: String? = nil, languages: [Language] = [], translations: [String] = []) {
            (self.state, self.problem, self.languages, self.translations) = (state, problem, languages, translations)
        }
    }
}

extension Surface {
    /// Ledge tells the add-on that captions started, stopped or hit a problem, as a `Captions.Status`.
    public static let captionsMethod = "ledge.captions"
}

extension LedgeHost.Method {
    public static let startCaptions = "ledge.captions.start"
    public static let stopCaptions = "ledge.captions.stop"
    public static let captionsStatus = "ledge.captions.status"
}

extension LedgeHost {
    /// Starts captions, or changes the options of the add-on's own while they're on. Starting is only allowed right
    /// after the person uses one of the add-on's controls or its shortcut. Returns at once; `handlers.onCaptions` says
    /// when they're on, and when the person stops them from the captions themselves. Requires `captions`.
    public static func startCaptions(_ captions: Captions) async throws {
        try captions.validate()
        _ = try await call(Method.startCaptions, ["captions": JSONValue(encoding: captions)])
    }

    /// Stops the add-on's own captions. Requires `captions`.
    public static func stopCaptions() async throws { _ = try await call(Method.stopCaptions, [:]) }

    /// Whether they're on, and the languages there are. Requires `captions`.
    public static func captionsStatus() async throws -> Captions.Status {
        try await call(Method.captionsStatus, [:]).decode(Captions.Status.self)
    }
}
