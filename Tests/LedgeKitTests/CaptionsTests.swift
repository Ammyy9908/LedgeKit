import Foundation
import Testing
@testable import LedgeKit

private actor Heard {
    var all: [Captions.Status] = []
    func add(_ status: Captions.Status) { all.append(status) }
}

@Test func captionsRefuseWhatIsNotALanguage() throws {
    #expect(AddOnCapability.known.contains(Captions.capability))
    let good = Captions(language: "de-DE", translateTo: "en", showsOriginal: true, textSize: .large)
    try good.validate()
    try Captions().validate()
    #expect(try JSONDecoder().decode(Captions.self, from: JSONEncoder().encode(good)) == good)
    for bad in [Captions(language: ""), Captions(language: "../x"), Captions(translateTo: "e"), Captions(translateTo: String(repeating: "a", count: 36))] {
        #expect(throws: SurfaceValidationError.self) { try bad.validate() }
    }
}

@Test func captionsStatusArrivesInOrder() async throws {
    let heard = Heard()
    var handlers = AddOnHandlers()
    handlers.onCaptions = { await heard.add($0) }
    let statuses = [Captions.Status(state: .starting), .init(state: .on, languages: [.init(id: "en-US", isInstalled: true)], translations: ["de"]),
                    .init(state: .off, problem: "No sound.")]
    let input = AsyncThrowingStream<Data, Error> { continuation in
        var messages: [SessionMessage] = [
            .hello(protocolVersion: 2, apiLevel: SessionProtocol.apiLevel, addOnID: "captions", generation: 1),
            .request(id: 1, method: SessionProtocol.Method.activate, params: .null),
            .request(id: 2, method: Surface.captionsMethod, params: .object(["state": .string("loud")])),
        ]
        messages += statuses.enumerated().map { .request(id: 3 + $0.offset, method: Surface.captionsMethod, params: try! JSONValue(encoding: $0.element)) }
        for message in messages { continuation.yield(try! JSONEncoder().encode(message)) }
        continuation.finish()
    }
    #expect(await AddOnSession.run(id: "captions", handlers: handlers, input: input) { _ in } == 0)
    #expect(await heard.all == statuses)
}
