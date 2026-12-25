import Foundation
import Testing
@testable import LedgeKit

private let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])

private func screen(_ nodes: PageNode..., actions: [PageAction] = []) -> PageScreen {
    PageScreen("list", actions: actions, content: .vstack(spacing: nil, children: nodes))
}

@Test func tilesAndSearchRoundTripAndValidate() throws {
    let pin = PageAction("pin", symbol: "pin", label: "Pin")
    let tiles = [PageTile("a", title: "Figma", image: png, detail: "figma.com, in Design", menu: [pin]),
                 PageTile("b", title: "Swift", symbol: "swift", menu: [pin])]
    let good = screen(.search(PageSearch("find", text: "", placeholder: "Search")), .tiles(id: "marks", columns: 4, tiles: tiles, emptyNote: "Nothing matches"))
    try good.validate()
    #expect(try JSONDecoder().decode(PageScreen.self, from: JSONEncoder().encode(good)) == good)
    #expect(good.content.needsTilesOrSearch && good.content.tiles.map(\.id) == ["a", "b"])
    #expect(!PageNode.panel(.text("x", style: nil)).needsTilesOrSearch)
    try screen(.tiles(id: "marks", columns: 1, tiles: [], emptyNote: nil)).validate()
}

@Test func badTilesAndSearchesAreRefused() {
    func tiles(_ tiles: [PageTile], columns: Int = 4) -> PageNode { .tiles(id: "marks", columns: columns, tiles: tiles, emptyNote: nil) }
    let ok = PageTile("a", title: "A")
    let bad: [PageScreen] = [
        screen(tiles([ok, ok])),
        screen(tiles([ok], columns: 0)),
        screen(tiles([PageTile("a", title: "")])),
        screen(tiles([PageTile("a", title: "A", image: Data("GIF89a".utf8))])),
        screen(tiles([PageTile("a", title: "A", image: png + Data(count: Surface.maximumTileImageBytes))])),
        screen(tiles((0...Surface.maximumTiles).map { PageTile("\($0)", title: "A") })),
        screen(tiles([PageTile("a", title: "A", menu: (0...Surface.maximumTileMenu).map { PageAction("\($0)", symbol: "", label: "A") })])),
        // A menu item can't share its id with a header button: both would send the same event.
        screen(tiles([PageTile("a", title: "A", menu: [PageAction("add", symbol: "", label: "Add")])]), actions: [PageAction("add", symbol: "plus", label: "Add")]),
        screen(.search(PageSearch("find", text: "", placeholder: "")), .search(PageSearch("find2", text: "", placeholder: ""))),
        screen(.search(PageSearch("marks", text: "", placeholder: "")), tiles([ok])),
    ]
    for screen in bad { #expect(throws: SurfaceValidationError.self) { try screen.validate() } }
}

@Test func aFullPageOfTilesFitsInOneMessage() throws {
    let picture = png + Data(count: Surface.maximumTileImageBytes - png.count)
    let tiles = (0..<Surface.maximumTiles).map { PageTile("\($0)", title: "A site with a long name", image: picture, detail: "example.com, in Work") }
    let page = NotchPage(title: "Bookmarks", symbol: "bookmark", screen: screen(.tiles(id: "marks", columns: 4, tiles: tiles, emptyNote: nil)))
    try page.validate()
    _ = try SessionMessage.update(topic: Surface.notchPageTopic, payload: JSONValue(encoding: page)).encodedLine()
}

private actor Dropped {
    var all: [SharedLinks] = []
    func add(_ links: SharedLinks) { all.append(links) }
}

@Test func onlyWebLinksReachTheAddOn() async throws {
    let dropped = Dropped()
    var handlers = AddOnHandlers()
    handlers.onLinks = { await dropped.add($0) }
    let good = SharedLinks([SharedLink(url: URL(string: "https://swift.org/?a=1")!, title: "Swift")])
    let bad = SharedLinks([SharedLink(url: URL(string: "file:///etc/passwd")!)])
    #expect(throws: SurfaceValidationError.self) { try bad.validate() }
    #expect(throws: SurfaceValidationError.self) { try SharedLinks([]).validate() }
    #expect(AddOnCapability.known.contains(Surface.sharedLinksCapability))
    let input = AsyncThrowingStream<Data, Error> { continuation in
        for message: SessionMessage in [
            .hello(protocolVersion: 2, apiLevel: SessionProtocol.apiLevel, addOnID: "bookmarks", generation: 1),
            .request(id: 1, method: SessionProtocol.Method.activate, params: .null),
            .request(id: 2, method: Surface.linksMethod, params: try! JSONValue(encoding: good)),
            .request(id: 3, method: Surface.linksMethod, params: try! JSONValue(encoding: bad)),
        ] { continuation.yield(try! JSONEncoder().encode(message)) }
        continuation.finish()
    }
    #expect(await AddOnSession.run(id: "bookmarks", handlers: handlers, input: input) { _ in } == 0)
    #expect(await dropped.all == [good])
}
