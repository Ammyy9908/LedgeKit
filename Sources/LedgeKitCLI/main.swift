import Foundation
import LedgeKit

// ledgekit: the add-on developer's tool. Each command is a function in its own file; this one only chooses.

let usage = """
ledgekit \(SessionProtocol.release): build Ledge add-ons

  ledgekit new <id> [--name "Name"] [--page] [--widget] [--activity] [--terminal] [--into <folder>]
      Writes a working add-on in a new folder: package, tests, manifest, listing, README, changelog, icon.
  ledgekit build [<folder>]
      Builds a .ledgeaddon you can load in Ledge (Settings, Add-on Store, Load Add-on…), ad-hoc signed.
  ledgekit validate [<folder> | <addon.json>] [--submit]
      Checks an add-on folder the way LedgeAddOns does, or just a manifest.
  ledgekit lint [<folder>] [--json]
      What review would send back, read from Sources/ with no build: print breaking the session, refusals ignored
      with try?, programs with no deadline, work while nothing is seen, secrets in settings, logged contents,
      home-folder paths. Each with file:line and what to do instead. // ledgekit:allow <rule> waives one line.
  ledgekit check [<folder> | <Name.ledgeaddon>] [--script steps.json] [--report report.json] [--deny hud,…|all]
                 [--no-build]
      Runs the add-on with no Ledge, the way Ledge would: every surface it sends checked as Ledge checks it,
      its calls to Ledge answered or refused, and a report of what Ledge would make of it.
      A script is a JSON list of steps, run in order. Each acts on the notch page unless "on" names a surface
      ("settings-page", "widget"); "screen" and "item" say which screen and row:
        {"wait": 1}  {"visible": ["widget"]}  {"press": "refresh", "on": "widget"}  {"edit": "body", "text": "…"}
        {"end": "body", "text": "…"}  {"toggle": "sounds", "to": true}  {"pick": "units", "value": "c"}  {"change": "volume", "value": 0.5}
        {"tool": "add_note", "arguments": {"text": "…"}}: an AI app's call, arguments checked as Ledge checks them
        {"picked": "heart", "section": "recents"}: the person picks an item from the add-on's picker
        {"share": ["/path/a.png"], "destination": "pixel"}: the person shares files from the shelf, or drops them on a row
        {"links": ["https://example.com"]}: the person drops web links on the notch for the add-on
        {"key": "space"}: the person presses and lets go of a key (space, return, delete, modifier, click or other) in any app
        {"type": "ls\\n"}: typed into the add-on's terminal (a newline is Return); the report's terminal.output has the screen
      With no script it waits, shows every declared surface, waits, then hides them.
      --deny turns capabilities off, as a person can in Ledge: calls that need them are refused, which isn't a
      problem, but the add-on must keep running and say what it can't do. The report keeps the last version of each
      surface Ledge took, as surfaces[].last: what a person would see.
  ledgekit run [<folder> | <Name.ledgeaddon>] [--no-build]
      Installs it in your Ledge and says whether it started. Needs Ledge's Developer Mode (Add-on Store, ⋯).
  ledgekit shots [<folder> | <Name.ledgeaddon>] [--out shots] [--shape notch,pill] [--width compact,regular,large]
                [--no-build] [--no-install]
      Installs it, then has Ledge draw each of its surfaces into PNGs, exactly as Ledge draws them: the notch page and
      widgets at every notch width, on a display with a notch and one where Ledge is a pill (name@shape-width.png),
      and live activities beside the notch, as the pill and below the notch (name@shape.png). Look at the narrowest.
  ledgekit submit [<folder>] [--print] [--repo <LedgeAddOns checkout>]
      Checks it the way review will, then opens a pull request adding it to LedgeAddOns. --print only shows what.
  ledgekit update [<folder>] [--raise]
      Moves the add-on to this ledgekit's LedgeKit (\(SessionProtocol.release)): Package.swift's pin and Package.resolved.
      kit.minAPI stays, so it keeps running in older Ledge; --raise moves it to \(SessionProtocol.apiLevel) too, for when
      the add-on uses something new.
  ledgekit agent [<folder>] [--force]
      Writes AGENTS.md, CLAUDE.md, Cursor rules and the MCP wiring, so a coding agent knows the rules and the loop.
  ledgekit mcp [--package <folder>]
      A Model Context Protocol server on stdio: the loop above as tools for Claude Code, Codex or Cursor.
  ledgekit version
      The LedgeKit this tool belongs to.

"""

var arguments = Array(CommandLine.arguments.dropFirst())
guard let command = arguments.first else {
    print(usage, terminator: "")
    exit(0)
}
arguments.removeFirst()

do {
    switch command {
    case "new": try newAddOn(arguments)
    case "build": try build(arguments)
    case "validate": exit(try validate(arguments) ? 0 : 1)
    case "check": exit(try await check(arguments) ? 0 : 1)
    case "run": try runInLedge(arguments)
    case "shots": try shots(arguments)
    case "agent": try agent(arguments)
    case "update": try update(arguments)
    case "lint": exit(try lint(arguments) ? 0 : 1)
    case "submit": try await submit(arguments)
    case "mcp": mcp(arguments)
    case "version", "--version": print(SessionProtocol.release)
    case "help", "--help", "-h": print(usage, terminator: "")
    default:
        fail("Unknown command \(command).\n\n" + usage)
    }
} catch let error as CLIError {
    fail(error.message)
} catch {
    fail(String(describing: error))
}
