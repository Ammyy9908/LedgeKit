import Foundation

/// Voice Transcribe: dictate into any app. A shortcut starts and finishes, or a key is held while talking; Ledge shows
/// the words in the notch and types them where the person is, or copies them when there's nowhere to type. Needs
/// LedgeKit 0.32.0 (0.33.0 for `vocabulary`), `voice-transcribe` and macOS 26. Ledge listens and transcribes on the Mac with Apple's dictation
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

    /// What turns speech into text, all on the Mac. Parakeet and Whisper download a model the first time they're
    /// picked (`Status.model` says how far along); until it's ready Ledge uses Apple's. Since LedgeKit 0.33.0.
    public enum Engine: String, Codable, Sendable, CaseIterable {
        /// Apple's dictation model: built in, shows words as they're heard, 54 languages. Ignores `vocabulary`.
        case apple
        /// NVIDIA's Parakeet TDT v3: fast, 25 European languages detected on its own, and `vocabulary`.
        case parakeet
        /// OpenAI's Whisper large-v3 turbo: about 99 languages, and `vocabulary`. The slowest to finish.
        case whisper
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
    /// Since LedgeKit 0.33.0.
    public var engine: Engine
    /// Words and names to spell this way, like "Ledge" or "Sumit", which Parakeet and Whisper favour when they hear
    /// them. At most ``maximumWords``, each up to ``maximumWordLength`` characters. Since LedgeKit 0.33.0.
    public var vocabulary: [String]

    public static let maximumWords = 100
    public static let maximumWordLength = 50

    public init(shortcut: Shortcut = .controlOptionCommandSpace, holdKey: HoldKey = .rightOption,
                language: String? = nil, spaceAfter: Bool = true, engine: Engine = .apple, vocabulary: [String] = []) {
        self.shortcut = shortcut
        self.holdKey = holdKey
        self.language = language
        self.spaceAfter = spaceAfter
        self.engine = engine
        self.vocabulary = vocabulary
    }

    private enum CodingKeys: String, CodingKey { case shortcut, holdKey, language, spaceAfter, engine, vocabulary }

    // Options from before 0.33.0 have no engine or vocabulary.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(shortcut: try c.decode(Shortcut.self, forKey: .shortcut),
                  holdKey: try c.decode(HoldKey.self, forKey: .holdKey),
                  language: try c.decodeIfPresent(String.self, forKey: .language),
                  spaceAfter: try c.decode(Bool.self, forKey: .spaceAfter),
                  engine: try c.decodeIfPresent(Engine.self, forKey: .engine) ?? .apple,
                  vocabulary: try c.decodeIfPresent([String].self, forKey: .vocabulary) ?? [])
    }

    public func validate() throws {
        if let language {
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
            guard (2...35).contains(language.count), language.unicodeScalars.allSatisfy(allowed.contains) else {
                throw SurfaceValidationError.invalid("voice transcribe language: an identifier like en-IN")
            }
        }
        guard vocabulary.count <= Self.maximumWords else {
            throw SurfaceValidationError.tooLarge("voice transcribe vocabulary: over \(Self.maximumWords) words")
        }
        for word in vocabulary {
            guard (1...Self.maximumWordLength).contains(word.count),
                  word.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && !CharacterSet.newlines.contains($0) })
            else { throw SurfaceValidationError.invalid("voice transcribe vocabulary: 1–\(Self.maximumWordLength) characters on one line") }
        }
    }

    /// What Ledge made of the options.
    public struct Status: Codable, Sendable, Equatable {
        /// The shortcut, like "⌃⌥V", when another shortcut already uses it. Holding the key still works.
        public var takenShortcut: String?
        /// The languages Ledge can dictate on this Mac, as identifiers like "en-IN", for a picker. Apple's; Whisper
        /// takes these too, and Parakeet picks its own.
        public var languages: [String]
        /// The engine's model, for Parakeet and Whisper; nil for Apple's. Since LedgeKit 0.33.0.
        public var model: Model?
        /// Totals of every dictation so far, counted by Ledge; nil from Ledge before LedgeKit 0.34.0.
        public var statistics: Statistics?

        public init(takenShortcut: String? = nil, languages: [String] = [], model: Model? = nil, statistics: Statistics? = nil) {
            self.takenShortcut = takenShortcut
            self.languages = languages
            self.model = model
            self.statistics = statistics
        }
    }

    /// How much has been dictated: counts only, kept by Ledge on the Mac. Since LedgeKit 0.34.0.
    public struct Statistics: Codable, Sendable, Equatable {
        /// Words typed or copied from dictation.
        public var words: Int
        /// Time spent talking, from start to finish of each dictation, in seconds.
        public var seconds: Double
        public var dictations: Int
        /// The same counts for each day with a dictation, oldest first, for the last year at most
        /// (``maximumDays``), to show a period or a grid of days.
        public var days: [Day]

        public static let maximumDays = 371

        public init(words: Int = 0, seconds: Double = 0, dictations: Int = 0, days: [Day] = []) {
            (self.words, self.seconds, self.dictations, self.days) = (words, seconds, dictations, days)
        }

        /// One day's dictation on the Mac's calendar.
        public struct Day: Codable, Sendable, Equatable {
            /// Like "2026-12-05".
            public var date: String
            public var words: Int
            public var seconds: Double
            public var dictations: Int
            public init(date: String, words: Int = 0, seconds: Double = 0, dictations: Int = 0) {
                (self.date, self.words, self.seconds, self.dictations) = (date, words, seconds, dictations)
            }
        }

        /// Words a minute while talking, or nil before anything was said.
        public var wordsPerMinute: Double? { seconds > 0 ? Double(words) / seconds * 60 : nil }

        /// Seconds saved against typing the same words at `typingWordsPerMinute`, never below zero.
        public func secondsSaved(typingWordsPerMinute: Double = 40) -> Double {
            max(0, Double(words) / typingWordsPerMinute * 60 - seconds)
        }
    }

    /// Where the engine's model is. Until it's ready, dictation uses Apple's engine.
    public struct Model: Codable, Sendable, Equatable {
        public enum State: String, Codable, Sendable {
            /// Downloading, or loading from disk when `progress` is nil.
            case downloading, ready, failed
            /// Not on this Mac. Ledge downloads a model only when asked with `voiceTranscribeModel(.download)`, after
            /// the person agrees in Ledge's own alert. Since LedgeKit 0.35.0; Ledge says `failed` to older add-ons.
            case notInstalled
        }
        public var state: State
        /// 0 to 1 while downloading.
        public var progress: Double?
        /// Why it failed, in a sentence.
        public var problem: String?
        /// The download's size in bytes, roughly, to show before and while it downloads.
        public var bytes: Int64?

        public init(state: State, progress: Double? = nil, problem: String? = nil, bytes: Int64? = nil) {
            self.state = state
            self.progress = progress
            self.problem = problem
            self.bytes = bytes
        }
    }
}

