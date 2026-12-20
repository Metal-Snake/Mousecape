import Foundation
import Testing
import CapeKit
@testable import Mousecape

/// The order of themes sorted here (Installed, and MaCursor's gallery): by the value, those
/// without it last, ties by name.
@MainActor
struct GallerySortTests {
    private func theme(_ name: String, created: String?) throws -> GalleryTheme {
        GalleryTheme(id: .init(site: .maCursor, key: name), name: name, author: "",
                     created: try created.map { try Date("\($0)T00:00:00Z", strategy: .iso8601) }, files: [])
    }

    @Test func newestFirstUndatedLast() throws {
        let themes = [try theme("Blau", created: "2026-06-03"), try theme("Zed", created: nil),
                      try theme("Anya", created: "2026-06-03"), try theme("M3E", created: "2026-11-20"),
                      try theme("Alpha", created: nil)]
        #expect(CursorGallery.sorted(themes, by: .newest).map(\.name) == ["M3E", "Anya", "Blau", "Alpha", "Zed"])
        #expect(CursorGallery.sorted(themes, by: .name).map(\.name) == ["Alpha", "Anya", "Blau", "M3E", "Zed"])
    }

    /// MaCursor's gallery offers only the orders it has values for.
    @Test func maCursorOrders() {
        #expect(CursorGallery.maCursorSorts == [.newest, .name])
    }
}
