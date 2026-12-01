import Foundation

/// Lid Fold: as a MacBook's lid closes, its screen folds up into the top edge, and back down as it opens.
/// Needs LedgeKit 0.28.0 and a MacBook with a readable lid angle sensor.
/// Ledge reads the sensor, captures the screen and draws the fold; the add-on only picks the options and never sees
/// the screen. Ledge drops the options when the session ends or the capability is revoked, which stops the fold.
public struct LidFold: Codable, Sendable, Equatable {
    public static let capability = "lid-fold"

    /// How fast a fold that plays on its own runs.
    public enum Tempo: String, Codable, Sendable, CaseIterable {
        /// The pace of Apple's iPhone Duo animation.
        case duo
        case brisk
        case quick
    }

    /// Whether the fold tracks the hinge as the lid moves. Off plays it on its own at `tempo` once the lid starts closing.
    public var followsLid: Bool
    public var tempo: Tempo

    public init(followsLid: Bool = true, tempo: Tempo = .duo) {
        self.followsLid = followsLid
        self.tempo = tempo
    }
}

extension LedgeHost.Method {
    public static let configureLidFold = "ledge.lidFold.configure"
    public static let playLidFold = "ledge.lidFold.play"
}

extension LedgeHost {
    /// Turns the fold on with these options, or off with nil. Requires `lid-fold`. Refused on a Mac without a
    /// readable lid angle sensor, so catch the error and say so on the page. Ledge needs Screen Recording to show the
    /// fold; without it the lid closes as usual.
    public static func configureLidFold(_ options: LidFold?) async throws {
        let value = try options.map { try JSONValue(encoding: $0) } ?? .null
        _ = try await call(Method.configureLidFold, ["options": value])
    }

    /// Plays the whole fold once, folding away and coming back, so the person can see it without closing the lid.
    /// Requires `lid-fold` and a recent explicit user action, such as a Play button on the add-on's page.
    public static func playLidFold(_ tempo: LidFold.Tempo) async throws {
        _ = try await call(Method.playLidFold, ["tempo": .string(tempo.rawValue)])
    }
}
