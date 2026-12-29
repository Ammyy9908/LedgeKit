import Foundation

/// What an add-on does in a session: its lifecycle hooks and one handler per request method.
///
/// ```swift
/// var handlers = AddOnHandlers()
/// handlers.on("banner") { (request: NotificationBannerRequest) in
///     NotificationBannerResponse(request: request)
/// }
/// exit(await AddOnSession.run(id: "notifications", handlers: handlers))
/// ```
public struct AddOnHandlers: Sendable {
    /// Runs once, after the handshake and before any other request. Start timers and observers here.
    /// Throwing ends the session and Ledge shows the add-on as failed.
    public var activate: @Sendable () async throws -> Void = {}
    /// Runs once, when the user turns the add-on off or Ledge quits. Stop everything `activate` started.
    public var deactivate: @Sendable () async -> Void = {}
    /// Return `false` to refuse a removal that would lose something, such as a transfer in flight.
    public var prepareForRemoval: @Sendable () async -> Bool = { true }
    /// The user acted on a control in one of the add-on's surfaces. Events arrive in order, one at a time.
    public var onEvent: @Sendable (SurfaceEvent) async -> Void = { _ in }
    /// One of the add-on's live activities moved: to the centre, a side pill, waiting, turned off, or down.
    /// Runs in order with events.
    public var onActivityPlacement: @Sendable (ActivityPlacementChange) async -> Void = { _ in }
    /// Ledge's environment changed: light or dark, the accent colour, a screen with a notch. The same value
    /// `LedgeHost.environment()` returns. Runs in order with events.
    public var onEnvironmentChange: @Sendable (HostEnvironment) async -> Void = { _ in }
    /// Which of the add-on's surfaces are on screen changed: its notch page opened, the Widgets page closed, and so
    /// on. Refresh what's seen while it's seen, and stop when nothing is. Runs in order with events. Needs 0.13.0.
    public var onVisibilityChange: @Sendable (SurfaceVisibility) async -> Void = { _ in }
    /// Ledge asks a player action's state for a song, or the user pressed it. Return the state after it, or nil
    /// when it isn't known. Requests run side by side, like other methods. Throw `AddOnError` to say why it failed.
    public var onPlayerAction: @Sendable (PlayerActionRequest) async throws -> Bool? = { _ in nil }
    /// An AI app the person allowed runs one of the add-on's tools (LedgeKit 0.16.0). Ledge has already checked the
    /// arguments against the tool's. Throw `AddOnError` with a sentence the AI app can act on to refuse.
    public var onTool: @Sendable (ToolCall) async throws -> ToolResult = { call in throw AddOnError("This add-on has no tool named \(call.tool).") }
    /// Ledge opened the player menu from `show(player:)`, or the user picked one of its items.
    public var onPlayerMenu: @Sendable (PlayerMenuRequest) async throws -> [PlayerMenu.Item] = { _ in [] }
    /// Ledge wants Playing Next, or the user picked a song to play next.
    public var onPlayerQueue: @Sendable (PlayerQueueRequest) async throws -> [PlayerQueueEntry] = { _ in
        throw AddOnError("This add-on doesn't provide Playing Next.")
    }

    /// What the person typed or pasted in the add-on's terminal, in order (LedgeKit 0.18.0). Write it to the
    /// program as is. It's theirs: never log it, store it or send it anywhere else.
    public var onTerminalInput: @Sendable (Data) async -> Void = { _ in }
    /// The terminal's size in characters, first when its page first shows and again whenever it changes. Start the
    /// program on the first one, so it starts at the right size. Runs in order with input.
    public var onTerminalResize: @Sendable (TerminalSize) async -> Void = { _ in }

    /// The person picked one of the picker's items (LedgeKit 0.19.0). Ledge has already put its text in, or copied
    /// it. Keep Recents here, and send the picker again. Runs in order with events.
    public var onPicked: @Sendable (PickedItem) async -> Void = { _ in }

    /// The person shared files with the add-on (LedgeKit 0.20.0): chose one of its `ShareTarget` destinations on a
    /// shelf item, or dropped files on a list row with `acceptsFiles`. Read the files now; they stay the person's.
    /// Runs in order with events.
    public var onShare: @Sendable (SharedFiles) async -> Void = { _ in }

    /// The person dropped web links on the notch for the add-on (LedgeKit 0.38.0). Ledge opens the add-on's notch page
    /// next, so show what happened there. Needs `shared-links`. Runs in order with events.
    public var onLinks: @Sendable (SharedLinks) async -> Void = { _ in }

