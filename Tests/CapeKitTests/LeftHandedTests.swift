import AppKit
import Testing
import TestSupport
@testable import CapeKit

/// A sheet of `frames` frames, `side` pixels square, each with its left `filled` columns red.
private func sheet(side: Int, frames: Int = 1, filled: Int) throws -> Data {
    pngImage(width: side, height: side * frames) { context in
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: filled, height: side * frames))
    }
}

private func alpha(_ png: Data, x: Int, y: Int) throws -> Int {
    let rep = try #require(NSBitmapImageRep(data: png))
    var pixel = [Int](repeating: 0, count: rep.samplesPerPixel)
    rep.getPixel(&pixel, atX: x, y: y)
    return pixel[3]
}

private func cursor(_ identifier: String, hotSpot: CGPoint = CGPoint(x: 1, y: 1), frames: Int = 1) throws -> CapeCursor {
    CapeCursor(identifier: identifier, frameCount: frames, hotSpot: hotSpot, size: CGSize(width: 16, height: 16),
               representations: [try sheet(side: 16, frames: frames, filled: 4), try sheet(side: 32, frames: frames, filled: 8)])
}

@Test func keepsUnknownKeys() throws {
    var plist = try Cape(identifier: "test", name: "T", author: "",
                         cursors: [cursor("com.apple.coregraphics.Arrow")]).propertyList
    plist["FutureCapeKey"] = "kept"
    var cursors = try #require(plist["Cursors"] as? [String: Any])
    var arrow = try #require(cursors["com.apple.coregraphics.Arrow"] as? [String: Any])
    arrow["FutureCursorKey"] = 42
    cursors["com.apple.coregraphics.Arrow"] = arrow
    plist["Cursors"] = cursors

    var cape = try Cape(propertyList: plist)
    cape.name = "Edited"                                         // our editor saves it again
    let saved = try Cape(propertyListData: cape.propertyListData()).propertyList
    #expect(saved["FutureCapeKey"] as? String == "kept")
    #expect(saved["CapeName"] as? String == "Edited")
    let savedArrow = try #require((saved["Cursors"] as? [String: Any])?["com.apple.coregraphics.Arrow"] as? [String: Any])
    #expect(savedArrow["FutureCursorKey"] as? Int == 42)
}

@Test func roundTripsLeftHandedKeys() throws {
    var arrow = try cursor("com.apple.coregraphics.Arrow")
    arrow.mirrorForLeftHanded = false
    var ibeam = try cursor("com.apple.coregraphics.IBeam")
    ibeam.leftHandedRepresentations = [try sheet(side: 16, filled: 2)]
    ibeam.leftHandedHotSpot = CGPoint(x: 9, y: 2)
    let cape = Cape(identifier: "test", name: "T", author: "", cursors: [arrow, ibeam])
    let copy = try Cape(propertyListData: cape.propertyListData())
    #expect(copy.cursors.map(\.mirrorForLeftHanded) == [false, nil])
    #expect(copy.cursors[1].leftHandedRepresentations == ibeam.leftHandedRepresentations)
    #expect(copy.cursors[1].leftHandedHotSpot == CGPoint(x: 9, y: 2))
    #expect(copy == cape)
}

@Test func decidesLeftHandedLook() throws {
    #expect(try cursor("com.apple.coregraphics.Arrow").leftHandedLook == .mirrored)      // a pointer
    #expect(try cursor("com.apple.coregraphics.ArrowS").leftHandedLook == .mirrored)     // its variant
    #expect(try cursor("com.apple.coregraphics.IBeam").leftHandedLook == .unchanged)
    var ibeam = try cursor("com.apple.coregraphics.IBeam")
    ibeam.mirrorForLeftHanded = true
    #expect(ibeam.leftHandedLook == .mirrored)
    var arrow = try cursor("com.apple.coregraphics.Arrow")
    arrow.mirrorForLeftHanded = false
    #expect(arrow.leftHandedLook == .unchanged)
    let mirrored = arrow.useMirroredImagesAsLeftHanded()
    #expect(mirrored)
    #expect(arrow.leftHandedLook == .ownImages)
}

@Test func mirrorsImagesAndHotSpot() throws {
    let arrow = try cursor("com.apple.coregraphics.Arrow", hotSpot: CGPoint(x: 2, y: 3))
    let mirrored = try #require(arrow.mirroredRepresentations())
    // Red on the left becomes red on the right, at every scale.
    #expect(try alpha(mirrored[0], x: 0, y: 5) == 0 && alpha(mirrored[0], x: 15, y: 5) == 255)
    #expect(try alpha(mirrored[1], x: 0, y: 5) == 0 && alpha(mirrored[1], x: 31, y: 5) == 255)
    #expect(arrow.mirroredHotSpot == CGPoint(x: 13, y: 3))           // as the engine computes it
    let left = try #require(arrow.leftHanded)
    #expect(left.representations == mirrored && left.hotSpot == CGPoint(x: 13, y: 3))
}

