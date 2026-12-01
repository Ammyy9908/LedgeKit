import Foundation
import Testing
@testable import LedgeKit

@Test func lidFoldOptionsRoundTripAndDefaultToFollowingTheLid() throws {
    let options = LidFold()
    #expect(options.followsLid)
    #expect(options.tempo == .duo)
    let brisk = LidFold(followsLid: false, tempo: .brisk)
    #expect(try JSONDecoder().decode(LidFold.self, from: JSONEncoder().encode(brisk)) == brisk)
}

@Test func lidFoldRejectsAnUnknownTempo() {
    let json = Data(#"{"followsLid":true,"tempo":"slow"}"#.utf8)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(LidFold.self, from: json) }
}
