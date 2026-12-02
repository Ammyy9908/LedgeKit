import Foundation
import Testing
@testable import LedgeKit

@Test func windowPreviewsDefaultToEverythingOnAndRoundTrip() throws {
    let options = WindowPreviews()
    #expect(options.dockPreviews && options.switcher && options.showsTitles)
    #expect(options.shortcut == .optionTab && options.size == .medium)
    let changed = WindowPreviews(dockPreviews: false, shortcut: .controlOptionTab, size: .large, showsTitles: false)
    #expect(try JSONDecoder().decode(WindowPreviews.self, from: JSONEncoder().encode(changed)) == changed)
}

@Test func windowPreviewsRejectAnUnknownShortcut() {
    let json = Data(#"{"dockPreviews":true,"switcher":true,"shortcut":"commandTab","size":"medium","showsTitles":true}"#.utf8)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(WindowPreviews.self, from: json) }
}
