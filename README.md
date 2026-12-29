# LedgeKit developer preview

LedgeKit is the Swift package for authoring Ledge add-ons. It currently supports
the version-1, one-request executable transport used by Spotify Likes.
Requires Swift 6 and macOS 14 or later.

## Voice Transcribe (0.32.0)

Turn it on with `LedgeHost.configureVoiceTranscribe(VoiceTranscribe())` and off with nil. Declare `voice-transcribe`
and require API 0.32.0; it needs macOS 26. A shortcut (⌃⌥⌘Space or ⌃⌥V) starts dictating and finishes, or a key
(right ⌥, right ⌘ or Fn) is held while talking; Escape drops what was said. Ledge shows the newest words in the notch,
then types the text where the person is, or copies it when there's nowhere to type. `language` picks one of
`Status.languages`, nil for the Mac's own; `spaceAfter` types a space after each dictation. Since 0.33.0, `engine`
picks Apple's model, Parakeet or Whisper; the last two download a model the first time (`Status.model`, polled with
`LedgeHost.voiceTranscribeStatus()` while it shows) and use Apple's until it's ready. They also take `vocabulary`, up to
100 words and names (each up to 50 characters) to spell that way. Since 0.35.0, Ledge downloads a model only when the add-on asks with
`LedgeHost.voiceTranscribeModel(.download)` right after the person uses a control, and only once they agree in Ledge's
own alert; until then `Status.model` is `notInstalled`. `.delete` removes it. Since 0.34.0, `Status.statistics` totals the words,
talking time and dictations so far (counts only), with words a minute and time saved against typing. The call says whether
the shortcut is taken. Ledge transcribes on the Mac with Apple's dictation model; the add-on never hears the audio or
sees the text. Invalid options, an unknown language and older macOS are refused; session stop or capability
revocation turns it off.

## Captions (0.41.0)

Live captions of what the Mac is playing, under the notch. Declare `captions`, require API 0.41.0 and call
`LedgeHost.startCaptions(Captions(language: "de-DE", translateTo: "en"))` right after the person uses a control or the
add-on's shortcut; Ledge refuses it otherwise. Call it again to change the options while they're on, and
`LedgeHost.stopCaptions()` to end them. `handlers.onCaptions` gets a `Captions.Status` when they come on, stop (the
person can stop them from the captions too) or hit a problem. `LedgeHost.captionsStatus()` lists the languages and
whether macOS has them yet; one it doesn't have downloads from Apple the first time. It needs macOS 26.

Ledge hears the Mac's sound, never a microphone, and does everything on the Mac. The add-on never gets the sound or the
words, and nothing is saved. Captions stop when the session ends, the capability is revoked or the Mac sleeps.

## Reading aloud (0.40.0)

For add-ons that read text to people. Declare `speech`, require API 0.40.0, split the text into sentences and call
`LedgeHost.speak(Speech(id: "article", sentences: sentences))`. Ledge makes the voice on the Mac and plays it, getting the
next sentence ready as one plays. `handlers.onSpeech` gets a `Speech.Event` as each sentence begins, and when reading
pauses, finishes, stops or fails. `LedgeHost.speech(_:)` takes `.pause`, `.resume`, `.stop`, `.jump(12)` and
`.speed(1.5)`.

Reading starts only within a minute of the person using the add-on, or right after its last text finished. Ledge reads
one thing at a time and pauses by itself when a microphone comes on, the headphones go away or the Mac sleeps. Music
playing when it starts is paused, and plays on afterwards.

`LedgeHost.speechStatus()` lists the voices. The Mac's own are always there; the natural ones speak English, need
macOS 15 and are downloaded once, with `LedgeHost.speechModel(.download)` right after the person uses a control and only
once they agree in Ledge's own alert. Text in a language the chosen voice doesn't speak gets the Mac's voice for it.

## Key presses (0.39.0)

For add-ons that react to typing, such as keyboard sounds. Declare `key-presses`, require API 0.39.0 and call
`LedgeHost.watchKeyPresses(true)`; false stops it. `handlers.onKeyPress` then gets a `KeyPress` as each key goes down and
comes back up in any app: its `key` is `space`, `return`, `delete`, `modifier`, `click` (a mouse or
trackpad button) or `other`, and that's all. Which letter it was, and
where it was typed, never leaves Ledge. A held key goes down once. Ledge needs Accessibility to listen, so the call is
refused without it; show the reason. Password fields send nothing. Turn it on only when the person asks; session stop or
capability revocation turns it off.

A settings picker can have a small play button beside it, to hear the choice: `.picker("sound", "Sound", options: …,
selected: …, preview: true)`. Pressing it sends `pressed` with the row's id.

