import Foundation
import Testing
@testable import LedgeKit

private actor Heard {
    var all: [KeyPress] = []
    func add(_ press: KeyPress) { all.append(press) }
}

@Test func aPreviewButtonBelongsToAPicker() throws {
    let picker = SettingsRow.picker("sound", "Sound", options: [.init("a", "A")], selected: "a", preview: true)
    try SettingsPage([SettingsSection("s", rows: [picker])]).validate()
    #expect(try JSONDecoder().decode(SettingsRow.self, from: JSONEncoder().encode(picker)) == picker)
    // One without it is sent as before, so older Ledges and add-ons see no change.
    #expect(SettingsRow.toggle("t", "T", isOn: true).preview == nil)
    let toggle = SettingsRow("t", title: "T", control: .toggle(isOn: true), preview: true)
    #expect(throws: SurfaceValidationError.self) { try SettingsPage([SettingsSection("s", rows: [toggle])]).validate() }
}

@Test func aPageHoldsItemsAndNotAnotherPage() throws {
    let play = SettingsRow.ItemButton("play", "Play", symbol: "play.fill")
    let item = SettingsRow.item("alpaca", "Alpaca", image: Data([1]), buttons: [play, .init("use", "Use")])
    let row = SettingsRow.page("sounds", "Sounds", sections: [SettingsSection("list", rows: [item])])
    let page = SettingsPage([SettingsSection("s", rows: [row])])
    try page.validate()
    #expect(try JSONDecoder().decode(SettingsPage.self, from: JSONEncoder().encode(page)) == page)
    func refused(_ rows: [SettingsRow]) { #expect(throws: SurfaceValidationError.self) { try SettingsPage([SettingsSection("s", rows: rows)]).validate() } }
    refused([.page("outer", "Outer", sections: [SettingsSection("in", rows: [row])])])
    refused([row, item])  // The same id on the page and behind it.
    refused([.item("a", "A", buttons: [play, play])])
    refused([.item("a", "A", image: Data(count: Surface.maximumTileImageBytes + 1), buttons: [])])
    refused([SettingsRow("t", title: "T", control: .toggle(isOn: true), image: Data([1]))])
}

@Test func keyPressesArriveInOrderAndCarryOnlyTheirKind() async throws {
    #expect(AddOnCapability.known.contains(KeyPress.capability))
    // What crosses to the add-on: a kind and a direction, nothing that could name a letter.
    #expect(try JSONValue(encoding: KeyPress(.other, isDown: true)) == .object(["key": .string("other"), "isDown": .bool(true)]))
    let heard = Heard()
    var handlers = AddOnHandlers()
    handlers.onKeyPress = { await heard.add($0) }
    let presses = [KeyPress(.other, isDown: true), KeyPress(.space, isDown: true), KeyPress(.other, isDown: false), KeyPress(.space, isDown: false)]
    let input = AsyncThrowingStream<Data, Error> { continuation in
        var messages: [SessionMessage] = [
            .hello(protocolVersion: 2, apiLevel: SessionProtocol.apiLevel, addOnID: "clack", generation: 1),
            .request(id: 1, method: SessionProtocol.Method.activate, params: .null),
            .request(id: 2, method: Surface.keyPressMethod, params: .object(["key": .string("a"), "isDown": .bool(true)])),
        ]
        messages += presses.enumerated().map { .request(id: 3 + $0.offset, method: Surface.keyPressMethod, params: try! JSONValue(encoding: $0.element)) }
        for message in messages { continuation.yield(try! JSONEncoder().encode(message)) }
        continuation.finish()
    }
    #expect(await AddOnSession.run(id: "clack", handlers: handlers, input: input) { _ in } == 0)
    #expect(await heard.all == presses)
}
