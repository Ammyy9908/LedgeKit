import Foundation
import Testing
@testable import LedgeKit

@Test func voiceTranscribeDefaultsToAShortcutAndHoldingRightOption() throws {
    let options = VoiceTranscribe()
    #expect(options.shortcut == .controlOptionCommandSpace && options.holdKey == .rightOption)
    #expect(options.language == nil && options.spaceAfter)
    try options.validate()
    let changed = VoiceTranscribe(shortcut: .controlOptionV, holdKey: .fn, language: "en-IN", spaceAfter: false)
    try changed.validate()
    #expect(try JSONDecoder().decode(VoiceTranscribe.self, from: JSONEncoder().encode(changed)) == changed)
}

@Test func voiceTranscribeRejectsMalformedLanguagesAndUnknownKeys() {
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(language: "e").validate() }
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(language: "en IN; rm").validate() }
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(VoiceTranscribe.HoldKey.self, from: Data(#""leftShift""#.utf8))
    }
}

@Test func voiceTranscribeVocabularyRoundTripsAndOldOptionsDecodeWithoutIt() throws {
    let options = VoiceTranscribe(vocabulary: ["Ledge", "Sumit", "SwiftUI"])
    try options.validate()
    #expect(try JSONDecoder().decode(VoiceTranscribe.self, from: JSONEncoder().encode(options)) == options)
    let old = Data(#"{"shortcut":"controlOptionV","holdKey":"fn","spaceAfter":false}"#.utf8)
    #expect(try JSONDecoder().decode(VoiceTranscribe.self, from: old) == VoiceTranscribe(shortcut: .controlOptionV, holdKey: .fn, spaceAfter: false))
}

@Test func voiceTranscribeEngineDefaultsToAppleAndStatusCarriesTheModel() throws {
    #expect(VoiceTranscribe().engine == .apple)
    let whisper = VoiceTranscribe(engine: .whisper, vocabulary: ["Ledge"])
    #expect(try JSONDecoder().decode(VoiceTranscribe.self, from: JSONEncoder().encode(whisper)) == whisper)
    let status = VoiceTranscribe.Status(languages: ["en-IN"], model: .init(state: .downloading, progress: 0.4, bytes: 600_000_000))
    #expect(try JSONDecoder().decode(VoiceTranscribe.Status.self, from: JSONEncoder().encode(status)) == status)
    // A 0.32 Ledge answers without a model.
    let old = try JSONDecoder().decode(VoiceTranscribe.Status.self, from: Data(#"{"languages":["en-IN"]}"#.utf8))
    #expect(old.model == nil)
}

@Test func voiceTranscribeRejectsTooManyOrMalformedWords() {
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(vocabulary: [""]).validate() }
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(vocabulary: ["two\nlines"]).validate() }
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(vocabulary: [String(repeating: "a", count: 51)]).validate() }
    #expect(throws: SurfaceValidationError.self) { try VoiceTranscribe(vocabulary: (0...100).map { "w\($0)" }).validate() }
}

@Test func voiceTranscribeStatisticsWorkOutSpeedAndTimeSavedAndOldStatusesHaveNone() throws {
    let stats = VoiceTranscribe.Statistics(words: 11, seconds: 5.24, dictations: 1)
    #expect(Int(stats.wordsPerMinute!.rounded()) == 126)
    #expect(Int(stats.secondsSaved().rounded()) == 11)  // 16.5 s to type at 40 a minute, less 5.2 s talking
    #expect(VoiceTranscribe.Statistics().wordsPerMinute == nil)
    #expect(VoiceTranscribe.Statistics(words: 2, seconds: 30).secondsSaved() == 0)
    let old = try JSONDecoder().decode(VoiceTranscribe.Status.self, from: Data(#"{"languages":["en-US"]}"#.utf8))
    #expect(old.statistics == nil)
    let status = VoiceTranscribe.Status(statistics: stats)
    #expect(try JSONDecoder().decode(VoiceTranscribe.Status.self, from: JSONEncoder().encode(status)) == status)
}

@Test func voiceTranscribeModelsCanBeNotInstalledAndActionsAreNamed() throws {
    let status = VoiceTranscribe.Status(model: .init(state: .notInstalled, bytes: 600_000_000))
    #expect(try JSONDecoder().decode(VoiceTranscribe.Status.self, from: JSONEncoder().encode(status)) == status)
    #expect(VoiceTranscribe.ModelAction(rawValue: "download") == .download && VoiceTranscribe.ModelAction(rawValue: "delete") == .delete)
    #expect(LedgeHost.Method.voiceTranscribeModel == "ledge.voiceTranscribe.model")
}
