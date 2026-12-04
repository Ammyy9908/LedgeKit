import Foundation

/// Voice Transcribe: dictate into any app. A shortcut starts and finishes, or a key is held while talking; Ledge shows
/// the words in the notch and types them where the person is, or copies them when there's nowhere to type. Needs
/// LedgeKit 0.32.0, `voice-transcribe` and macOS 26. Ledge listens and transcribes on the Mac with Apple's dictation
/// model; the add-on only picks the options and never hears the audio or sees the text. Ledge drops the options when
/// the session ends or the capability is revoked.
public struct VoiceTranscribe: Codable, Sendable, Equatable {
    public static let capability = "voice-transcribe"

    /// A shortcut pressed to start dictating and again to finish.
    public enum Shortcut: String, Codable, Sendable, CaseIterable {
        case off
        /// ⌃⌥⌘Space. (⌃⌥Space is macOS's shortcut for the next input source.)
        case controlOptionCommandSpace
        /// ⌃⌥V.
        case controlOptionV
    }

    /// A key held while talking; letting go finishes. A quick tap, or another key while holding, does nothing.
    public enum HoldKey: String, Codable, Sendable, CaseIterable {
        case off, rightOption, rightCommand, fn
    }

    public var shortcut: Shortcut
    public var holdKey: HoldKey
    /// A language like "en-IN", or nil for the Mac's own. `Status.languages` lists those Ledge can dictate.
    public var language: String?
    /// Types a space after each dictation, so the next one doesn't run into it.
    public var spaceAfter: Bool

    public init(shortcut: Shortcut = .controlOptionCommandSpace, holdKey: HoldKey = .rightOption,
                language: String? = nil, spaceAfter: Bool = true) {
        self.shortcut = shortcut
        self.holdKey = holdKey
        self.language = language
        self.spaceAfter = spaceAfter
    }

    public func validate() throws {
        if let language {
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
            guard (2...35).contains(language.count), language.unicodeScalars.allSatisfy(allowed.contains) else {
                throw SurfaceValidationError.invalid("voice transcribe language: an identifier like en-IN")
            }
        }
    }

    /// What Ledge made of the options.
    public struct Status: Codable, Sendable, Equatable {
        /// The shortcut, like "⌃⌥V", when another shortcut already uses it. Holding the key still works.
        public var takenShortcut: String?
        /// The languages Ledge can dictate on this Mac, as identifiers like "en-IN", for a picker.
        public var languages: [String]

        public init(takenShortcut: String? = nil, languages: [String] = []) {
            self.takenShortcut = takenShortcut
            self.languages = languages
        }
    }
}

extension LedgeHost.Method {
    public static let configureVoiceTranscribe = "ledge.voiceTranscribe.configure"
}

extension LedgeHost {
    /// Turns Voice Transcribe on with these options, or off with nil, and says whether the shortcut is taken and
    /// which languages there are. Requires `voice-transcribe`. Ledge needs the microphone, and Accessibility to watch
    /// the hold key and to type; ask for them from the add-on's settings. Refused before macOS 26, for a language
    /// Ledge can't dictate, or when the options are invalid.
    @discardableResult
    public static func configureVoiceTranscribe(_ options: VoiceTranscribe?) async throws -> VoiceTranscribe.Status {
        if let options { try options.validate() }
        let value = try options.map { try JSONValue(encoding: $0) } ?? .null
        return try await call(Method.configureVoiceTranscribe, ["options": value]).decode(VoiceTranscribe.Status.self)
    }
}
