import AppKit
import Testing
import CapeKit
import MousecloakCore
import TestSupport

/// CapeKit predicts what the engine does; these keep the two in step.
@Test func pointerListMatchesEngine() {
    let engine = Set((MCPointerCursorIdentifiers() as? [String]) ?? [])
    #expect(!engine.isEmpty)
    #expect(CursorNames.pointers == engine)
}

/// Every named cursor, variants and core cursors 0 and 1 included: the engine and CapeKit
/// agree on which ones left-handed mode mirrors.
@Test(arguments: CursorNames.all.keys.sorted())
func pointerRuleMatchesEngine(identifier: String) {
    #expect(MCCursorIsPointer(identifier) == CursorNames.isPointer(identifier))
}

/// Hot spots around the edges of the rule: left third, middle, right part, lower half.
@Test(arguments: [(1.0, 1.0), (8.0, 1.0), (9.6, 1.0), (9.7, 2.0), (15.0, 0.0), (15.0, 7.9), (15.0, 8.0), (15.0, 15.0)])
func leftHandedArrowRuleMatchesEngine(x: Double, y: Double) {
    let arrow = CapeCursor(identifier: "com.apple.coregraphics.Arrow", frameCount: 1, hotSpot: CGPoint(x: x, y: y),
                           size: CGSize(width: 16, height: 16), representations: [])
    #expect(MCHotSpotIsLeftHanded(x, y, 16, 16) == arrow.pointsLikeLeftHandedArrow)
    let cape = Cape(identifier: "test", name: "T", author: "", cursors: [arrow])
    let cursors = cape.propertyList["Cursors"] as? [String: Any] ?? [:]
    #expect(MCCapeIsDrawnLeftHanded(cursors) == cape.isDrawnLeftHanded)
}

@Test func imageSizeLimitMatchesEngine() {
    #expect(Int(MCMaximumImagePixels) == CursorSheet.maximumPixels)
}

@Test func coreAliasesMatchEngine() {
    for (alias, base) in CursorNames.coreAliases {
        #expect(MCBaseCursorForCoreAlias(alias) == base)
    }
    #expect(MCBaseCursorForCoreAlias("com.apple.cursor.2") == nil)
}

@Test(arguments: ["local.ArakiCC.Kiriko", "With Spaces", "a..b", "a~b", "../../Evil", "a/b", ".hidden", "", "a:b",
                  "~/Documents", "~", "~Documents",
                  "back\\slash", "line\nbreak", String(repeating: "x", count: 201)])
func identifierRuleMatchesEngine(identifier: String) {
    #expect(MCIsSafeIdentifier(identifier) == Cape.isValidIdentifier(identifier))
}

/// Durations in seconds, as cape files store them.
private let timingCases: [[Double]] = [
    [2.0 / 60, 4.0 / 60, 2.0 / 60],                                     // exact, in jiffies
    [0.04, 0.08],                                                       // exact, in milliseconds
    [1.0 / 60, 40.0 / 60],                                              // sampled
    Array(repeating: 0.1, count: 10) + Array(repeating: 0.01, count: 20),
    [0.033, 0.017, 0.1, 0.25, 0.005],
    [0.005, 0.5],                                                       // exact but too short: sampled
    [1e300, 2.0 / 60],                                                  // once overflowed the frame count
    [2.0 / 60, .infinity], [5_000, 7_200], [1e300, 1e300],              // longer than a frame counts
    [0.1, .nan], [0.1, 0], [0.1, -1],                                   // unusable: no frames
    [0.165, 0.08, 0.085, 0.6, 0.35],                                    // a long loop, fewer slots than the limit
]

@Test(arguments: timingCases, [CapeCursor.maximumFrameCount, 40, CapeCursor.longAnimationFrameLimit])
func framesByTimeMatchesEngine(durations: [Double], limit: Int) {
    var indices = [UInt](repeating: 0, count: limit)
    var duration: CGFloat = 0
    let count = Int(MCFramesByTime(durations, &indices, &duration, UInt(limit)))
    let expected = FrameSelection.byTime(durations: durations, count: limit)
    let frames: [Int] = indices[..<count].map { Int($0) }
    #expect(frames == expected.frames)
    if frames.isEmpty { return }        // the engine sets no duration then
    #expect(abs(Double(duration) - expected.duration) < 1e-9)
}

@Test func longAnimationLimitsMatchEngine() {
    #expect(Int(MCMaxFrameCount) == CapeCursor.maximumFrameCount)
    #expect(Int(MCMaxLongFrameCount) == CapeCursor.longAnimationFrameLimit)
    #expect(Int(MCMaxLongAnimationPixels) == CapeCursor.longAnimationPixelLimit)
}

/// Pixels per frame from tiny cursors to huge ones, around where the pixel limit starts to
/// bite (65,536 pixels per frame allow 256 frames, 699,051 only 24).
@Test(arguments: [0, 1, 1_024, 65_536, 65_537, 133_000, 699_050, 699_051, 699_052, 10_000_000], [false, true])
func frameLimitMatchesEngine(pixelsPerFrame: Int, longAnimations: Bool) {
    #expect(Int(MCFrameLimit(UInt(pixelsPerFrame), longAnimations))
            == CapeCursor.frameLimit(pixelsPerFrame: pixelsPerFrame, longAnimations: longAnimations))
}

