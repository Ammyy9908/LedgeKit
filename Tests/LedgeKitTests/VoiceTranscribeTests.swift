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