A long list gets a page of its own: `.page("sounds", "Keyboard sounds", detail: …, image: png, sections: …)` opens it, with
a way back. `.item("alpaca", "Alpaca", detail: "by …", image: png, buttons: [.init("play", "Play", symbol: "play.fill"),
.init("use", "Use")])` is one thing in it, with up to three buttons; pressing one sends `pressed` with the row's id as
`control` and the button's as `item`.

## Links, tiles and search (0.38.0)

For add-ons that keep things to open, such as bookmarks. Declare `shared-links` and require API 0.38.0, and dragging a
web link (or a saved `.webloc` or `.url` file) onto the notch shows your add-on as a place to drop it. The links arrive
in `handlers.onLinks`, http and https only, with the page's title when the browser gives one, and Ledge opens your notch
page next, so show what you saved there. Ledge reads link files itself: the add-on never gets a file.

`PageNode.tiles(id:columns:tiles:emptyNote:)` draws up to 100 `PageTile` cards in equal columns, scrolling when they don't
fit: a PNG of up to 6 KB, a symbol or the title's first letter, over the title. Pressing one sends `pressed` with the
tiles' id as `control` and the tile's as `item`. A tile's `menu` opens on a right-click and sends the chosen action's
id as `control` with the tile's id as `item`; keep those actions reachable another way too, for people who don't
right-click. `PageNode.search(PageSearch(…))` is a search field that sends `edited`, `pressed` on Return and `ended`.
While someone types, Ledge keeps their text and updates only the header and the tiles. With a `symbol` it takes any one
line, such as a link or a new folder's name.

## Selection actions (0.37.0)

Turn them on with `LedgeHost.configureSelectionActions(SelectionActions())` and off with nil. Declare
`selection-actions` and require API 0.37.0. Selecting text with the mouse in any app shows a small bar beside it, with
`buttons` in the order you give: copy, search, translate, rewrite, and the answer when the selection is a sum. Translate
shows only while an add-on allowed `selection-translation` has configured it. Rewrite uses Apple's on-device model, so it
shows only on macOS 26 or later with Apple Intelligence on. Ledge reads the selection with Accessibility
and does the work, so selected text never reaches the add-on. Search sends the text to `searchEngine` (Google,
DuckDuckGo, Bing or Brave) in the default browser, so say so in your settings. Turn the bar on only when the user asks
for it. Password fields and oversized selections never show it. No buttons, or one listed twice, is refused; session
stop or capability revocation turns it off.

## Window Snap (0.31.0)

Turn it on with `LedgeHost.configureWindowSnap(WindowSnap())` and off with nil. Declare `window-snap` and require API
0.31.0. ⌃⌥ (or ⌃⌥⌘) with the arrows, U I J K, D F G, E T, Return, C and Delete puts the front window in a half,
quarter, third or two-thirds of its screen, maximizes, centres or restores it; pressing a half again moves it to the
next display. Holding the drag keys and dragging anywhere in a window, or dragging it by its title bar when
`titleBarSnap` is on, snaps it at a screen's edges and corners, with an outline while dragging. `gap` and `reserved`
space the windows. The call returns the shortcuts another shortcut already uses; the rest work. Ledge moves the
windows with Accessibility and the add-on never sees one. Out-of-range options are refused; session stop or
capability revocation turns it off.

## Window previews (0.30.0)

