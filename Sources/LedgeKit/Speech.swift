import Foundation

/// Text for Ledge to read aloud, already split into sentences. Needs LedgeKit 0.40.0 and `speech`. Ledge makes the
/// voice on the Mac and plays it; nothing is sent anywhere. It gets the next sentence ready while one plays, so they
/// follow on, and tells `handlers.onSpeech` as each begins. Ledge reads one thing at a time: a new start replaces the
/// last, and everything stops when the session ends or the capability is revoked.
public struct Speech: Codable, Sendable, Equatable {
    public static let capability = "speech"
    /// How fast it can go, where 1 is the voice's own pace.
    public static let speeds: ClosedRange<Double> = 0.5...3
    public static let maximumSentences = 20_000
    public static let maximumSentenceLength = 1_000
    /// UTF-8 bytes in all the sentences together, so one message can carry them.
    public static let maximumBytes = 700_000

    /// Names the text, so an event can't be mistaken for one about something read before.
    public var id: String
    public var sentences: [String]
    /// The sentence to begin at.
    public var start: Int
    /// One of `Status.voices`, or nil for the Mac's own. A voice reads only its own language: text in another gets
    /// the Mac's voice for it.
    public var voice: String?
    public var speed: Double

    public init(id: String, sentences: [String], start: Int = 0, voice: String? = nil, speed: Double = 1) {
        (self.id, self.sentences, self.start, self.voice, self.speed) = (id, sentences, start, voice, speed)
    }

    public func validate() throws {
        guard (1...64).contains(id.count) else { throw SurfaceValidationError.invalid("speech id: 1 to 64 characters") }
        guard (1...Self.maximumSentences).contains(sentences.count), sentences.indices.contains(start) else {
            throw SurfaceValidationError.invalid("speech: 1 to \(Self.maximumSentences) sentences, starting at one of them")
        }
        guard sentences.allSatisfy({ $0.count <= Self.maximumSentenceLength && $0.contains { !$0.isWhitespace } }) else {
            throw SurfaceValidationError.invalid("speech: a sentence of 1 to \(Self.maximumSentenceLength) characters")
        }
        guard sentences.reduce(0, { $0 + $1.utf8.count }) <= Self.maximumBytes else {
            throw SurfaceValidationError.tooLarge("speech: over \(Self.maximumBytes) bytes")
        }
        guard Self.speeds.contains(speed) else { throw SurfaceValidationError.invalid("speech speed: 0.5 to 3") }
        guard (voice?.count ?? 1) <= 128 else { throw SurfaceValidationError.invalid("speech voice") }
    }

    /// Something to do to what's being read.
    public enum Command: Codable, Sendable, Equatable {
        case pause, resume, stop
        /// Goes to a sentence, and plays from there if it was playing.
        case jump(Int)
        case speed(Double)
    }

    /// What just happened to the reading.
    public struct Event: Codable, Sendable, Equatable {
        public enum State: String, Codable, Sendable {
            /// `sentence` began, or playing went on from it.
            case speaking
            /// At `sentence`: asked for, or by Ledge, because a microphone came on, the sound output went away or the
            /// Mac went to sleep.
            case paused
            /// The last sentence ended.
            case finished
            /// Stopped, or replaced by something else to read.
            case stopped
            /// It couldn't go on; `problem` says why.
            case failed
        }
        public var id: String
        public var state: State
        public var sentence: Int
        public var problem: String?

        public init(id: String, state: State, sentence: Int, problem: String? = nil) {
            (self.id, self.state, self.sentence, self.problem) = (id, state, sentence, problem)
        }
    }

    public struct Voice: Codable, Sendable, Equatable {
        public var id: String
        /// Like "Zoey".
        public var name: String
        /// Like "en-US".
        public var language: String
        /// One of the downloaded voices, which sound more like a person than the Mac's own. They need
        /// `Status.model` to be ready.
        public var isNatural: Bool

        public init(id: String, name: String, language: String, isNatural: Bool) {
            (self.id, self.name, self.language, self.isNatural) = (id, name, language, isNatural)
        }
    }

    public struct Status: Codable, Sendable, Equatable {
        public var voices: [Voice]
        /// The natural voices' model, downloaded once; nil on a Mac that can't use it (before macOS 15).
        public var model: VoiceTranscribe.Model?

        public init(voices: [Voice] = [], model: VoiceTranscribe.Model? = nil) {
            (self.voices, self.model) = (voices, model)
        }
    }
}

extension Surface {
    /// Ledge tells the add-on how reading is going, as a `Speech.Event`.
    public static let speechMethod = "ledge.speech"
}

extension LedgeHost.Method {
    public static let speak = "ledge.speech.speak"
    public static let speechCommand = "ledge.speech.command"
    public static let speechStatus = "ledge.speech.status"
    public static let speechModel = "ledge.speech.model"
}

extension LedgeHost {
    /// Reads `speech` aloud, replacing whatever was being read. Requires `speech`. Only within a minute of the person
    /// using the add-on, or right after its last text finished, so nothing starts talking on its own.
    public static func speak(_ speech: Speech) async throws {
        try speech.validate()
        _ = try await call(Method.speak, ["speech": JSONValue(encoding: speech)])
    }

    /// Pauses, resumes, stops, moves or changes the speed of the add-on's own reading. Does nothing when there is
    /// none. Requires `speech`.
    public static func speech(_ command: Speech.Command) async throws {
        _ = try await call(Method.speechCommand, ["command": JSONValue(encoding: command)])
    }

    /// The voices there are, and how the natural ones' download is going. Ask every second or so while settings shows
    /// a download. Requires `speech`.
    public static func speechStatus() async throws -> Speech.Status {
        try await call(Method.speechStatus, [:]).decode(Speech.Status.self)
    }

    /// Downloads or deletes the natural voices. A download is only asked for right after the person uses one of the
    /// add-on's controls, and Ledge asks them, in its own alert, before it starts. Requires `speech`.
    @discardableResult
    public static func speechModel(_ action: VoiceTranscribe.ModelAction) async throws -> Speech.Status {
        try await call(Method.speechModel, ["action": .string(action.rawValue)]).decode(Speech.Status.self)
    }
}