extension LedgeHost.Method {
    public static let configureVoiceTranscribe = "ledge.voiceTranscribe.configure"
    public static let voiceTranscribeStatus = "ledge.voiceTranscribe.status"
    public static let voiceTranscribeModel = "ledge.voiceTranscribe.model"
}

extension VoiceTranscribe {
    /// What to do with the chosen engine's model. Since LedgeKit 0.35.0.
    public enum ModelAction: String, Codable, Sendable {
        /// Ledge first asks the person, in its own alert naming the model, its size, where it comes from and its
        /// licence; only then it downloads. Asking again over a model that's there downloads it afresh.
        case download
        /// Removes the model from the Mac; dictation uses Apple's engine until it's downloaded again.
        case delete
    }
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

    /// The same answer as the last `configureVoiceTranscribe`, with the model's progress and the statistics now. Call
    /// it every second or so while the settings page shows a download, and when the page shows again. Requires
    /// `voice-transcribe` and LedgeKit 0.33.0 (0.34.0 for `statistics`).
    public static func voiceTranscribeStatus() async throws -> VoiceTranscribe.Status {
        try await call(Method.voiceTranscribeStatus, [:]).decode(VoiceTranscribe.Status.self)
    }

    /// Downloads or deletes the chosen engine's model (Parakeet or Whisper), answering with the status. A download is
    /// only asked for right after the person uses one of the add-on's controls, and Ledge asks them before it starts;
    /// if they say no, the status comes back unchanged. Requires `voice-transcribe` and LedgeKit 0.35.0.
    @discardableResult
    public static func voiceTranscribeModel(_ action: VoiceTranscribe.ModelAction) async throws -> VoiceTranscribe.Status {
        try await call(Method.voiceTranscribeModel, ["action": .string(action.rawValue)]).decode(VoiceTranscribe.Status.self)
    }
}