Turn them on with `LedgeHost.configureWindowPreviews(WindowPreviews())` and off with nil. Declare `window-previews`
and require API 0.30.0. Hovering an app's Dock icon shows its windows as pictures to switch to, close or minimize, and
holding ⌥ (or ⌃⌥) while pressing Tab steps through every window, or ` for the front app's, with search. The options
pick which of the two are on, the shortcut, the picture size and whether titles show. Ledge finds the windows with
Accessibility, draws them with Screen Recording and switches; the add-on never sees a window, its title or its
picture. Configuring is refused when another app owns the shortcut; session stop or capability revocation turns
the previews off.

## Camera (0.29.0)

Declare `camera` and require API 0.29.0. `PageNode.camera(PageCamera)` shows a live 16:9 preview across the page, like
a mirror for checking how you look before a call. Ledge owns the camera: the add-on never receives a frame and nothing
is recorded. The preview starts off and the camera comes on only when the person presses Start Camera on it, and it
turns off when the page or notch closes, the Mac locks or sleeps, or the add-on stops. Redrawing the same screen keeps a
live preview running, so a header button can flip `mirrored` without turning the camera off.

`PageCamera.cameraID` picks a camera from `LedgeHost.cameras()`, which lists them without turning any on; nil follows the
camera macOS prefers. A screen shows at most one camera. macOS asks for camera access the first time someone starts it.

## Lid Fold (0.28.0)

Turn the fold on with `LedgeHost.configureLidFold(LidFold(followsLid: true, tempo: .duo))` and off with nil.
Declare `lid-fold` and require API 0.28.0. As a MacBook's lid closes, Ledge folds what the screen shows up into
its top edge, tracking the hinge, and back down as it opens; with `followsLid` off the fold plays on its own at
`tempo`. Ledge reads the lid angle sensor, captures the screen with Screen Recording and draws the fold. The
add-on never sees the screen. Configuring is refused on a Mac without a readable sensor; session stop or
capability revocation turns the fold off. `LedgeHost.playLidFold(_:)` previews it and needs a recent user action.

## Selection translation (0.24.0)

Configure Ledge's on-device translator with
`LedgeHost.configureTranslation(SelectionTranslation(target: "en", secondary: "es"))`
and call `LedgeHost.translateSelection()` from an explicit shortcut action.
Declare `selection-translation` and require API 0.24.0 and macOS 15. Ledge owns
Accessibility access, the floating card, Apple Translation language downloads,
Copy and safe Replace. Selected and translated text never reach the add-on.
Configure with nil to disable; session stop or capability revocation clears state.
The optional `selectionButton` is off by default and requires user opt-in.

Calls are refused without the capability, without Accessibility for selection
access, for secure or oversized selections, or without a recent user action.
Translation errors and unsupported pairs appear in the card. Text is never sent
to an online translation service.

## Native page controls (0.23.0)

`PageNode.control(PageButton)` provides host-rendered normal, secondary, accent and selected button roles,
including labeled SF Symbol controls. `buttonGrid(columns:rowHeight:buttons:)` draws equal-width columns,
with 1–10 columns, complete rows, at most 60 buttons and row heights of 24–44 points. Button IDs are unique
across the screen, including existing controls. Each button contributes to the page-node limit.

`PageNode.readout(PageReadout)` displays an editable expression and a large right-aligned value. Editing sends
`edited`/`ended` with the readout ID; Return sends `pressed` with that ID. Clicking the value sends `pressed`
with `copyControl`. These two IDs must differ. Expression/value limits are 512/80 characters. The host owns
focus and preserves the field editor when the value updates. Keyboard input is local to the focused page.

`NotchPage.preferredWidth` optionally requests 320–800 points. The host respects a larger user-selected width
and clamps the result to the display. Existing pages omit it and keep their existing layout and wire format.
These new controls and width requests require `kit.minAPI` 0.23.0; older hosts reject the manifest before drawing.
Pin the public 0.23.0 release to use these controls; the Ledge host must also support API 0.23.0.
`ListRow.emphasizesSubtitle` optionally draws the title as a small label above a prominent subtitle value.
Existing rows omit it and retain their current appearance.

## Tapes, displays and tints (0.26.0)

`PageNode.tape(PageTape)` draws a ruler of whole numbers under a fixed centre pointer, with a tick per number and a
longer, labelled tick every `labelEvery`. Dragging or scrolling it sideways sends `changed` with each whole number it
passes; Ledge owns the drag, so it keeps moving while the add-on answers. The value must lie within
`minimum...maximum` (a span of at most 100,000), `labelEvery` is 1–1,000, and the ID shares the screen's ID space.
A tape runs the page's full width.

`PageNode.display(_:tint:)` shows a value of up to 20 characters in large 30 point digits that roll as they change.

`PageButton.tint` and `PageTape.tint` take a `PageTint` (orange, blue, green, purple, pink, red or yellow) for an
accent or selected button and the tape's pointer. Nil keeps Ledge's accent, and older add-ons' buttons decode
unchanged. All three need `kit.minAPI` 0.26.0; `ledgekit check` says so when a page uses them.

## Activities that lead Home (0.27.0)

`LiveActivity.leadsHome` marks something the person follows live, like a coding agent at work. While it's up,
opening the notch shows the add-on's page on Home in place of the widgets, and the closed notch shows the activity
in place of the song playing, which moves beside it. One add-on leads at a time, the one whose activity ranks
highest, and the person can turn leading off in Ledge's settings. It needs the `"notch-page"` surface and
`kit.minAPI` 0.27.0, which `ledgekit check` reports. Activities that don't lead encode exactly as before.

## Rings, labels and panels (0.27.0)

`PageNode.ring(PageRing)` draws a ring filled `value` (0 to 1) of the way round a small PNG or SF Symbol, with a
title and a caption under it in the ring's `PageTint`, such as how much of a plan is left. A nil `value` draws a
dotted ring, for nothing known yet. Titles and captions are up to 30 characters, and `accessibilityLabel` says it for
VoiceOver. Give a ring an `id` and it's a button that sends `pressed` with that id, such as to open the plan's
details. It needs `kit.minAPI` 0.27.0, which `ledgekit check` reports.

`PageNode.label(PageLabel)` is one line of text after a small SF Symbol in a `PageTint`, such as an orange
"● Working", or with `tintsText: false` an orange tick before white text. `PageNode.panel(node)` draws its content
in a rounded, slightly lighter box, such as the command an agent is running. Both need 0.27.0.

A header button can be `selected`, which draws it lit: give two of them, such as Sessions and Usage, and light the
one whose view is showing, so they read as a switch. A header button's `tint` gives it its own colour: its symbol, and
its fill while selected. Both need 0.27.0.

## Add the library

During development, place your add-on beside a LedgeKit checkout and declare:
    
```swift
dependencies: [.package(path: "../LedgeKit")],
targets: [
    .executableTarget(name: "MyAddOn", dependencies: ["LedgeKit"])
]
```

The SDK is public. Add-ons can pin the released SDK without GitHub credentials:
```swift
.package(url: "https://github.com/Ammyy9908/LedgeKit.git", exact: "0.1.0")
```
Community submission and publication instructions are in
[LedgeAddOns](https://github.com/Ammyy9908/LedgeAddOns).
The SDK currently ships the library product LedgeKit and executable ledgekit.

## Run a session (protocol 2, 0.3.0)

A session add-on stays running while it's enabled. Ledge starts it once, sends `hello`, then requests, one JSON
message per line on stdin, and reads replies from stdout. Set `"protocolVersion": 2` in addon.json.

```swift
import Foundation
import LedgeKit

