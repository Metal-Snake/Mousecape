import Testing
import CapeKit
@testable import Mousecape

/// Which cape is selected after one is moved to the Trash.
@MainActor struct SelectionTests {
    private let capes = ["a", "b", "c"].map { Cape(identifier: "local.\($0)", name: $0, author: "") }

    @Test func selectsTheNextOne() {
        // "b" went from the middle: "c" moved up into its place.
        #expect(AppModel.neighbour(at: 1, in: [capes[0], capes[2]])?.name == "c")
        // The first went: the new first.
        #expect(AppModel.neighbour(at: 0, in: [capes[1], capes[2]])?.name == "b")
    }

    @Test func selectsThePreviousOneAfterTheLast() {
        #expect(AppModel.neighbour(at: 2, in: [capes[0], capes[1]])?.name == "b")
    }

    @Test func handlesAnEmptyLibraryAndUnknownPositions() {
        #expect(AppModel.neighbour(at: 0, in: []) == nil)
        #expect(AppModel.neighbour(at: nil, in: capes)?.name == "a")
    }
}
