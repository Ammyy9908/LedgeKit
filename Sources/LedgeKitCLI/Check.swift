import Foundation
import LedgeKit
import LedgeKitHost

// ledgekit check: runs an add-on with no Ledge, the way Ledge would, and says what Ledge would make of it.
//
// It starts the built program with LedgeKitHost's runtime, the one Ledge uses, reads every surface it sends with
// SurfaceUpdate, the reader Ledge uses, and answers its calls to Ledge the way Ledge does, refusing what its
// capabilities don't allow. A script of steps can press its controls, type in its editor and open its surfaces.
// Everything goes into a report: printed for a person, and as JSON with --report for a script or a coding agent.

func check(_ given: [String]) async throws -> Bool {
    var arguments = given
    let scriptPath = option("--script", in: &arguments)
    let reportPath = option("--report", in: &arguments)
    let skipBuild = flag("--no-build", in: &arguments)
    let deny = option("--deny", in: &arguments)
    let path = arguments.first.map { URL(fileURLWithPath: $0).standardizedFileURL } ?? packageFolder([])

    // The package to run: a .ledgeaddon as given, or the folder's, built first.
    var bundle = path
    if path.pathExtension != "ledgeaddon" {
        let manifest = try readManifest(in: path)
        if !skipBuild { try build([path.path]) }
        bundle = path.appendingPathComponent(".build/addons/\(manifest.executable).ledgeaddon")
    }
    let package: AddOnPackage
    do { package = try AddOnPackage(contentsOf: bundle) } catch {
        throw CLIError("Ledge would refuse \(bundle.path): \(describe(error)). Run ledgekit build first, or check addon.json, the program and the icon.")
    }
    let steps = try scriptPath.map(readScript) ?? defaultSteps(for: package.manifest)

    let report = CheckReport(manifest: package.manifest)
    let denied = try deniedCapabilities(deny, manifest: package.manifest, report: report)
    let host = SimulatedHost(manifest: package.manifest, report: report, denied: denied)
    defer { host.cleanUp() }
    let runtime = AddOnRuntime(addOnID: package.manifest.id, executable: package.executableURL,
                               onEvent: { event in report.received(event) },
                               services: { method, params in try host.answer(method, params) })
    print("Checking \(package.manifest.name) \(package.manifest.version)…")
    do {
        try await runtime.start()
        report.started = true
        // A terminal starts at the size Ledge's first sends, as when its page first shows.
        if (package.manifest.surfaces ?? []).contains(Surface.terminal) {
            try await runtime.terminalResize(TerminalSize(columns: 80, rows: 24))
            report.note("terminal: 80 × 24")
        }
        for step in steps { try await play(step, on: runtime, host: host, report: report) }
        try await Task.sleep(nanoseconds: 300_000_000)   // the last updates
    } catch {
        report.problem("It didn't run: \(describe(error))")
    }
    await runtime.stop()
    report.finish()

    report.printSummary()
    if let reportPath {
        let url = URL(fileURLWithPath: reportPath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try report.json().write(to: url)
        print("Report: \(url.path)")
    }
    return report.passed
}

// MARK: Scripts

/// One step of a check. In JSON: {"wait": 1}, {"visible": ["notch-page"]},
/// {"press": "add", "on": "notch-page", "screen": "list", "item": "n1"}, {"edit": "body", "text": "…", "on": "notch-page"},
/// {"end": "body", "text": "…"}, {"toggle": "id", "on": "settings-page", "to": true}, {"pick": "id", "value": "x"},
/// {"change": "id", "value": 0.5}, {"tool": "add_note", "arguments": {"text": "…"}},
/// {"type": "ls\n"} (into the terminal; a newline is Return), {"picked": "heart", "section": "smileys"} (from the picker),
/// {"share": ["/path/a.png"], "destination": "pixel"} (from the shelf's share menu, or dropped on a list row),
/// {"links": ["https://example.com"]} (dropped on the notch), {"key": "space"} (pressed and let go, in any app),
/// {"speech": "speaking", "sentence": 1} (how the text it asked to be read is going), {"captions": "off"} (captions
/// came on, or the person stopped them).
private struct Step: Decodable {
    var share: [String]?
    var links: [URL]?
    var key: KeyPress.Key?
    var captions: Captions.Status.State?
    var speech: Speech.Event.State?
    var sentence: Int?
    var destination: String?
    var wait: Double?
    var type: String?
    var picked: String?
    var section: String?
    var visible: [String]?
    var tool: String?
    var arguments: JSONValue?
    var press, edit, end, toggle, pick, change: String?
    var on: String?
    var screen, item, widget, text: String?
    var to: Bool?
    var value: JSONValue?
}

private func readScript(_ path: String) throws -> [Step] {
    guard let data = FileManager.default.contents(atPath: path) else { throw CLIError("No script at \(path).") }
    do { return try JSONDecoder().decode([Step].self, from: data) } catch {
        throw CLIError("The script isn't a list of steps: \(error)")
    }
}

/// Without a script: start, let it settle, then open everything it declares that can be seen, and close it again.
private func defaultSteps(for manifest: AddOnManifest) -> [Step] {
    let seeable = Set(manifest.surfaces ?? []).intersection([Surface.notchPage, Surface.widget, Surface.settingsPage, Surface.menuBarTile])
    var steps = [Step(wait: 1.5)]
    if !seeable.isEmpty { steps += [Step(visible: seeable.sorted()), Step(wait: 1), Step(visible: []), Step(wait: 0.5)] }
    return steps
}

private func play(_ step: Step, on runtime: AddOnRuntime, host: SimulatedHost, report: CheckReport) async throws {
    if let wait = step.wait {
        try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
        return
    }
    if let visible = step.visible {
        report.note("visible: \(visible.isEmpty ? "nothing" : visible.joined(separator: ", "))")
        try? await runtime.visibilityChanged(SurfaceVisibility(visible: Set(visible)))
        return
    }
    if let text = step.type {
        // Return is a carriage return on a terminal; a newline in a script means Return.
        try await runtime.terminalInput(Data(text.replacingOccurrences(of: "\n", with: "\r").utf8))
        report.note("terminal: typed \(text.count) characters")
        return
    }
    if let id = step.picked {
        // As Ledge will: only an item the picker holds.
        guard let picker = report.lastPicker(),
              let section = picker.sections.first(where: { step.section == nil ? $0.items.contains { $0.id == id } : $0.id == step.section }),
              section.items.contains(where: { $0.id == id }) else {
            report.problem("The script picks \(id), which isn't in the picker the add-on sent.")
            return
        }
        try await runtime.picked(PickedItem(section: section.id, id: id))
        report.note("picker: picked \(section.id)/\(id)")
        return
    }
    if let key = step.key {
        // As Ledge will: nothing arrives until the add-on asks for it.
        guard host.watchesKeys else {
            guard host.isGranted(KeyPress.capability) else { return report.note("pressed a key, which Ledge keeps from an add-on without key-presses") }
            report.problem("The script presses a key, but the add-on hasn't called LedgeHost.watchKeyPresses(true).")
            return
        }
        try await runtime.keyPress(KeyPress(key, isDown: true))
        try await runtime.keyPress(KeyPress(key, isDown: false))
        report.note("pressed a key: \(key.rawValue)")
        return
    }
    if let state = step.captions {
        guard host.captioning != nil else {
            report.problem("The script says how captions are going, but the add-on hasn't called LedgeHost.startCaptions(_:).")
            return
        }
        var status = SimulatedHost.captionsStatus
        status.state = state
        try await runtime.captions(status)
        report.note("captions: \(state.rawValue)")
        return
    }
    if let state = step.speech {
        // As Ledge will: only about something the add-on asked to have read.
        guard let speech = host.speaking else {
            report.problem("The script says how speech is going, but the add-on hasn't called LedgeHost.speak(_:).")
            return
        }
        let sentence = step.sentence ?? speech.start
        guard speech.sentences.indices.contains(sentence) else { throw CLIError("There's no sentence \(sentence) in what it asked to read.") }
        try await runtime.speech(Speech.Event(id: speech.id, state: state, sentence: sentence, problem: state == .failed ? "The check said so." : nil))
        report.note("speech: \(state.rawValue) at \(sentence)")
        return
    }
    if let links = step.links {
        // As Ledge will: only an add-on allowed the capability is offered as a place to drop them.
        guard host.isGranted(Surface.sharedLinksCapability) else {
            report.problem("The script drops links, which needs the shared-links capability in addon.json.")
            return
        }
        try await runtime.links(SharedLinks(links.map { SharedLink(url: $0) }))
        report.note("dropped \(links.count) link\(links.count == 1 ? "" : "s")")
        return
    }
    if let files = step.share {
        // As Ledge will: only a destination the add-on offered, in its share target or a list row that takes files.
        let destination = step.destination ?? ""
        guard report.shareDestinations().contains(destination) else {
            report.problem("The script shares with \(destination), which isn't a destination or a row that takes files.")
            return
        }
        try await runtime.shared(SharedFiles(destination: destination, files: files))
        report.note("shared \(files.count) file\(files.count == 1 ? "" : "s") with \(destination)")
        return
    }
    if let name = step.tool {
        // As Ledge will: the tool must be one the add-on offered, and the arguments must fit it.
        guard let tool = report.lastTools().first(where: { $0.name == name }) else {
            report.problem("The script calls \(name), which isn't among the tools the add-on sent.")
            return
        }
        let given = step.arguments ?? .null
        do {
            let arguments = try tool.check(given)
            let result = try await runtime.runTool(ToolCall(tool: name, arguments: arguments, app: "ledgekit check"))
            report.tool(name, arguments: given, result: result)
        } catch let error as AddOnError {
            report.tool(name, arguments: given, refused: error.message)
        } catch AddOnRuntimeError.addOnError(let message) {
            report.tool(name, arguments: given, refused: message)
        } catch {
            report.tool(name, arguments: given, refused: "\(error)")
        }
        return
    }
    let action: SurfaceEvent.Action
    let control: String
    if let id = step.press { control = id; action = .pressed }
    else if let id = step.edit { control = id; action = .edited(step.text ?? "") }
    else if let id = step.end { control = id; action = .ended(step.text ?? "") }
    else if let id = step.toggle { control = id; action = .toggled(step.to ?? true) }
    else if let id = step.pick, case .string(let value)? = step.value { control = id; action = .picked(value) }
    else if let id = step.change, case .number(let value)? = step.value { control = id; action = .changed(value) }
    else { throw CLIError("A script step does nothing: give it wait, visible, press, edit, end, toggle, pick, change, tool, type, picked, share, links or key.") }
    let surface = step.on ?? Surface.notchPage
    let event = SurfaceEvent(surface: surface, widget: step.widget, control: control, action: action, screen: step.screen, item: step.item)
    host.userActed()
    report.note("\(surface): \(control) \(action)")
    _ = try await runtime.sendEvent(try JSONValue(encoding: event))
}

// MARK: Ledge, simulated

/// Answers an add-on's calls to Ledge (`LedgeHost`) the way Ledge does, and notes each one.
/// The capabilities `--deny` turns off: a comma-separated list, or "all" for every one the add-on asks for. As a person
/// would by switching them off in Ledge, so the check shows what the add-on does without them.
private func deniedCapabilities(_ given: String?, manifest: AddOnManifest, report: CheckReport) throws -> Set<String> {
    guard let given else { return [] }
    let asked = Set(manifest.capabilities)
    let names = given == "all" ? asked : Set(given.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    for name in names.sorted() where !asked.contains(name) {
        throw CLIError("--deny \(name): addon.json doesn't ask for it, so it's off already. It asks for: \(asked.isEmpty ? "nothing" : asked.sorted().joined(separator: ", ")).")
    }
    report.deny(names)
    return names
}

private final class SimulatedHost: @unchecked Sendable {
    private let manifest: AddOnManifest
    private let report: CheckReport
    private let lock = NSLock()
    private var settings: [String: JSONValue] = [:]
    private var lastAction = Date.distantPast
    private var watching = false
    private var reading: Speech?
    private var captions: Captions?
    static let captionsStatus = Captions.Status(languages: [.init(id: "de-DE", isInstalled: false), .init(id: "en-US", isInstalled: true)],
                                                translations: ["de", "en"])
    private static let speechStatus = Speech.Status(voices: [.init(id: "check-natural", name: "Zoey", language: "en-US", isNatural: true),
                                                              .init(id: "check-mac", name: "Samantha", language: "en-US", isNatural: false)],
                                                    model: .init(state: .ready, bytes: 173_000_000))
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ledgekit-check-\(UUID().uuidString)")
    /// What Ledge would grant: the capabilities it knows, of those the manifest asks for.
    private let granted: Set<String>
    /// What the person turned off (`--deny`): refused as Ledge refuses them, but expected, so not a problem.
    private let denied: Set<String>

    init(manifest: AddOnManifest, report: CheckReport, denied: Set<String> = []) {
        self.manifest = manifest
        self.report = report
        self.denied = denied
        granted = Set(manifest.capabilities).intersection(AddOnCapability.known).subtracting(denied)
        for capability in manifest.capabilities where !AddOnCapability.known.contains(capability) {
            report.warning("\(capability) isn't a capability this LedgeKit knows, so Ledge won't grant it.")
        }
    }

    func isGranted(_ capability: String) -> Bool { granted.contains(capability) }
    var watchesKeys: Bool { lock.withLock { watching } }
    /// The captions it last started.
    var captioning: Captions? { lock.withLock { captions } }
    /// The last text it asked to have read.
    var speaking: Speech? { lock.withLock { reading } }
    func userActed() { lock.withLock { lastAction = Date() } }
    func cleanUp() { try? FileManager.default.removeItem(at: folder) }

    func answer(_ method: String, _ params: JSONValue) throws -> JSONValue {
        let object: [String: JSONValue] = { if case .object(let value) = params { return value }; return [:] }()
        func string(_ key: String) -> String? { if case .string(let value)? = object[key] { return value }; return nil }
        func require(_ capability: String) throws {
            if denied.contains(capability) {
                report.call(method, denied: capability)
                throw CLIError("\(manifest.name) isn't allowed \(capability).")
            }
            guard granted.contains(capability) else {
                report.call(method, refused: "needs the \(capability) capability in addon.json")
                throw CLIError("\(manifest.name) isn't allowed \(capability).")
            }
        }
        func needs(_ version: String, _ what: String) {
            if let minAPI = manifest.kit?.minAPI, AddOnManifest.compare(minAPI, version) == .orderedAscending {
                report.problem("\(what) needs LedgeKit \(version), but kit.minAPI is \(minAPI). An older Ledge would refuse it; raise kit.minAPI.")
            }
        }
        let recent = lock.withLock { Date().timeIntervalSince(lastAction) < 2 }

        switch method {
        case LedgeHost.Method.configureTranslation, LedgeHost.Method.translateSelection:
            needs("0.24.0", "Selection translation")
            try require(SelectionTranslation.capability)
            if method == LedgeHost.Method.configureTranslation {
                if let value = object["options"], value != .null { try value.decode(SelectionTranslation.self).validate() }
            } else if !recent {
                throw CLIError("Translate only just after the user uses the add-on.")
            }
            report.call(method, detail: "Ledge owns the selection and on-device translation card; no text is read in a check")
            return .bool(true)
        case LedgeHost.Method.configureSelectionActions:
            needs("0.37.0", "Selection actions")
            try require(SelectionActions.capability)
            if let value = object["options"], value != .null { try value.decode(SelectionActions.self).validate() }
            report.call(method, detail: "Ledge reads the selection and draws the bar; no text is read in a check")
            return .bool(true)
        case LedgeHost.Method.configureLidFold, LedgeHost.Method.playLidFold:
            needs("0.28.0", "Lid Fold")
            try require(LidFold.capability)
            if method == LedgeHost.Method.configureLidFold {
                if let value = object["options"], value != .null { _ = try value.decode(LidFold.self) }
            } else {
                guard let tempo = string("tempo"), LidFold.Tempo(rawValue: tempo) != nil else {
                    throw CLIError("tempo must be duo, brisk or quick.")
                }
                guard recent else { throw CLIError("Play the fold only just after the user uses the add-on.") }
            }
            report.call(method, detail: "Ledge reads the lid and draws the fold; nothing folds in a check")
            return .bool(true)
        case LedgeHost.Method.cameras:
            needs("0.29.0", "Listing cameras")
            try require(PageCamera.capability)
            report.call(method, detail: "Ledge lists the Mac's cameras; a check returns one stand-in")
            return try JSONValue(encoding: [CameraDevice(id: "check-camera", name: "Built-in Camera")])
        case LedgeHost.Method.configureWindowPreviews:
            needs("0.30.0", "Window previews")
            try require(WindowPreviews.capability)
            if let value = object["options"], value != .null { _ = try value.decode(WindowPreviews.self) }
            report.call(method, detail: "Ledge finds and draws the windows; no window is read in a check")
            return .bool(true)
        case LedgeHost.Method.configureWindowSnap:
            needs("0.31.0", "Window Snap")
            try require(WindowSnap.capability)
            if let value = object["options"], value != .null { try value.decode(WindowSnap.self).validate() }
            report.call(method, detail: "Ledge moves windows; nothing moves in a check")
            return try JSONValue(encoding: WindowSnap.Status())
        case LedgeHost.Method.watchKeyPresses:
            needs("0.39.0", "Key presses")
            try require(KeyPress.capability)
            guard case .bool(let on)? = object["on"] else { throw CLIError("on must be true or false.") }
            lock.withLock { watching = on }
            report.call(method, detail: "Ledge listens and passes on only the kind of key; no key is read in a check")
            return .bool(true)
        case LedgeHost.Method.startCaptions:
            needs("0.41.0", "Captions")
            try require(Captions.capability)
            guard let value = try object["captions"]?.decode(Captions.self) else { throw CLIError("The captions are missing.") }
            try value.validate()
            if captioning == nil && !recent { report.problem("It started captions without the user just using a control. Ledge would refuse it.") }
            lock.withLock { captions = value }
            report.call(method, detail: "a check hears nothing")
            return .bool(true)
        case LedgeHost.Method.stopCaptions:
            needs("0.41.0", "Captions")
            try require(Captions.capability)
            lock.withLock { captions = nil }
            report.call(method, detail: "stopped")
            return .bool(true)
        case LedgeHost.Method.captionsStatus:
            needs("0.41.0", "Captions")
            try require(Captions.capability)
            report.call(method, detail: "two stand-in languages")
            return try JSONValue(encoding: Self.captionsStatus)
        case LedgeHost.Method.speak:
            needs("0.40.0", "Reading aloud")
            try require(Speech.capability)
            guard let speech = try object["speech"]?.decode(Speech.self) else { throw CLIError("The speech is missing.") }
            try speech.validate()
            lock.withLock { reading = speech }
            report.call(method, detail: "\(speech.sentences.count) sentences from \(speech.start); a check is silent")
            return .bool(true)
        case LedgeHost.Method.speechCommand:
            needs("0.40.0", "Reading aloud")
            try require(Speech.capability)
            guard let command = try object["command"]?.decode(Speech.Command.self) else { throw CLIError("The command is missing.") }
            report.call(method, detail: "\(command)")
            return .bool(true)
        case LedgeHost.Method.speechStatus:
            needs("0.40.0", "Reading aloud")
            try require(Speech.capability)
            report.call(method, detail: "two stand-in voices")
            return try JSONValue(encoding: Self.speechStatus)
        case LedgeHost.Method.speechModel:
            needs("0.40.0", "Reading aloud")
            try require(Speech.capability)
            guard let action = string("action").flatMap(VoiceTranscribe.ModelAction.init(rawValue:)) else { throw CLIError("Say download or delete.") }
            if action == .download && !recent { report.problem("It asked to download the voices without the user just using a control. Ledge would refuse it.") }
            report.call(method, detail: action == .download ? "Ledge would ask the user first; nothing downloads in a check" : "nothing to delete in a check")
            return try JSONValue(encoding: Self.speechStatus)
        case LedgeHost.Method.configureVoiceTranscribe:
            needs("0.32.0", "Voice Transcribe")
            try require(VoiceTranscribe.capability)
            if let value = object["options"], value != .null {
                let options = try value.decode(VoiceTranscribe.self)
                try options.validate()
                if !options.vocabulary.isEmpty { needs("0.33.0", "Voice Transcribe's vocabulary") }
                if options.engine != .apple { needs("0.33.0", "Voice Transcribe's \(options.engine) engine") }
            }
            report.call(method, detail: "Ledge listens and types; nothing is heard in a check")
            return try JSONValue(encoding: VoiceTranscribe.Status(languages: ["en-US", "en-GB", "en-IN"]))
        case LedgeHost.Method.voiceTranscribeStatus:
            needs("0.33.0", "Voice Transcribe's status")
            try require(VoiceTranscribe.capability)
            report.call(method, detail: "no model downloads in a check")
            return try JSONValue(encoding: VoiceTranscribe.Status(languages: ["en-US", "en-GB", "en-IN"],
                                                                   model: .init(state: .ready, bytes: 480_000_000),
                                                                   statistics: .init(words: 1_250, seconds: 600, dictations: 40,
                                                                                     days: [.init(date: "2026-12-04", words: 1_250, seconds: 600, dictations: 40)])))
        case LedgeHost.Method.voiceTranscribeModel:
            needs("0.35.0", "Downloading or deleting Voice Transcribe's model")
            try require(VoiceTranscribe.capability)
            let action = string("action").flatMap(VoiceTranscribe.ModelAction.init(rawValue:))
            guard let action else { throw CLIError("Say download or delete.") }
            if action == .download && !recent { report.problem("It asked to download a model without the user just using a control. Ledge would refuse it.") }
            report.call(method, detail: action == .download ? "Ledge would ask the user first; nothing downloads in a check" : "nothing to delete in a check")
            return try JSONValue(encoding: VoiceTranscribe.Status(languages: ["en-US", "en-GB", "en-IN"],
                                                                   model: .init(state: action == .download ? .ready : .notInstalled)))
        case LedgeHost.Method.settingsGet:
            report.call(method)
            return lock.withLock { string("key").flatMap { settings[$0] } ?? .null }
        case LedgeHost.Method.settingsSet:
            report.call(method)
            if let key = string("key") { lock.withLock { settings[key] = object["value"] ?? .null } }
            return .bool(true)
        case LedgeHost.Method.settingsRemove:
            report.call(method)
            if let key = string("key") { _ = lock.withLock { settings.removeValue(forKey: key) } }
            return .bool(true)
        case LedgeHost.Method.environment:
            report.call(method)
            return try JSONValue(encoding: HostEnvironment(ledgeVersion: "check", apiLevel: SessionProtocol.apiLevel,
                                                           appearance: "dark", accentColor: "#0A84FF", hasNotch: true))
        case LedgeHost.Method.open:
            let link = string("url").flatMap(URL.init(string:))
            guard let scheme = link?.scheme?.lowercased(), ["https", "http", "mailto"].contains(scheme) else {
                report.call(method, refused: "only https, http and mailto links open")
                throw CLIError("Ledge only opens web and mail links.")
            }
            report.call(method, detail: link?.absoluteString)
            return .bool(true)
        case LedgeHost.Method.copy:
            try require("clipboard-write")
            report.call(method)
            return .bool(true)
        case LedgeHost.Method.notify:
            try require("hud")
            if let picture = object["picture"] {
                guard case .string(let text) = picture, let data = Data(base64Encoded: text), data.count <= Surface.maximumPageImageBytes,
                      data.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
                    report.call(method, refused: "the picture must be a PNG of at most \(Surface.maximumPageImageBytes) bytes")
                    throw CLIError("The picture must be a PNG of at most \(Surface.maximumPageImageBytes) bytes.")
                }
            }
            report.call(method, detail: string("title"))
            return .bool(true)
        case LedgeHost.Method.account:
            report.call(method, detail: "\(string("provider") ?? "?"): not connected in a check")
            return try JSONValue(encoding: HostAccount(connected: false, name: nil))
        case LedgeHost.Method.http:
            report.call(method, refused: "ledgekit check doesn't reach accounts' APIs; Ledge would make this call")
            throw CLIError("Not in a check.")
        case LedgeHost.Method.dataFolder:
            needs("0.13.0", "LedgeHost.dataFolder()")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            report.call(method)
            return .string(folder.path)
        case LedgeHost.Method.showPage:
            needs("0.13.0", "LedgeHost.showPage()")
            try require("notch-control")
            guard (manifest.surfaces ?? []).contains(Surface.notchPage), report.hasPage else {
                report.call(method, refused: "there's no page in the notch to show")
                throw CLIError("No page.")
            }
            guard recent || report.hasAttentionActivity else {
                report.call(method, refused: "a page opens only just after the user uses the add-on, or for an attention activity")
                throw CLIError("Not now.")
            }
            report.call(method)
            return .bool(true)
        case LedgeHost.Method.openSettings:
            needs("0.13.0", "LedgeHost.openSettings()")
            guard recent else {
                report.call(method, refused: "Settings opens only just after the user uses one of the add-on's controls")
                throw CLIError("Not now.")
            }
            report.call(method)
            return .bool(true)
        case LedgeHost.Method.addToShelf:
            needs("0.20.0", "LedgeHost.addToShelf(_:)")
            try require(Surface.shelfAddCapability)
            guard case .array(let files)? = object["files"], (1...Surface.maximumSharedFiles).contains(files.count) else {
                report.call(method, refused: "give 1 to \(Surface.maximumSharedFiles) files")
                throw CLIError("No files.")
            }
            report.call(method, detail: "\(files.count) file\(files.count == 1 ? "" : "s")")
            return .bool(true)
        case LedgeHost.Method.ask:
            needs("0.20.0", "LedgeHost.ask(_:)")
            try require(Surface.questionsCapability)
            guard let question = try? object["question"]?.decode(HostQuestion.self), (try? question.validate()) != nil else {
                report.call(method, refused: "the question isn't valid")
                throw CLIError("Invalid question.")
            }
            // A check answers yes, so the add-on's next steps run.
            report.call(method, detail: "\(question.title) → \(question.accept)")
            return .bool(true)
        case LedgeHost.Method.holdOpen:
            needs("0.13.0", "LedgeHost.holdOpen(_:)")
            try require("notch-control")
            report.call(method, detail: object["on"] == .bool(true) ? "on" : "off")
            return .bool(true)
        default:
            report.call(method, refused: "Ledge has no such call")
            throw CLIError("Unknown call \(method).")
        }
    }
}

// MARK: The report

private final class CheckReport: @unchecked Sendable {
    private let manifest: AddOnManifest
    private let lock = NSLock()
    var started = false
    private(set) var problems: [String] = []
    private(set) var warnings: [String] = []
    private var timeline: [String] = []
    private var logs: [String] = []
    private var calls: [[String: String]] = []
    /// Per surface: how many sends, how many Ledge took, and why it refused the others.
    private var sent: [String: (sent: Int, accepted: Int, refusals: [String])] = [:]
    /// The last version of each surface Ledge took, as the add-on sent it: what a person would see when the check ends.
    private var last: [String: JSONValue] = [:]
    private(set) var hasPage = false
    /// Everything the terminal's program wrote, up to 256 KB.
    private var terminalOutput = Data()
    private(set) var hasAttentionActivity = false

    init(manifest: AddOnManifest) { self.manifest = manifest }

    func problem(_ text: String) { lock.withLock { if !problems.contains(text) { problems.append(text) } } }
    func warning(_ text: String) { lock.withLock { if !warnings.contains(text) { warnings.append(text) } } }
    func note(_ text: String) { lock.withLock { timeline.append(text) } }

    /// Capabilities the check turned off, as a person can in Ledge.
    private var denied: [String] = []

    func deny(_ names: Set<String>) { lock.withLock { denied = names.sorted() } }

    /// Tool calls the script made, and what came back.
    private var tools: [[String: Any]] = []

    /// The picker the add-on last sent.
    func lastPicker() -> Picker? {
        lock.withLock { try? last[Surface.picker]?.decode(Picker.self) }
    }

    /// Where files can be shared: the share target's destinations and the notch page's rows that take files.
    func shareDestinations() -> Set<String> {
        lock.withLock {
            var ids = Set(((try? last[Surface.shareTarget]?.decode(ShareTarget.self))?.destinations ?? []).map(\.id))
            if let page = try? last[Surface.notchPage]?.decode(NotchPage.self) {
                ids.formUnion(page.screen.content.listRows.filter { $0.acceptsFiles == true }.map(\.id))
            }
            return ids
        }
    }

    /// The tools the add-on last offered.
    func lastTools() -> [AddOnTool] {
        lock.withLock { (try? last[Surface.aiTool]?.decode([AddOnTool].self)) ?? [] }
    }

    func tool(_ name: String, arguments: JSONValue, result: ToolResult) {
        let object = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(result), options: [.fragmentsAllowed])) ?? NSNull()
        lock.withLock {
            tools.append(["tool": name, "result": object])
            timeline.append("tool \(name): answered")
        }
    }

    func tool(_ name: String, arguments: JSONValue, refused reason: String) {
        lock.withLock {
            tools.append(["tool": name, "refused": reason])
            timeline.append("tool \(name): refused, \(reason)")
        }
    }

    /// A call refused because its capability was turned off: what Ledge does, and what the add-on has to handle.
    func call(_ method: String, denied capability: String) {
        lock.withLock {
            calls.append(["method": method, "result": "denied", "reason": "\(capability) is turned off"])
            timeline.append("call \(method): refused, \(capability) is turned off")
        }
    }

    func call(_ method: String, refused reason: String? = nil, detail: String? = nil) {
        lock.withLock {
            var entry = ["method": method, "result": reason == nil ? "allowed" : "refused"]
            if let reason { entry["reason"] = reason }
            if let detail { entry["detail"] = detail }
            calls.append(entry)
            timeline.append("call \(method)\(reason.map { ": refused, \($0)" } ?? "")")
        }
        if let reason { problem("\(method) was refused: \(reason).") }
    }

    func received(_ event: AddOnRuntime.Event) {
        switch event {
        case let .log(level, message):
            lock.withLock { logs.append("[\(level.rawValue)] \(message)") }
            if level == .error { warning("It logged an error: \(message)") }
        case let .update(topic, payload):
            surface(topic, payload)
        case let .exited(status, restarting):
            problem("It exited with status \(status)\(restarting ? " and Ledge would restart it" : "").")
        case let .failed(reason):
            problem("Ledge would stop it: \(reason)")
        }
    }

    private func surface(_ topic: String, _ payload: JSONValue) {
        guard let name = SurfaceUpdate.surface(forTopic: topic) else {
            warning("It sent \(topic), which Ledge doesn't know and ignores.")
            return
        }
        do {
            let update = try SurfaceUpdate.read(topic: topic, payload: payload, declared: Set(manifest.surfaces ?? []))
            // A terminal's output is a stream, kept whole rather than as its last piece.
            if case .terminalOutput(let data)? = update {
                lock.withLock {
                    sent[name, default: (0, 0, [])].sent += 1
                    sent[name, default: (0, 0, [])].accepted += 1
                    if terminalOutput.count < 262_144 { terminalOutput.append(data) }
                }
                newerThanMinAPI(update)
                return
            }
            lock.withLock {
                sent[name, default: (0, 0, [])].sent += 1
                sent[name, default: (0, 0, [])].accepted += 1
                last[name] = payload
                timeline.append("sent \(name)")
                switch update {
                case .notchPage(let page)?:
                    hasPage = page != nil
                case .activities(let list)?:
                    hasAttentionActivity = list.contains { $0.importance == .attention }
                default: break
                }
            }
            newerThanMinAPI(update)
        } catch {
            let reason = describe(error)
            lock.withLock {
                sent[name, default: (0, 0, [])].sent += 1
                sent[name, default: (0, 0, [])].refusals.append(reason)
                timeline.append("sent \(name): refused, \(reason)")
            }
            problem("Ledge refused its \(name): \(reason)")
        }
    }

    /// Things in a surface an older Ledge can't read, against kit.minAPI.
    private func newerThanMinAPI(_ update: SurfaceUpdate?) {
        guard let minAPI = manifest.kit?.minAPI else { return }
        func needs(_ version: String, _ what: String) {
            if AddOnManifest.compare(minAPI, version) == .orderedAscending {
                problem("\(what) needs LedgeKit \(version), but kit.minAPI is \(minAPI). Raise kit.minAPI.")
            }
        }
        switch update {
        case .notchPage(let page)?:
            needs("0.12.0", "A notch page")
            if page?.screen.content.listRows.contains(where: { $0.acceptsFiles == true }) == true { needs("0.20.0", "A list row that takes files") }
            if page?.screen.content.hasImage == true { needs("0.21.0", "An image on a page") }
            if page?.screen.content.hasSlider == true { needs("0.22.0", "A slider on a page") }
            if page?.screen.content.hasNativeControls == true || page?.preferredWidth != nil { needs("0.23.0", "Native page controls or preferred width") }
            if page?.screen.content.needsTapeOrTint == true { needs("0.26.0", "A tape, a display or a tinted button") }
            if page?.screen.content.needsRingLabelOrPanel == true { needs("0.27.0", "A ring, a label or a panel on a page") }
            if page?.screen.actions.contains(where: { $0.selected || $0.tint != nil }) == true { needs("0.27.0", "A selected or tinted header button") }
            if page?.screen.content.needsTilesOrSearch == true { needs("0.38.0", "Tiles or a search field on a page") }
            if page?.screen.content.hasCamera == true { needs("0.29.0", "A camera on a page") }
        case .activities(let list)?:
            if list.contains(where: { $0.kind != nil || $0.accessibilityValue != nil || $0.importance == .attention }) {
                needs("0.13.0", "An activity's kind, accessibilityValue or .attention")
            }
            if list.contains(where: \.leadsHome) { needs("0.27.0", "An activity that leads Home") }
        case .settingsPage(let page)?:
            if page.keywords != nil || page.sections.contains(where: { $0.rows.contains { $0.confirm != nil } }) {
                needs("0.13.0", "A settings page's keywords or confirmed buttons")
            }
            if page.sections.contains(where: { $0.rows.contains {
                switch $0.control { case .page, .item: true; default: $0.preview == true }
            } }) { needs("0.39.0", "A play button beside a picker, or a row with a page or buttons") }
            if page.sections.contains(where: { section in
                section.accessory != nil || section.rows.contains {
                    switch $0.control { case .figures, .activity: true; default: false }
                }
            }) { needs("0.34.0", "Figures, an activity grid or a section's segments") }
        case .lockScreenRow?, .menuBarTiles?: needs("0.11.0", "Lock screen rows and menu bar tiles")
        case .widgets(let list)?:
            if list.contains(where: { $0.size != .small }) { needs("0.15.0", "A medium or large widget") }
            if list.contains(where: { $0.compactContent != nil }) { needs("0.17.0", "A widget's compactContent") }
            if list.contains(where: { $0.content.needsSliderOrImage || $0.compactContent?.needsSliderOrImage == true }) {
                needs("0.22.0", "A slider or image in a widget")
            }
        case .tools?: needs("0.16.0", "Tools for AI apps")
        case .terminalOutput?, .terminalState?: needs("0.18.0", "A terminal")
        case .picker?: needs("0.19.0", "A picker")
        case .shareTarget?: needs("0.20.0", "A share target")
        case .shortcuts?: needs("0.22.0", "Shortcuts")
        default: break
        }
    }

    /// After the run: what was declared and never sent.
    func finish() {
        let declared = Set(manifest.surfaces ?? [])
        for surface in declared.sorted() where sent[surface] == nil {
            // Player buttons and menus are sent when there's a song, which a check doesn't play.
            if [Surface.playerAction, Surface.player].contains(surface) { continue }
            warning("addon.json declares \(surface), but it never sent one. Send it, or take it out of surfaces.")
        }
        if !started && problems.isEmpty { problem("It never started.") }
    }

    var passed: Bool { started && problems.isEmpty }

    func printSummary() {
        lock.withLock {
            print("")
            for (surface, counts) in sent.sorted(by: { $0.key < $1.key }) {
                let mark = counts.refusals.isEmpty ? "✓" : "✗"
                print("\(mark) \(surface): sent \(counts.sent), Ledge took \(counts.accepted)")
            }
            if !calls.isEmpty {
                let allowed = calls.filter { $0["result"] == "allowed" }.count
                print("• calls to Ledge: \(calls.count), \(allowed) allowed")
            }
            if !denied.isEmpty {
                let refused = calls.filter { $0["result"] == "denied" }.count
                print("⊘ turned off: \(denied.joined(separator: ", ")). Ledge refused \(refused) call\(refused == 1 ? "" : "s"); look at what the add-on showed instead.")
            }
            for line in problems { print("✗ \(line)") }
            for line in warnings { print("! \(line)") }
            print(passed ? "✓ Ledge would run it as it is." : "\(problems.count) problem\(problems.count == 1 ? "" : "s").")
        }
    }

    /// A terminal's output as a person reads it: colors, cursor moves and titles taken out, Returns kept.
    static func plainText(_ data: Data) -> String {
        var text = String(decoding: data, as: UTF8.self)
        for pattern in ["\u{1B}\\][^\u{07}\u{1B}]*(\u{07}|\u{1B}\\\\)", "\u{1B}\\[[0-9;?]*[ -/]*[@-~]", "\u{1B}[()][0-9A-Za-z]", "\u{1B}[=>78]"] {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "")
    }

    func json() throws -> Data {
        try lock.withLock {
            let object: [String: Any] = [
                "addOn": ["id": manifest.id, "version": manifest.version, "minAPI": manifest.kit?.minAPI ?? NSNull()],
                "checkedWith": SessionProtocol.release,
                "passed": passed,
                "started": started,
                "surfaces": sent.sorted { $0.key < $1.key }.map { name, counts in
                    var entry: [String: Any] = ["surface": name, "declared": (manifest.surfaces ?? []).contains(name), "sent": counts.sent,
                                                "accepted": counts.accepted, "refusals": counts.refusals]
                    if let payload = last[name], let data = try? JSONEncoder().encode(payload),
                       let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) {
                        entry["last"] = object
                    }
                    return entry
                } + Set(manifest.surfaces ?? []).subtracting(sent.keys).sorted().map {
                    ["surface": $0, "declared": true, "sent": 0, "accepted": 0, "refusals": [String]()] as [String: Any]
                },
                "calls": calls,
                "terminal": terminalOutput.isEmpty ? NSNull() : ["output": Self.plainText(terminalOutput)] as Any,
                "denied": denied,
                "tools": tools,
                "problems": problems,
                "warnings": warnings,
                "timeline": timeline,
                "logs": logs,
            ]
            return try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        }
    }
}