var handlers = AddOnHandlers()
handlers.activate = { /* start timers and observers */ }
handlers.deactivate = { /* stop everything activate started */ }
handlers.on("greet") { (request: [String: String]) in
    ["text": "Hello, \(request["name"] ?? "there")"]
}
exit(await AddOnSession.run(id: "my-addon", handlers: handlers))
```

- Requests run side by side and answer in any order. Throw `AddOnError("…")` for a message the user can see;
  any other error reaches Ledge as a generic failure.
- `AddOnSession.log(_:)` writes to Ledge's log. Never log credentials or what the user typed. stderr is kept only
  as the last lines of diagnostics.
- The session ends when Ledge closes stdin. Ledge stops anything still running in the add-on's session after
  that, and restarts an add-on that crashes, at most three times.
- Messages are limited to 1 MB. See `SessionProtocol` for the full exchange.

## Put something on screen (surfaces, 0.5.0)

A session add-on describes its surfaces as data; Ledge draws them with its own views. Declare them in addon.json
(`"surfaces": ["settings-page", "widget"]`), then send them whenever they change:

```swift
handlers.activate = {
    AddOnSession.show(SettingsPage([
        SettingsSection("display", title: "Display", rows: [
            .toggle("showLit", "Show how much is lit", isOn: true),
            .picker("units", "Units", options: [.init("km", "Kilometres"), .init("mi", "Miles")], selected: "km"),
            .button("refresh", "Refresh")
        ])
    ]))
    AddOnSession.show(widgets: [
        Widget("moon", title: "Moon", symbol: "moon.fill", content: .vstack(spacing: 6, children: [
            .text("Waxing gibbous", style: .title),
            .progress(0.78, label: "78% lit"),
            .button(id: "next", title: "Next full moon", symbol: "calendar")
        ]))
    ])
}
handlers.onEvent = { event in
    // event.control is the row or button id; event.action says what happened.
}
```

- Settings rows: toggle, picker, slider, text field, button, link, read-only value, note. Widgets: vertical and
  horizontal stacks, text, SF Symbols, a progress bar, buttons and spacers. From 0.22.0, widgets and pages also take
  `.slider(id:value:maximum:label:image:)`, a bar row that reports `.changed(value)` (`maximum` up to 4, so 200% is
  `maximum: 2`), and widgets take `.image(png, size:)`.
- Keyboard shortcuts (0.22.0): declare the `shortcut` surface and send up to 4 with
  `AddOnSession.show(shortcuts: [AddOnShortcut("mute", title: "Mute microphones", key: "M")])`. People pick the
  modifier keys in Settings; a press arrives as `.pressed` on `Surface.shortcut` with the shortcut's id.
- Each send replaces the last. Ledge keeps controls whose ids don't change, so a field being typed in isn't reset.
- Ledge draws only surfaces the manifest declares, and refuses descriptions over its limits (200 rows, 8 widgets,
  100 parts and 6 levels per widget, 1,000 characters per text).

## Ask Ledge for things (host services, 0.6.0)

A session add-on can call Ledge through `LedgeHost`, from any handler, including `activate`:

```swift
struct Choices: Codable { var units: String }
handlers.activate = {
    let saved = try? await LedgeHost.value(Choices.self, forKey: "choices")   // kept across restarts and updates
    let environment = try await LedgeHost.environment()                      // Ledge version, light or dark, accent, notch
    try await LedgeHost.set(Choices(units: "km"), forKey: "choices")
}
handlers.onEvent = { event in
    try? await LedgeHost.open(URL(string: "https://example.com")!)            // https, http and mailto only
    try? await LedgeHost.copy("Copied from my add-on")                       // needs "clipboard-write"
    try? await LedgeHost.notify(title: "Done", message: "It worked")         // needs "hud"
}
```

- For something the person earned, `LedgeHost.celebrate(title: "Gold badge", message: "100 hours", picture: png,
  tint: .yellow, button: (control: "badges", title: "See badges"))` shows the picture large in the open notch with a burst
  of confetti (none with Reduce Motion on), from 0.36.0. The button opens your notch page and sends `pressed` with its
  control. It returns false when no notch could show it, so try again later. An older Ledge shows it as a plain
  message. Needs `hud`.
- Accounts Ledge manages: `LedgeHost.account("spotify")` says whether the user is connected, and
  `LedgeHost.request(provider: "spotify", method: "GET", path: "/v1/me/library/contains", query: ["uris": …])` asks
  Ledge to call the provider with the user's credentials. Ledge allows only the endpoints it lists for the
  capability you were granted (for Spotify, `spotify-library`: the library's contains, save and remove), adds the
  credentials itself, and returns the status and body. Your add-on never receives a token.
- Ledge tells you when its environment changes (light or dark, the accent colour, displays), from 0.9.0:
  `handlers.onEnvironmentChange = { environment in … }` gets the same value `environment()` returns.
- Stored settings are per add-on: keys up to 128 characters, all values together up to 256 KB. They survive
  restarts, updates, and removing and reinstalling the add-on.
- A call Ledge refuses throws `LedgeHostError` with the reason, for example a capability the user didn't grant.
  Handle it: capabilities can be off. Calls Ledge doesn't answer within 10 seconds throw too.

## A button in Ledge's players (player actions, 0.7.0)

Declare `"player-action"` in the manifest's `surfaces`, show the button, and answer its state per song:

```swift
let heart = PlayerAction("like", label: "Like", symbol: "heart", selectedSymbol: "heart.fill",
                         sources: ["com.spotify.client"])