@Test func keepingFramesAppliesToLeftHandedImages() throws {
    var arrow = try cursor("com.apple.coregraphics.Arrow", frames: 4)
    let mirrored = arrow.useMirroredImagesAsLeftHanded()
    #expect(mirrored)
    let kept = try #require(arrow.keepingFrames([0, 2], frameDuration: 0.2))
    #expect(kept.leftHandedRepresentations.count == 2)
    #expect(kept.problems.isEmpty)
}

@Test func flagsLeftHandedImagesThatDontFit() throws {
    var arrow = try cursor("com.apple.coregraphics.Arrow")
    // 20 pixels wide is 1.25x, which macOS takes, but then a frame is 20 pixels high, not 40.
    arrow.leftHandedRepresentations = [pngImage(width: 20, height: 40)]
    #expect(arrow.problems.contains(.leftHandedImageDoesNotFit(CGSize(width: 20, height: 40))))
}

@Test func findsArrowLikeCursorsLeftUnmirrored() throws {
    // Kiriko style: the I-beam is an arrow with its hot spot at the top left.
    var cape = Cape(identifier: "test", name: "T", author: "", cursors: [
        try cursor("com.apple.coregraphics.Arrow"),
        try cursor("com.apple.coregraphics.IBeam", hotSpot: CGPoint(x: 1, y: 1)),
        try cursor("com.apple.cursor.7", hotSpot: CGPoint(x: 8, y: 8)),                  // crosshair: centred
        try cursor("com.apple.cursor.33", hotSpot: CGPoint(x: 1, y: 1)),                 // Resize Northwest: a direction
    ])
    #expect(cape.unevenMirroring == ["com.apple.coregraphics.IBeam": .notMirroredLikeArrow])
    cape.cursors[1].mirrorForLeftHanded = true
    #expect(cape.unevenMirroring.isEmpty)
    // A variant takes its base's setting, as in the engine.
    cape.cursors.append(try cursor("com.apple.coregraphics.IBeamS", hotSpot: CGPoint(x: 1, y: 1)))
    #expect(cape.unevenMirroring.isEmpty)
    cape.cursors.append(try cursor("com.apple.cursor.1", hotSpot: CGPoint(x: 1, y: 1)))   // so does core cursor 1
    #expect(cape.unevenMirroring.isEmpty)
    // Nothing to say when the arrow isn't mirrored either.
    cape.cursors[1].mirrorForLeftHanded = nil
    cape.cursors[0].mirrorForLeftHanded = false
    #expect(cape.unevenMirroring.isEmpty)
}

/// A cape whose arrow points to the top right is drawn for the left hand: left-handed mode
/// leaves its pointers as they are, unless a cursor asks to be mirrored.
@Test func capesDrawnForTheLeftHandAreNotMirroredBack() throws {
    var cape = Cape(identifier: "test", name: "T", author: "", cursors: [
        try cursor("com.apple.coregraphics.Arrow", hotSpot: CGPoint(x: 14, y: 1)),
        try cursor("com.apple.coregraphics.Wait", hotSpot: CGPoint(x: 14, y: 1)),
        try cursor("com.apple.coregraphics.ArrowS", hotSpot: CGPoint(x: 14, y: 1)),
    ])
    #expect(cape.isDrawnLeftHanded)
    #expect(cape.cursors.allSatisfy { cape.leftHandedLook(of: $0) == .unchanged })
    #expect(cape.unevenMirroring.isEmpty)
    cape.cursors[1].mirrorForLeftHanded = true                                      // its own say still counts
    #expect(cape.leftHandedLook(of: cape.cursors[1]) == .mirrored)
    // The arrow decides: pointing to the top left (or straight up), the cape is right-handed.
    for x in [1.0, 7.5] {
        cape.cursors[0].hotSpot.x = x
        #expect(!cape.isDrawnLeftHanded)
        #expect(cape.leftHandedLook(of: cape.cursors[0]) == .mirrored)
    }
}