    /// A key went down or came back up, in any app, after `LedgeHost.watchKeyPresses(true)` (LedgeKit 0.39.0). Only
    /// its kind arrives, never the letter. Needs `key-presses`. Runs in order with events, so return quickly.
    public var onKeyPress: @Sendable (KeyPress) async -> Void = { _ in }
    /// How reading started with `LedgeHost.speak` is going (LedgeKit 0.40.0). Needs `speech`. Runs in order with
    /// events, so return quickly.
    public var onSpeech: @Sendable (Speech.Event) async -> Void = { _ in }
    /// Captions started with `LedgeHost.startCaptions` came on, stopped or hit a problem (LedgeKit 0.41.0). Needs
    /// `captions`. Runs in order with events, so return quickly.
    public var onCaptions: @Sendable (Captions.Status) async -> Void = { _ in }

    var methods: [String: @Sendable (JSONValue) async throws -> JSONValue] = [:]

    public init() {}

    /// The handler for a request method: the player action handler for Ledge's player requests, else the add-on's own.
    func handler(for method: String) -> (@Sendable (JSONValue) async throws -> JSONValue)? {
        switch method {
        case Surface.playerActionMethod:
            let onPlayerAction = self.onPlayerAction
            return { params in
                guard let state = try await onPlayerAction(try params.decode(PlayerActionRequest.self)) else { return .null }
                return .bool(state)
            }
        case Surface.toolMethod:
            let onTool = self.onTool
            return { params in try JSONValue(encoding: try await onTool(try params.decode(ToolCall.self))) }
        case Surface.playerMenuMethod:
            let onPlayerMenu = self.onPlayerMenu
            return { params in try JSONValue(encoding: try await onPlayerMenu(try params.decode(PlayerMenuRequest.self))) }
        case Surface.playerQueueMethod:
            let onPlayerQueue = self.onPlayerQueue
            return { params in try JSONValue(encoding: try await onPlayerQueue(try params.decode(PlayerQueueRequest.self))) }
        default:
            return methods[method]
        }
    }

    /// Handles one request method with your own `Codable` types. Methods starting `ledge.` are reserved.
    public mutating func on<Request: Decodable & Sendable, Response: Encodable & Sendable>(
        _ method: String, _ handler: @escaping @Sendable (Request) async throws -> Response
    ) {
        precondition(!method.hasPrefix("ledge."), "Methods starting ledge. are reserved for Ledge.")
        methods[method] = { params in try JSONValue(encoding: try await handler(try params.decode(Request.self))) }
    }
}

/// An error whose message is safe to show to the user. Any other error a handler throws reaches Ledge as a
/// generic failure, because error text can carry credentials or a provider's response body.
public struct AddOnError: Error, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
}

/// The add-on's side of a protocol-2 session. See `SessionProtocol` for the exchange.
public enum AddOnSession {
    /// Exit status for a session that ended because Ledge broke the protocol, or sent another add-on's id.
    public static let protocolFailure: Int32 = 65

    /// Runs the session on stdin and stdout until Ledge closes stdin, and returns the exit status for `exit`.
    public static func run(id: String, handlers: AddOnHandlers) async -> Int32 {
        let output = StandardOutput()
        current = output
        return await run(id: id, handlers: handlers, input: standardInputLines(), write: { await output.write($0) })
    }

    /// Writes a line to Ledge's log, tagged with the add-on's id. Never log credentials or what the user typed.
    public static func log(_ message: String, level: SessionMessage.LogLevel = .info) {
        guard let current else { return }
        Task { await current.send(.log(level: level, message: String(message.prefix(4096)))) }
    }

    /// Shows the add-on's settings page, replacing the last one sent. Needs `"settings-page"` in `surfaces`.
    public static func show(_ page: SettingsPage) {
        guard let payload = try? JSONValue(encoding: page) else { return }
        update(topic: Surface.settingsTopic, payload: payload)
    }

    /// Shows the add-on's widgets, replacing the last ones sent. Needs `"widget"` in `surfaces`.
    public static func show(widgets: [Widget]) {
        guard let payload = try? JSONValue(encoding: widgets) else { return }
        update(topic: Surface.widgetsTopic, payload: payload)
    }

    /// Shows the add-on's buttons in Ledge's players. The manifest must declare `player-action`.
    public static func show(playerActions: [PlayerAction]) {
        guard let payload = try? JSONValue(encoding: playerActions) else { return }
        update(topic: Surface.playerActionsTopic, payload: payload)
    }

