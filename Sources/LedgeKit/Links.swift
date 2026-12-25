import Foundation

// Links and tiles (LedgeKit 0.38.0), for add-ons that keep things to open, such as bookmarks.
//
// The person drags a web link, or a saved link file (.webloc or .url), onto the notch. Ledge offers each running
// add-on that has the `shared-links` capability as a place to drop it, by the add-on's name, hands the links over in
// `AddOnHandlers.onLinks`, then opens the add-on's notch page. Ledge reads link files itself, so the add-on never gets
// a file.

extension Surface {
    /// Web links the person drops on the notch for the add-on. Needs 0.38.0.
    public static let sharedLinksCapability = "shared-links"
    /// Ledge hands the add-on dropped links, as `SharedLinks`.
    public static let linksMethod = "ledge.links"
    public static let maximumSharedLinks = 50
    public static let maximumLinkLength = 4096

    public static let maximumTiles = 100
    public static let maximumTileMenu = 8
    /// A tile's picture is smaller than other page images, so a full page still fits in one message.
    public static let maximumTileImageBytes = 6144
}

/// A web link the person dropped.
public struct SharedLink: Codable, Sendable, Equatable {
    /// http or https, as it was dropped: tracking parameters and all.
    public var url: URL
    /// What the app it came from calls it, such as the page's title. Nil when it didn't say.
    public var title: String?

    public init(url: URL, title: String? = nil) {
        self.url = url
        self.title = title
    }
}

/// The links in one drop, 1 to ``Surface/maximumSharedLinks``.
public struct SharedLinks: Codable, Sendable, Equatable {
    public var links: [SharedLink]

    public init(_ links: [SharedLink]) { self.links = links }

    public func validate() throws {
        guard (1...Surface.maximumSharedLinks).contains(links.count), links.allSatisfy({
            ["http", "https"].contains($0.url.scheme?.lowercased()) && $0.url.host?.isEmpty == false
                && $0.url.absoluteString.count <= Surface.maximumLinkLength && ($0.title?.count ?? 0) <= Surface.maximumText
        }) else { throw SurfaceValidationError.invalid("shared links: 1 to \(Surface.maximumSharedLinks) web addresses") }
    }
}

/// A card in `PageNode.tiles`: a picture or symbol over a short name.
public struct PageTile: Codable, Sendable, Equatable {
    public var id: String
    /// Up to 60 characters; Ledge cuts what doesn't fit.
    public var title: String
    /// A PNG up to ``Surface/maximumTileImageBytes``, such as a site's icon; it wins over `symbol`.
    public var image: Data?
    /// An SF Symbol when there's no image. With neither, Ledge draws the title's first letter.
    public var symbol: String?
    /// The full story for the tooltip and VoiceOver, such as "figma.com, in Design". Up to 200 characters.
    public var detail: String?
    /// What a right-click on the tile offers, and VoiceOver's actions menu: up to ``Surface/maximumTileMenu``.
    /// Choosing one sends `pressed` with the action's id as `control` and the tile's id as `item`. Tiles may use the
    /// same ids. `selected` ticks an item; `tint` is ignored.
    public var menu: [PageAction]?

    public init(_ id: String, title: String, image: Data? = nil, symbol: String? = nil, detail: String? = nil, menu: [PageAction] = []) {
        self.id = id
        self.title = title
        self.image = image
        self.symbol = symbol
        self.detail = detail
        self.menu = menu.isEmpty ? nil : menu
    }
}

/// A one-line search field across the page. Sends `edited` as the person types, `pressed` on Return and `ended` when
/// it loses the keyboard, all with `id`. While they type, Ledge keeps the field and its text and updates only the
/// screen's header and tiles, so answer `edited` by sending the same screen with fewer tiles, and say what's wrong with
/// what they typed in the header's caption. With another `symbol` it takes any one line, such as a link or a name.
public struct PageSearch: Codable, Sendable, Equatable {
    public var id: String
    public var text: String
    /// Up to 60 characters, such as "Search bookmarks".
    public var placeholder: String
    /// Takes the keyboard when it appears.
    public var autofocus: Bool
    /// An SF Symbol in place of the magnifying glass, such as "link".
    public var symbol: String?

    public init(_ id: String, text: String, placeholder: String, autofocus: Bool = false, symbol: String? = nil) {
        self.id = id
        self.text = text
        self.placeholder = placeholder
        self.autofocus = autofocus
        self.symbol = symbol
    }
}

extension PageTile {
    func validate() throws {
        guard !id.isEmpty, id.count <= 128 else { throw SurfaceValidationError.invalid("tile id") }
        guard !title.isEmpty, title.count <= 60, (detail?.count ?? 0) <= 200, (symbol?.count ?? 0) <= 100
        else { throw SurfaceValidationError.invalid("text of tile \(id)") }
        if let image {
            guard image.count <= Surface.maximumTileImageBytes else {
                throw SurfaceValidationError.tooLarge("image of tile \(id) over \(Surface.maximumTileImageBytes) bytes")
            }
            guard image.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else {
                throw SurfaceValidationError.invalid("image of tile \(id), which isn't a PNG")
            }
        }
        let menu = menu ?? []
        guard menu.count <= Surface.maximumTileMenu, Set(menu.map(\.id)).count == menu.count,
              menu.allSatisfy({ !$0.id.isEmpty && $0.id.count <= 128 && !$0.label.isEmpty && $0.label.count <= 60 && $0.symbol.count <= 100 })
        else { throw SurfaceValidationError.invalid("menu of tile \(id)") }
    }
}

extension PageNode {
    /// Every tile in the node, however deep.
    public var tiles: [PageTile] {
        switch self {
        case .tiles(_, _, let tiles, _): tiles
        case .panel(let child): child.tiles
        case .vstack(_, let children), .hstack(_, let children): children.flatMap(\.tiles)
        default: []
        }
    }

    /// Whether the node uses 0.38.0 parts: tiles or a search field.
    public var needsTilesOrSearch: Bool {
        switch self {
        case .tiles, .search: true
        case .panel(let child): child.needsTilesOrSearch
        case .vstack(_, let children), .hstack(_, let children): children.contains(where: \.needsTilesOrSearch)
        default: false
        }
    }
}