/// The cursors as the library shows them in left-handed mode: by the cape's rules, so a
/// variant follows its base and a cape drawn for the left hand stays as it is.
@Test func showsCursorsAsLeftHandedModeApplies() throws {
    var cape = Cape(identifier: "test", name: "T", author: "", cursors: [
        try cursor("com.apple.coregraphics.Arrow"),
        try cursor("com.apple.coregraphics.IBeam"),
        try cursor("com.apple.coregraphics.IBeamS"),
    ])
    cape.cursors[1].mirrorForLeftHanded = true
    let arrow = try #require(cape.leftHanded(cape.cursors[0]))
    #expect(arrow.hotSpot == CGPoint(x: 14, y: 1))                       // mirrored
    #expect(try alpha(arrow.representations[0], x: 15, y: 0) > 0)
    #expect(try alpha(arrow.representations[0], x: 0, y: 0) == 0)
    // IBeamS has no setting of its own and takes IBeam's Mirror.
    #expect(cape.leftHanded(cape.cursors[2])?.hotSpot == CGPoint(x: 14, y: 1))
    #expect(cape.cursors[2].leftHanded(inLeftHandedCape: false)?.hotSpot == CGPoint(x: 1, y: 1))
    // Drawn for the left hand: the arrow stays as it is.
    cape.cursors[0].hotSpot = CGPoint(x: 14, y: 1)
    #expect(cape.leftHanded(cape.cursors[0]) == cape.cursors[0])
}

/// A sheet of `frames` frames, each with a different column filled, so their order shows.
private func steppedSheet(side: Int, frames: Int) -> Data {
    pngImage(width: side, height: side * frames) { context in
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        for frame in 0..<frames {
            // Drawing counts from the bottom; frame 0 is the top one.
            let y = (frames - 1 - frame) * side
            context.fill(CGRect(x: frame * 3, y: y, width: 2, height: side))
        }
    }
}

/// The frames of a sheet as PNGs, to compare their order.
private func framePNGs(_ sheet: Data, count: Int) throws -> [Data] {
    let image = try #require(CursorSheet.decode(sheet))
    return CursorSheet.frames(of: image, count: count).compactMap(CursorSheet.png)
}

/// Mirrored, an animation plays backwards unless the cursor says not to; its durations
/// turn with it.
@Test func mirroredAnimationsPlayBackwards() throws {
    var wait = CapeCursor(identifier: "com.apple.cursor.4", frameCount: 3, frameDurations: [0.1, 0.2, 0.3],
                          hotSpot: CGPoint(x: 1, y: 1), size: CGSize(width: 16, height: 16),
                          representations: [steppedSheet(side: 16, frames: 3)])
    #expect(wait.reversesWhenMirrored)
    let backwards = try #require(wait.leftHanded(as: .mirrored))
    wait.reverseWhenMirrored = false
    #expect(!wait.reversesWhenMirrored)
    let forwards = try #require(wait.leftHanded(as: .mirrored))
    #expect(try framePNGs(backwards.representations[0], count: 3)
            == framePNGs(forwards.representations[0], count: 3).reversed())
    #expect(backwards.frameDurations == [0.3, 0.2, 0.1])
    #expect(forwards.frameDurations == [0.1, 0.2, 0.3])
    // A still cursor has nothing to reverse.
    let arrow = CapeCursor(identifier: "com.apple.coregraphics.Arrow", size: CGSize(width: 16, height: 16),
                           representations: [steppedSheet(side: 16, frames: 1)])
    #expect(!arrow.reversesWhenMirrored)
}

/// A variant without a say takes its base's, as the engine does; the key is saved and
/// shows in a diff.
@Test func reverseSettingTravels() throws {
    var base = CapeCursor(identifier: "com.apple.coregraphics.Arrow", frameCount: 2, size: CGSize(width: 16, height: 16),
                          representations: [steppedSheet(side: 16, frames: 2)])
    base.reverseWhenMirrored = false
    let variant = CapeCursor(identifier: "com.apple.coregraphics.ArrowS", frameCount: 2, size: CGSize(width: 16, height: 16),
                             representations: [steppedSheet(side: 16, frames: 2)])
    let cape = Cape(identifier: "test", name: "T", author: "", cursors: [base, variant])
    let shown = try #require(cape.leftHanded(variant))
    let plain = try #require(variant.leftHanded(as: .mirrored))
    #expect(try framePNGs(shown.representations[0], count: 2) != framePNGs(plain.representations[0], count: 2))
    #expect(shown.reverseWhenMirrored == false)

    let read = try Cape(propertyListData: cape.propertyListData())
    #expect(read.cursors.first { $0.identifier == base.identifier }?.reverseWhenMirrored == false)
    #expect(read.cursors.first { $0.identifier == variant.identifier }?.reverseWhenMirrored == nil)
    #expect(CapeDiff.CursorChange.reverseWhenMirrored(from: nil, to: false).description == "Backwards when mirrored On → Off")
}