    /// Shows the add-on's pill on the lock screen, or takes it down with nil. Declare `lock-screen-row` in the manifest.
    public static func show(lockScreenRow: LockScreenRow?) {
        guard let payload = try? JSONValue(encoding: lockScreenRow) else { return }
        update(topic: Surface.lockScreenRowTopic, payload: payload)
    }

    /// Shows the add-on's rows in the menu bar panel, replacing the last set. Declare `menu-bar-tile` in the manifest.
    public static func show(menuBarTiles: [MenuBarTile]) {
        guard let payload = try? JSONValue(encoding: menuBarTiles) else { return }
        update(topic: Surface.menuBarTilesTopic, payload: payload)
    }

    /// Offers the add-on's tools to AI apps the person allows, replacing the last list; an empty list offers none.
    /// Needs 0.16.0 and `"ai-tool"` in the manifest's surfaces.
    public static func show(tools: [AddOnTool]) {
        guard let payload = try? JSONValue(encoding: tools) else { return }
        update(topic: Surface.aiToolsTopic, payload: payload)
    }

    /// Shows the add-on's live activities beside the notch, replacing the last set; an empty list takes them all down.
    /// Declare `activity` in the manifest's surfaces.
    public static func show(activities: [LiveActivity]) {
        guard let payload = try? JSONValue(encoding: activities) else { return }
        update(topic: Surface.activitiesTopic, payload: payload)
    }

    /// Shows the add-on's page in the open notch, or takes it down with nil. Each send replaces the screen; see
    /// `PageScreen` for moving between screens. Declare `notch-page` in the manifest. Needs LedgeKit 0.12.0.
    public static func show(notchPage: NotchPage?) {
        guard let payload = try? JSONValue(encoding: notchPage) else { return }
        update(topic: Surface.notchPageTopic, payload: payload)
    }

    /// Shows the add-on's player menu and Playing Next, or removes them with nil. Declare `player` in the manifest.
    public static func show(player: PlayerExtension?) {
        guard let payload = try? JSONValue(encoding: player) else { return }
        update(topic: Surface.playerTopic, payload: payload)
    }

    /// Shows the add-on's picker's items, replacing the last ones; nil takes the picker away. Declare `picker` in the
    /// manifest. Needs 0.19.0.
    /// Lists the add-on's destinations in the shelf's share menu (LedgeKit 0.20.0); nil takes them away. Needs the
    /// `share-target` surface and the `shared-files` capability.
    public static func show(shareTarget: ShareTarget?) {
        guard let payload = try? JSONValue(encoding: shareTarget) else { return }
        update(topic: Surface.shareTargetTopic, payload: payload)
    }

    /// Offers the add-on's actions on keyboard shortcuts, replacing the last ones; an empty list takes them away.
    /// Declare `shortcut` in the manifest. The person picks the keys in Settings. Needs 0.22.0.
    public static func show(shortcuts: [AddOnShortcut]) {
        guard let payload = try? JSONValue(encoding: shortcuts) else { return }
        update(topic: Surface.shortcutsTopic, payload: payload)
    }

    public static func show(picker: Picker?) {
        guard let payload = try? JSONValue(encoding: picker) else { return }
        update(topic: Surface.pickerTopic, payload: payload)
    }

    /// Sends what the terminal's program wrote, in the order sent: Ledge draws it on the terminal page. Larger writes
    /// are split. Declare `terminal` in the manifest. Needs 0.18.0.
    public static func terminal(output: Data) {
        guard let outbox = currentOutbox() else { return }
        send(terminalOutput: output, to: outbox)
    }

    /// The ordered queue of the session this runs in: the task's own session's, or else the process's.
    static func currentOutbox() -> AsyncStream<SessionMessage>.Continuation? {
        sessionOutbox ?? outboxLock.withLock { orderedOutbox }
    }

    static func send(terminalOutput output: Data, to outbox: AsyncStream<SessionMessage>.Continuation) {
        guard !output.isEmpty else { return }
        var start = output.startIndex
        while start < output.endIndex {
            let end = output.index(start, offsetBy: Surface.maximumTerminalChunk, limitedBy: output.endIndex) ?? output.endIndex
            if let payload = try? JSONValue(encoding: TerminalOutput(output[start..<end])) {
                outbox.yield(.update(topic: Surface.terminalOutputTopic, payload: payload))
            }
            start = end
        }
    }

    /// Shows the terminal's folder and whether its program is running, in order with its output. Needs 0.18.0.
    public static func show(terminal: TerminalState) {
        guard let outbox = currentOutbox() else { return }
        send(terminalState: terminal, to: outbox)
    }