handlers.activate = { AddOnSession.show(playerActions: [heart]) }
handlers.onPlayerAction = { request in
    guard let id = request.track.id else { return nil }        // nil: unknown, drawn dimmed
    if let liked = request.set { return try await setLiked(liked, id) }
    return try await isLiked(id)
}
```

- Ledge draws the button in the notch, menu bar, floating and lock screen players while a song from one of
  `sources` plays, and decides where it goes. Up to 4 actions per add-on.
- `request.set` is nil when Ledge asks the state, and the state the user chose when they press it. Answer the
  state after it. A press while the state is unknown opens your settings page instead.
- A settings row `.account("spotify", "Spotify", provider: "spotify")` shows Ledge's own sign-in for an account it
  manages, so users sign in from your page while the credentials stay in Ledge.

## A player menu and Playing Next (player extensions, 0.8.0)

Declare `"player"` in `surfaces` and say which players you cover:

```swift
AddOnSession.show(player: PlayerExtension(sources: ["com.apple.Music"],
                                          menu: PlayerMenu("playlists", title: "Add to Playlist", symbol: "text.badge.plus"),
                                          queue: true))
handlers.onPlayerMenu = { request in
    if let id = request.choose { try await add(to: id); return [] }   // the user picked an item
    return try await playlists().map { PlayerMenu.Item($0.id, title: $0.name) }
}
handlers.onPlayerQueue = { request in
    if let id = request.playNext { try await playNext(id) }           // the user picked an upcoming song
    return try await upcoming()                                         // [PlayerQueueEntry], up to 50
}
```

- The menu entry appears in the player's ••• menu and lists your items when it opens. Playing Next appears in the
  notch, menu bar and lock screen players; Ledge loads each entry's artwork from its https `artworkURL`, or by its
  Apple `storeID`.
- `show(player: nil)` removes both. Throw `AddOnError` from `onPlayerQueue` with a reason, and Ledge shows it in
  place of the list.

## Live activities beside the notch (0.10.0)

Declare `"activity"` in `surfaces`, then show the activities you have up; each send replaces the last:

```swift
AddOnSession.show(activities: [
    LiveActivity("countdown", symbol: "timer", text: "4:59", progress: .fraction(0.2), importance: .high)
])
AddOnSession.show(activities: [])                       // take them down
handlers.onActivityPlacement = { change in               // center, side, outranked, suppressed or idle
    if change.placement == .suppressed { stopSending() }
}
```

- Ledge's own activities (volume, charging, media…) always come first; yours takes the centre only when none of
  Ledge's is up, and otherwise a side pill or nothing. Up to two activities, 60 characters of text each.
- `lasts:` takes an activity down after that many seconds (1–600); without it, it stays until you take it down.
  Take it down as soon as it has nothing to say.
- Users can turn an add-on's activities off on its page; you're told `.suppressed`. `Examples/Timer` shows it all.

## The lock screen and the menu bar (0.11.0)

```swift
AddOnSession.show(lockScreenRow: LockScreenRow(symbol: "timer", label: "Timer", value: "4:59"))  // nil takes it down
AddOnSession.show(menuBarTiles: [MenuBarTile("toggle", symbol: "timer", title: "Start a timer", detail: "1 minute")])
handlers.onEvent = { event in
    if event.surface == Surface.menuBarTile, event.control == "toggle" { toggle() }
}
```

- Declare `"lock-screen-row"` and `"menu-bar-tile"` in `surfaces`. One lock screen pill per add-on (label up to 30
  characters, value up to 20), shown under the clock only while the Mac is locked; up to two menu bar tiles, as rows
  under Ledge's own in its menu bar panel.

## On iPhone (0.25.0)

Declare `"iphone"` beside `"widget"` and name a group, and the Ledge iPhone app shows your widget as a tile in its
Droplets tab, with no iPhone code of your own:

```json
"surfaces": ["widget", "iphone"],
"iphone": { "group": "mac-controls" }
```

- Groups, in the order the app shows them: `mac-controls` (runs on the Mac, controlled from the phone), `focus`,
  `glance` (status to read at a glance) and `notes`. A group the app doesn't know goes under More.
- The tile draws the widget's `compactContent` when it has one, about 168 points wide like a paired widget, and its
  `content` otherwise.
- Tapping the tile's header opens a large view with your notch page, or the full widget when you have no page, so
  rows that don't fit the tile are still reachable. It follows what you send while it's open.
- Buttons, sliders, lists, editors and header actions send the same events as on the Mac. Ledge forwards only
  controls in the widget or page screen it last received from you.
- The tile shows "Mac offline" while the phone isn't connected. Older Ledge versions ignore the `iphone` surface and
  field, so declaring them doesn't need a higher `kit.minAPI`.

## A page in the notch (0.12.0)

```swift
let list = PageScreen("list", title: "Notes",
    actions: [PageAction("new", symbol: "square.and.pencil", label: "New note")],
    content: .list(id: "notes", rows: [ListRow("n1", title: "Launch day", subtitle: "Beta 2 goes out", detail: "12:41 PM")]))
