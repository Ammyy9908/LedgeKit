import Foundation

/// A live camera preview on a page, like a mirror for checking how you look. Needs LedgeKit 0.29.0 and `camera`.
/// Ledge owns the camera: the add-on never receives a frame and nothing is recorded. The preview starts off and the
/// camera comes on only when the person presses Start Camera on it; it turns off when the page or notch closes, the
/// Mac locks or sleeps, or the add-on stops. Redrawing the same screen keeps a live preview running.
public struct PageCamera: Codable, Sendable, Equatable {
    public static let capability = "camera"

    /// The camera to show, an id from ``LedgeHost/cameras()``. Nil, or one that's no longer connected, is the camera
    /// macOS prefers, which follows Continuity Camera.
    public var cameraID: String?
    /// Mirrored is how people are used to seeing themselves; not mirrored is how others on a call see them.
    public var mirrored: Bool

    public init(cameraID: String? = nil, mirrored: Bool = true) {
        self.cameraID = cameraID
        self.mirrored = mirrored
    }
}

/// A camera connected to the Mac: built in, plugged in, or an iPhone through Continuity Camera.
public struct CameraDevice: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    /// Its name, such as "MacBook Air Camera".
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

extension LedgeHost.Method {
    public static let cameras = "ledge.camera.list"
}

extension LedgeHost {
    /// The cameras a ``PageCamera`` can show, for a choice in the add-on's settings. Requires `camera`. Listing them
    /// doesn't turn any camera on or ask for camera access.
    public static func cameras() async throws -> [CameraDevice] {
        try await call(Method.cameras, [:]).decode([CameraDevice].self)
    }
}

extension PageNode {
    /// Whether the node shows a camera, which needs 0.29.0 and `camera`.
    public var hasCamera: Bool {
        switch self {
        case .camera: true
        case .panel(let child): child.hasCamera
        case .vstack(_, let children), .hstack(_, let children): children.contains(where: \.hasCamera)
        default: false
        }
    }
}
