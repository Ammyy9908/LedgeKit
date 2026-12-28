import Foundation
import Testing
@testable import LedgeKit

private actor Heard {
    var all: [Speech.Event] = []
    func add(_ event: Speech.Event) { all.append(event) }
}

@Test func speechRefusesWhatLedgeCouldNotRead() throws {
    #expect(AddOnCapability.known.contains(Speech.capability))
    let good = Speech(id: "a", sentences: ["One.", "Two."], start: 1, voice: "v", speed: 1.5)
    try good.validate()
    #expect(try JSONDecoder().decode(Speech.self, from: JSONEncoder().encode(good)) == good)
    let bad = [
        Speech(id: "", sentences: ["One."]),
        Speech(id: "a", sentences: []),
        Speech(id: "a", sentences: ["One."], start: 1),
        Speech(id: "a", sentences: ["One."], start: -1),
        Speech(id: "a", sentences: ["One.", " \n"]),
        Speech(id: "a", sentences: [String(repeating: "a", count: Speech.maximumSentenceLength + 1)]),
        Speech(id: "a", sentences: ["One."], speed: 0.4),
        Speech(id: "a", sentences: ["One."], speed: .nan),
        // Few enough sentences, but too many bytes for a message.
        Speech(id: "a", sentences: Array(repeating: String(repeating: "न", count: 1_000), count: 240)),
    ]
    for speech in bad { #expect(throws: SurfaceValidationError.self) { try speech.validate() } }
}

@Test func aSpeechAtItsLimitFitsInOneMessage() throws {
    // Quotes and backslashes double when encoded, the worst an ordinary text can do.
    let sentences = Array(repeating: String(repeating: "a", count: 996) + "\"\\\"\\", count: 700)
    let speech = Speech(id: "a", sentences: sentences)
    try speech.validate()
    let line = try SessionMessage.request(id: 1, method: LedgeHost.Method.speak, params: .object(["speech": JSONValue(encoding: speech)])).encodedLine()
    #expect(line.count < SessionProtocol.maximumMessageBytes)
}

@Test func speechCommandsSurviveTheTrip() throws {
    for command in [Speech.Command.pause, .resume, .stop, .jump(12), .speed(1.25)] {
        #expect(try JSONValue(encoding: command).decode(Speech.Command.self) == command)
    }
}

@Test func speechEventsArriveInOrder() async throws {
    let heard = Heard()
    var handlers = AddOnHandlers()
    handlers.onSpeech = { await heard.add($0) }
    let events = [Speech.Event(id: "a", state: .speaking, sentence: 0), .init(id: "a", state: .speaking, sentence: 1),
                  .init(id: "a", state: .failed, sentence: 1, problem: "No voice.")]
    let input = AsyncThrowingStream<Data, Error> { continuation in
        var messages: [SessionMessage] = [
            .hello(protocolVersion: 2, apiLevel: SessionProtocol.apiLevel, addOnID: "read-aloud", generation: 1),
            .request(id: 1, method: SessionProtocol.Method.activate, params: .null),
            .request(id: 2, method: Surface.speechMethod, params: .object(["state": .string("singing")])),
        ]
        messages += events.enumerated().map { .request(id: 3 + $0.offset, method: Surface.speechMethod, params: try! JSONValue(encoding: $0.element)) }
        for message in messages { continuation.yield(try! JSONEncoder().encode(message)) }
        continuation.finish()
    }
    #expect(await AddOnSession.run(id: "read-aloud", handlers: handlers, input: input) { _ in } == 0)
    #expect(await heard.all == events)
}
