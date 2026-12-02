import Foundation
import Testing
@testable import LedgeKit

@Test func cameraNodeRoundTripsDefaultsToMirroredAndNeeds029() throws {
    #expect(PageCamera().mirrored)
    #expect(PageCamera().cameraID == nil)
    let node = PageNode.vstack(spacing: 8, children: [.camera(PageCamera(cameraID: "abc", mirrored: false))])
    try PageScreen("main", content: node).validate()
    #expect(try JSONDecoder().decode(PageNode.self, from: JSONEncoder().encode(node)) == node)
    #expect(node.hasCamera)
    #expect(!PageNode.display("1", tint: nil).hasCamera)
    #expect(AddOnCapability.known.contains(PageCamera.capability))
}

@Test func aScreenShowsAtMostOneCamera() {
    let two = PageNode.vstack(spacing: nil, children: [.camera(PageCamera()), .panel(.camera(PageCamera()))])
    #expect(throws: (any Error).self) { try PageScreen("main", content: two).validate() }
    let long = PageNode.camera(PageCamera(cameraID: String(repeating: "x", count: 257)))
    #expect(throws: (any Error).self) { try PageScreen("main", content: long).validate() }
}