AddOnSession.show(notchPage: NotchPage(title: "Notes", symbol: "note.text", size: .medium, screen: list))  // nil takes it down

handlers.onEvent = { event in
    guard event.surface == Surface.notchPage else { return }
    if event.control == "notes", let id = event.item { openNote(id) }          // a row: the list's id, then the row's
    if event.control == PageScreen.backControl { showList() }
    if event.control == "body", case .ended(let markdown) = event.action { save(markdown) }
}
```

- Declare `"notch-page"` in `surfaces`. One page per add-on, with its icon in the pill under the open notch, after
  Ledge's Shelf, Clipboard and Widgets.
- The page shows one screen at a time. Send the next screen to move to it: Ledge slides forward when its `depth` is
  greater, back when it's less. A header can have a back button, a title or caption, and up to three buttons.
- Screens are made of a widget's parts plus `.list`, `.empty` and `.editor`. The editor's text is Markdown (bold,
  italic, headings, lists and checklists); it sends `.edited` as someone types and `.ended` when they leave it, and
  Ledge keeps their text if the screen is sent again meanwhile.
- Limits: 200 parts per screen, 100 rows per list, 3 header buttons, one editor of up to 50,000 characters.

## A terminal in the notch (0.18.0)

```swift
let terminal = AddOnTerminal()
var handlers = AddOnHandlers()
terminal.connect(&handlers)        // the person's login shell, started on Ledge's first size
exit(await AddOnSession.run(id: "terminal", handlers: handlers))
```

- Declare `"terminal"` in both `surfaces` and `capabilities`: the person approves an add-on that runs programs as
  them before it starts. Ledge never starts a program itself; it draws the screen and sends what's typed.
- What the person types arrives in `onTerminalInput`, in order. Write it to the program and nowhere else: never log,
  store or send it. `ledgekit lint` warns about a file that handles it and also logs or stores something.
- `onTerminalResize` brings the size in characters, first when the page first shows. `AddOnSession.terminal(output:)`
  sends what the program wrote, in order, split into 32 KB pieces; `show(terminal:)` sends the folder Ledge shows and
  opens in the person's terminal app, and whether the program is still running.
- `connect(_:start:)` takes a `start` to run something other than the login shell, or somewhere other than home.
  It starts the program again on the next key after it ends, and hangs it up when the add-on is turned off.
- Check it without Ledge: `{"type": "ls\n"}` script steps type into it, and the report's `terminal.output` is the
  screen as text.

## Good add-ons (0.13.0)

```swift
handlers.onVisibilityChange = { visibility in            // which of your surfaces are on screen
    if visibility.isVisible(Surface.notchPage) { await notes.reload() }
}
let folder = try await LedgeHost.dataFolder()            // your own files, kept through updates
try await LedgeHost.showPage()                           // just after a press, or for an .attention activity
try await LedgeHost.openSettings()                       // just after a press, for a "Set up" button
try await LedgeHost.holdOpen(true)                       // while something the user watches runs
```

- `showPage` and `holdOpen` need the `notch-control` capability. Ledge refuses `showPage` from a timer.
- `LiveActivity` gains `kind` (`.nowPlaying`, `.download`, `.recording`), which steps aside for Ledge's own of the
  same kind (placement `duplicatesBuiltIn`), and `accessibilityValue`. `.attention` sits above `.high`. A `.high`
  or `.attention` activity that says the same thing for half an hour is placed `stale` until it changes.
- A settings button can ask first: `.button(id, title, destructive: true, confirm: .init(...))`. A page can carry
  `keywords` for Ledge's Settings search.
- Since 0.34.0 a settings page can show numbers side by side (`.figures(id, [.init("Total words", "11")])`, up to
  four), a year of days as a shaded grid (`.activity(id, counts:, lastDay:)`), and a section `accessory`: a picker
  drawn as segments beside the section's title, like Overview | Activity.

## Implement a worker (protocol 1)

```swift
import LedgeKit