    static func send(terminalState: TerminalState, to outbox: AsyncStream<SessionMessage>.Continuation) {
        guard let payload = try? JSONValue(encoding: terminalState) else { return }
        outbox.yield(.update(topic: Surface.terminalStateTopic, payload: payload))
    }

    /// Sends state for a surface or service by topic. `show(_:)` and `show(widgets:)` cover the surfaces.
    public static func update(topic: String, payload: JSONValue) {
        guard let current else { return }
        Task { await current.send(.update(topic: topic, payload: payload)) }
    }

    nonisolated(unsafe) private static var current: StandardOutput?
    /// Messages that must reach Ledge in the order they're sent, like a terminal's output. `update` starts a task
    /// per message, which can overtake one another; this goes through one queue.
    nonisolated(unsafe) private static var orderedOutbox: AsyncStream<SessionMessage>.Continuation?
    nonisolated(unsafe) private static var orderedOutboxOwner: UUID?
    private static let outboxLock = NSLock()
    /// The ordered queue of the session a handler runs in, for code that captures it and sends from elsewhere.
    @TaskLocal static var sessionOutbox: AsyncStream<SessionMessage>.Continuation?

    /// The session loop, with its input and output passed in so it can be tested without a process.
    public static func run(
        id: String, handlers: AddOnHandlers,
        input: AsyncThrowingStream<Data, Error>, write: @escaping @Sendable (Data) async -> Void
    ) async -> Int32 {
        let calls = HostCalls(writer: write)
        let (ordered, outbox) = AsyncStream<SessionMessage>.makeStream()
        let owner = UUID()
        outboxLock.withLock {
            orderedOutbox = outbox
            orderedOutboxOwner = owner
        }
        let sender = Task {
            for await message in ordered {
                if let line = try? message.encodedLine() { await write(line) }
            }
        }
        let status = await HostCalls.$current.withValue(calls) {
            await $sessionOutbox.withValue(outbox) {
                await loop(id: id, handlers: handlers, input: input, write: write, calls: calls)
            }
        }
        // Only this session's queue: an add-on runs one session, but tests run several side by side.
        outboxLock.withLock {
            if orderedOutboxOwner == owner {
                orderedOutbox = nil
                orderedOutboxOwner = nil
            }
        }
        outbox.finish()
        await sender.value
        await calls.endSession()
        return status
    }