/// Whether a mirrored animation plays backwards: every animated cursor unless it says no.
@Test(arguments: [(1, nil), (1, true), (3, nil), (3, true), (3, false), (2, false)] as [(Int, Bool?)])
func reverseRuleMatchesEngine(frames: Int, flag: Bool?) {
    var cursor = CapeCursor(identifier: "com.apple.cursor.4", frameCount: frames, size: CGSize(width: 16, height: 16),
                            representations: [])
    cursor.reverseWhenMirrored = flag
    let cape = Cape(identifier: "test", name: "T", author: "", cursors: [cursor])
    let dict = (cape.propertyList["Cursors"] as? [String: Any])?[cursor.identifier] as? [String: Any] ?? [:]
    #expect(MCReversesWhenMirrored(dict) == cursor.reversesWhenMirrored)
}

// MARK: - Hostile capes

/// One cursor of a cape file that both sides accept, for the tests to break.
private func cursorEntry(_ changes: [String: Any] = [:]) -> [String: Any] {
    let entry: [String: Any] = [
        "FrameCount": 2, "FrameDuration": 0.1, "HotSpotX": 1, "HotSpotY": 1, "PointsWide": 8, "PointsHigh": 8,
        "Representations": [pngImage(width: 8, height: 16)],
    ]
    return entry.merging(changes) { _, new in new }
}

private func capeKitAccepts(_ name: String, _ entry: Any) -> Bool {
    (try? Cape(propertyList: ["Identifier": "test", "Cursors": [name: entry]])) != nil
}

/// Values out of range, some of which crashed the app or overflowed a buffer in the engine.
private let changedValues: [(key: String, value: Double, accepted: Bool)] = [
    ("FrameCount", 2, true), ("FrameCount", 0, true), ("FrameCount", -1, true),      // still cursors
    ("FrameCount", 1e300, false), ("FrameCount", 0x1p61, false), ("FrameCount", .infinity, false), ("FrameCount", .nan, false),
    ("PointsWide", 4096, true), ("PointsWide", 4097, false), ("PointsWide", 0, false), ("PointsHigh", -8, false),
    ("PointsHigh", .infinity, false), ("PointsHigh", .nan, false),
    ("HotSpotX", -1, true), ("HotSpotX", 1e300, false), ("HotSpotY", .nan, false), ("LeftHandedHotSpotX", .infinity, false),
    ("FrameDuration", 0, true), ("FrameDuration", .infinity, false), ("FrameDuration", .nan, false),
]

@Test(arguments: changedValues.indices)
func numberLimitsMatchEngine(index: Int) {
    let (key, value, accepted) = changedValues[index]
    let entry = cursorEntry([key: value])
    #expect((MCCursorProblem("com.apple.cursor.4", entry) == nil) == accepted, "engine: \(key) \(value)")
    #expect(capeKitAccepts("com.apple.cursor.4", entry) == accepted, "CapeKit: \(key) \(value)")
}

@Test func pointLimitMatchesEngine() {
    #expect(MCMaximumPoints == CapeCursor.maximumPoints)
}

/// A cape must not register cursors under the names of the engine's backups.
@Test(arguments: [("com.alexzielenski.mousecape.com.apple.coregraphics.Arrow", true), ("com.alexzielenski.mousecape.", true),
                  ("com.alexzielenski.other", false), ("com.apple.coregraphics.Arrow", false)])
func reservedNamesMatchEngine(name: String, reserved: Bool) {
    #expect(MCIsReservedCursorName(name) == reserved)
    #expect(CapeCursor.isReservedIdentifier(name) == reserved)
    #expect((MCCursorProblem(name, cursorEntry()) != nil) == reserved)
    #expect(capeKitAccepts(name, cursorEntry()) == !reserved)
}

/// Wrong types and unusable images, which made the engine throw or take gigabytes.
@Test func engineRefusesBrokenCursors() {
    let name = "com.apple.cursor.4", image = pngImage(width: 8, height: 16)
    #expect(MCCursorProblem(name, cursorEntry()) == nil)
    #expect(MCCursorProblem(name, "text") != nil)
    #expect(MCCursorProblem("../x", cursorEntry()) != nil)
    let broken: [[String: Any]] = [
        ["FrameCount": "2"], ["PointsWide": "8"], ["HotSpotX": [1]],
        ["Representations": "text"], ["Representations": [Any]()], ["Representations": ["text"]],
        ["Representations": [Data("no image".utf8)]], ["Representations": [image, Data()]],
        ["Representations": Array(repeating: image, count: 65)],
        ["FrameCount": 17],                                              // more frames than rows
        ["LeftHandedRepresentations": [Data("no image".utf8)]],
    ]
    for changes in broken {
        #expect(MCCursorProblem(name, cursorEntry(changes)) != nil, "\(changes.keys)")
    }
}

/// An empty grey PNG: small as a file, however many pixels it has.
private func greyImage(width: Int, height: Int) -> Data {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    return NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
}

@Test func engineRefusesImagesOverTheLimit() {
    let name = "com.apple.cursor.4"
    let large = greyImage(width: 7_100, height: 7_100), fitting = greyImage(width: 700, height: 700)
    #expect(MCImagePixelSize(large) == CGSize(width: 7_100, height: 7_100))
    #expect(MCCursorProblem(name, cursorEntry(["Representations": [large]])) == "an image is too large")
    #expect(MCCursorProblem(name, cursorEntry(["Representations": [fitting]])) == nil)
}
