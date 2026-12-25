import Foundation
import Testing
@testable import LedgeKit

@Test func selectionActionsRoundTripAndKeepTheButtonOrder() throws {
    #expect(AddOnCapability.known.contains(SelectionActions.capability))
    try SelectionActions().validate()
    let options = SelectionActions(buttons: [.rewrite, .search, .copy], searchEngine: .duckDuckGo)
    try options.validate()
    let decoded = try JSONDecoder().decode(SelectionActions.self, from: JSONEncoder().encode(options))
    #expect(decoded == options && decoded.buttons == [.rewrite, .search, .copy])
}

@Test func selectionActionsRejectEmptyRepeatedAndUnknownChoices() {
    #expect(throws: SurfaceValidationError.self) { try SelectionActions(buttons: []).validate() }
    #expect(throws: SurfaceValidationError.self) { try SelectionActions(buttons: [.copy, .copy]).validate() }
    for json in [#"{"buttons":["paste"],"searchEngine":"google"}"#, #"{"buttons":["copy"],"searchEngine":"https://example.com"}"#] {
        #expect(throws: (any Error).self) { try JSONDecoder().decode(SelectionActions.self, from: Data(json.utf8)) }
    }
}