    private static func loop(
        id: String, handlers: AddOnHandlers, input: AsyncThrowingStream<Data, Error>,
        write: @escaping @Sendable (Data) async -> Void, calls: HostCalls
    ) async -> Int32 {
        func send(_ message: SessionMessage) async {
            if let line = try? message.encodedLine() { await write(line) }
        }
        // Calls the add-on makes to Ledge (LedgeHost) go out on the same output. Ledge's answers to them are taken
        // off the input as they arrive, so a handler waiting on one (in activate, say) never blocks the loop that
        // reads it.
        let (messages, forward) = AsyncThrowingStream<Data, Error>.makeStream()
        let pump = Task {
            do {
                for try await line in input {
                    if case let .response(id, result, error)? = try? JSONDecoder().decode(SessionMessage.self, from: line) {
                        await calls.resolve(id, result: result, error: error)
                    } else {
                        forward.yield(line)
                    }
                }
                forward.finish()
            } catch {
                forward.finish(throwing: error)
            }
        }
        defer { pump.cancel() }
        var greeted = false
        var active = false
        var running: [Task<Void, Never>] = []
        defer { running.forEach { $0.cancel() } }
        do {
            for try await line in messages {
                guard let message = try? JSONDecoder().decode(SessionMessage.self, from: line) else {
                    await send(.log(level: .error, message: "Ledge sent a message this add-on can't read; ending the session."))
                    return protocolFailure
                }
                if !greeted {
                    guard case let .hello(version, _, addOnID, _) = message, version == SessionProtocol.version, addOnID == id else {
                        return protocolFailure
                    }
                    greeted = true
                    await send(.ready(protocolVersion: SessionProtocol.version, apiLevel: SessionProtocol.apiLevel, addOnID: id))
                    continue
                }
                guard case let .request(requestID, method, params) = message else { continue }
                switch method {
                // Lifecycle requests run in order, before anything sent after them.
                case SessionProtocol.Method.activate:
                    do {
                        try await handlers.activate()
                        active = true
                        await send(.response(id: requestID, result: .bool(true), error: nil))
                    } catch {
                        await send(.response(id: requestID, result: nil, error: safeMessage(for: error)))
                        return 1
                    }
                case SessionProtocol.Method.deactivate:
                    if active { await handlers.deactivate(); active = false }
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case SessionProtocol.Method.prepareForRemoval:
                    await send(.response(id: requestID, result: .bool(await handlers.prepareForRemoval()), error: nil))
                case Surface.activityPlacementMethod:
                    guard active, let change = try? params.decode(ActivityPlacementChange.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the placement."))
                        continue
                    }
                    await handlers.onActivityPlacement(change)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case SessionProtocol.Method.environmentChanged:
                    guard active, let environment = try? params.decode(HostEnvironment.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the environment."))
                        continue
                    }
                    await handlers.onEnvironmentChange(environment)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case SessionProtocol.Method.visibilityChanged:
                    guard active, let visibility = try? params.decode(SurfaceVisibility.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the visibility."))
                        continue
                    }
                    await handlers.onVisibilityChange(visibility)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                // A terminal's input and size run in order, as typed, before anything sent after them.
                case Surface.terminalInputMethod:
                    guard active, let input = try? params.decode(TerminalOutput.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the input."))
                        continue
                    }
                    await handlers.onTerminalInput(input.data)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.sharedMethod:
                    guard active, let shared = try? params.decode(SharedFiles.self), (try? shared.validate()) != nil else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the shared files."))
                        continue
                    }
                    await handlers.onShare(shared)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.linksMethod:
                    guard active, let shared = try? params.decode(SharedLinks.self), (try? shared.validate()) != nil else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the links."))
                        continue
                    }
                    await handlers.onLinks(shared)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.keyPressMethod:
                    guard active, let press = try? params.decode(KeyPress.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the key press."))
                        continue
                    }
                    await handlers.onKeyPress(press)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.speechMethod:
                    guard active, let event = try? params.decode(Speech.Event.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read how the speech is going."))
                        continue
                    }
                    await handlers.onSpeech(event)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.captionsMethod:
                    guard active, let status = try? params.decode(Captions.Status.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read how the captions are going."))
                        continue
                    }
                    await handlers.onCaptions(status)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.pickedMethod:
                    guard active, let picked = try? params.decode(PickedItem.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read what was picked."))
                        continue
                    }
                    await handlers.onPicked(picked)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.terminalResizeMethod:
                    guard active, let size = try? params.decode(TerminalSize.self), (try? size.validate()) != nil else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the size."))
                        continue
                    }
                    await handlers.onTerminalResize(size)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                case Surface.eventMethod:
                    // Events run in order, before anything sent after them.
                    guard active, let event = try? params.decode(SurfaceEvent.self) else {
                        await send(.response(id: requestID, result: nil, error: "The add-on couldn't read the event."))
                        continue
                    }
                    await handlers.onEvent(event)
                    await send(.response(id: requestID, result: .bool(true), error: nil))
                default:
                    guard active, let handler = handlers.handler(for: method) else {
                        await send(.response(id: requestID, result: nil,
                                             error: active ? "This add-on doesn't handle \(method)." : "The add-on isn't active."))
                        continue
                    }
                    // Requests run side by side; each answers with its own id when it finishes.
                    running.removeAll { $0.isCancelled }
                    running.append(Task {
                        do {
                            let result = try await handler(params)
                            await send(.response(id: requestID, result: result, error: nil))
                        } catch {
                            await send(.response(id: requestID, result: nil, error: safeMessage(for: error)))
                        }
                    })
                }
            }
        } catch {
            if active { await handlers.deactivate() }
            return protocolFailure
        }
        // Ledge closed stdin: the session is over.
        if active { await handlers.deactivate() }
        return 0
    }

    private static func safeMessage(for error: Error) -> String {
        (error as? AddOnError)?.message ?? "Add-on could not complete the request."
    }

    /// Lines from stdin, read on a thread of their own so a blocked read never holds up the session's tasks.
    private static func standardInputLines() -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let thread = Thread {
                var reader = SessionFrameReader()
                while true {
                    let chunk = FileHandle.standardInput.availableData
                    if chunk.isEmpty { continuation.finish(); return }
                    do {
                        for line in try reader.feed(chunk) { continuation.yield(line) }
                    } catch {
                        continuation.finish(throwing: error)
                        return
                    }
                }
            }
            thread.start()
        }
    }
}

/// Serialises writes to stdout, so two responses finishing together never interleave on one line.
private actor StandardOutput {
    func write(_ data: Data) {
        try? FileHandle.standardOutput.write(contentsOf: data)
    }

    func send(_ message: SessionMessage) {
        if let line = try? message.encodedLine() { write(line) }
    }
}