@main
struct Example {
    static func main() async {
        await AddOnWorker.run { request in
            // Validate your operation and inputs before performing an action.
            return AddOnResponse(value: request.liked ?? false)
        }
    }
}
```

This example demonstrates the transport. Ledge currently installs only the Spotify
Likes adapter. A different package cannot yet register player controls or settings.

The host writes one JSON request and closes stdin. The SDK reads at most 64 KiB
plus one byte to detect overflow, rejects malformed or incompatible requests,
invokes the handler and writes one JSON response. stdout is reserved for this
response. Use stderr for diagnostics and never log tokens or full requests.

The SDK returns a generic error for thrown handler errors to avoid disclosing
credentials. Provider-specific input validation remains the handler's responsibility.
The host owns deadlines and process termination. A blocked input or handler has
no independent worker timeout. Host output limits and lifecycle messages are pending.

## Package metadata

Use AddOnManifest's public initializer, call validate(), then JSONEncoder to
produce addon.json. Existing version-1 JSON without an icon remains compatible.

Required keys: id, version, protocolVersion, name, summary, description, author,
capabilities, executable. Optional icon points to Assets/<filename>.png.
The version format is three nonnegative decimal integers. Protocol version is 1.
The only currently supported capability is spotify-library. Empty capabilities
are valid metadata but do not add host functionality.

Validation throws ManifestValidationError with an invalid field, unsupported
protocol, or unsupported capability. New strict checks reject previously accepted
malformed versions, duplicate capabilities and blank author/name values.

## The ledgekit tool

Build it once from this repository and put it on your PATH:

```sh
swift build -c release
export PATH="$(swift build -c release --show-bin-path):$PATH"
```

Then, anywhere:

```sh
ledgekit new battery-cycles --widget --page   # a working add-on: package, tests, manifest, listing, icon
cd battery-cycles
swift test                                    # includes every surface checked against Ledge's limits
ledgekit build                                # .build/addons/<Name>.ledgeaddon, ad-hoc signed
ledgekit validate                             # what LedgeAddOns checks; --submit makes to-dos errors
ledgekit validate addon.json                  # the manifest alone
ledgekit check                                # runs it with no Ledge and reports what Ledge would make of it
ledgekit check --script steps.json --report report.json
```

`check` starts the built add-on with `LedgeKitHost`'s runtime, the one Ledge uses, reads every surface it sends
with the reader Ledge uses, and answers its calls to Ledge as Ledge would: allowed, or refused for a missing
capability or outside the moments Ledge allows. It names surfaces Ledge would refuse, ones declared and never sent,
and anything newer than `kit.minAPI`, and exits 1 if Ledge wouldn't run it as it is. A script is a JSON list of
steps: `{"wait": 1}`, `{"visible": ["notch-page"]}`, `{"press": "new", "screen": "list"}`,
`{"edit": "body", "text": "…"}`, `{"end": "body", "text": "…"}`, `{"toggle": "id", "on": "settings-page", "to": true}`,
`{"pick": "id", "value": "x"}` and `{"change": "id", "value": 0.5}`. Steps act on the notch page unless `on` says
otherwise.

In your own Ledge, with **Developer Mode** turned on (Settings, Add-on Store, ⋯, Developer Mode; it asks first and
turns off when Ledge quits):

```sh
ledgekit run                       # installs it without the trust prompt and says whether it started
ledgekit shots --out shots         # installs it, then Ledge draws each of its surfaces into PNGs
```

`shots` draws the notch page's current screen, each widget, the settings page, the lock screen pill and the menu bar
tiles exactly as Ledge draws them; live activities aren't drawn yet. Ledge listens on a socket in a folder only your
account can open, and only while developer mode is on.

## Submitting

```sh
ledgekit submit --print            # the checks, then what it would do and the pull request text
ledgekit submit                    # with the GitHub CLI: fork, branch, copy, validate, commit, push, open the PR
ledgekit submit --repo ~/LedgeAddOns   # or work in a LedgeAddOns checkout you already have
```

It runs `validate --submit`, the tests and `check` first, and stops at the first that fails. Then, on a branch
`add-<id>-<version>` from LedgeAddOns' `main`, it copies only what the Store takes into `add-ons/<id>/`, runs the
repository's `scripts/validate.py`, commits and pushes, and opens the pull request with the template filled in
from the manifest and the check. An update must raise `version`. Without the GitHub CLI it prints the link to open
the pull request yourself, with the description saved beside the checkout.

## With a coding agent

`ledgekit new` writes `AGENTS.md` (the brief: what an add-on is, the loop to run after every change, the rules),
`CLAUDE.md` and Cursor rules pointing to it, and `.mcp.json` wiring for `ledgekit mcp`, a Model Context Protocol
server whose tools are the loop: doctor, new, test, build, check (its JSON report), run, shots (the pictures
themselves), validate and docs. `ledgekit agent` writes them into an existing add-on. They stay on your Mac: the
scaffold's `.gitignore` lists them and LedgeAddOns refuses them. For Codex, register the server once:
`codex mcp add ledgekit -- $(which ledgekit) mcp`.

`LedgeKitHost` is also a library of its own: the runtime that runs an add-on, its session records and the package
reader, shared by Ledge and the checker.

`new` splits an add-on into `<Name>Core`, which holds its state and builds what Ledge draws, and the executable,
which only runs the session, so the surfaces are testable without Ledge. `validate` exits 0 when the folder is
valid, 1 when LedgeAddOns would refuse it. The host still checks the package's files and asks the user to trust it;
nothing here certifies an add-on.

To work on LedgeKit itself: `swift build` and `swift test` in this repository.

## Support and roadmap

Implemented: manifest authoring/validation, metadata validation CLI, bounded
version-1 input, worker dispatch, example Spotify integration.

Pending: generic package registry and contributions, persistent lifecycle,
capability-scoped host services, credential broker, sandbox enforcement,
CLI scaffolding/build/install, Playground and community publishing.

Version 1 supplies an access token to trusted native code. A subprocess is not a
sandbox. Keep this developer preview restricted to trusted code until sandboxing,
capability enforcement, lifecycle isolation and reviewed distribution are verified.

## Notification banners (0.2.0)

Version 0.2.0 adds the `notification-banners` capability and
`NotificationBannerRequest` / `NotificationBannerResponse` contracts. These are
separate from the unchanged Spotify transport. A consenting host supplies a title,
body and preview preference; the response limits text to 8,450 characters and
replaces the body with “New notification” when previews are off. Hosts enforce
request/response size limits, execution timeouts, local trust and lifecycle.
These APIs require SDK 0.2.0 or later. See the host's Notifications example
for the bounded one-request executable adapter.
