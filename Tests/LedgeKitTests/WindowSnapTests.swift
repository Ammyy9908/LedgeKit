import Foundation
import Testing
@testable import LedgeKit

@Test func windowSnapDefaultsToShortcutsAndDraggingWithControlOption() throws {
    let options = WindowSnap()
    #expect(options.shortcuts && options.dragAnywhere && !options.titleBarSnap)
    #expect(options.shortcutKeys == .controlOption && options.dragKeys == .controlOption && options.gap == 0)
    try options.validate()
    let changed = WindowSnap(shortcutKeys: .controlOptionCommand, titleBarSnap: true, gap: 12, reserved: .init(bottom: 60))
    #expect(try JSONDecoder().decode(WindowSnap.self, from: JSONEncoder().encode(changed)) == changed)
}

@Test func windowSnapRejectsOutOfRangeGapsAndEdges() {
    #expect(throws: SurfaceValidationError.self) { try WindowSnap(gap: 41).validate() }
    #expect(throws: SurfaceValidationError.self) { try WindowSnap(gap: -1).validate() }
    #expect(throws: SurfaceValidationError.self) { try WindowSnap(reserved: .init(left: 401)).validate() }
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(WindowSnap.Keys.self, from: Data(#""commandShift""#.utf8))
    }
}
