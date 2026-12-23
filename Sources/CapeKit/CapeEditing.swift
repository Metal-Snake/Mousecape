import AppKit
import ImageIO

/// Editing support: building capes from images and checking that they will apply.

extension CapeCursor {
    /// The pixel densities of the editor's image wells (the original editor's 1x, 2x, 5x and
    /// 10x). macOS takes images at any density and shows the smallest one dense enough for
    /// the screen (NOTES.md), so a cape may hold others too, like 3x or 4x.
    public static let standardScales = [1, 2, 5, 10]

    /// The densities an importer makes from a source with `sourceDensity` times the pixels of
    /// 1x: the standard ones it reaches, and the highest whole density it holds (3x from 96
    /// pixels for a 32-point cursor, 4x from 128), at most 10x. macOS takes any density
    /// and picks the smallest dense enough for the screen and the cursor size, so the extra
    /// one keeps an enlarged cursor sharp instead of scaling 2x up.
    public static func importScales(sourceDensity: Double) -> [Int] {
        var scales = standardScales.filter { $0 == 1 || Double($0) <= sourceDensity }
        let highest = min(Int(sourceDensity.rounded(.down)), standardScales.max() ?? 10)
        if highest > 1, !scales.contains(highest) { scales.append(highest) }
        return scales.sorted()
    }

    /// macOS's call for registering cursors refuses more frames than this. The check sits in
    /// SkyLight's client code; the engine gets past it when it can (`longAnimations`,
    /// NOTES.md "Frame limit").
    public static let maximumFrameCount = 24

    /// With long animations, the most frames the engine registers for one cursor
    /// (`MCMaxLongFrameCount`).
    public static let longAnimationFrameLimit = 256

    /// With long animations, the most pixels of one cursor, all frames of all its images
    /// together (`MCMaxLongAnimationPixels`), so one cursor can't take hundreds of MB in
    /// the window server.
    public static let longAnimationPixelLimit = 1 << 24

    /// The most frames a cursor may have when applied, given the pixels of one frame in all
    /// its images together. The same as `MCFrameLimit` in the engine.
    public static func frameLimit(pixelsPerFrame: Int, longAnimations: Bool) -> Int {
        guard longAnimations else { return maximumFrameCount }
        let fitting = pixelsPerFrame > 0 ? longAnimationPixelLimit / pixelsPerFrame : longAnimationFrameLimit
        return max(maximumFrameCount, min(longAnimationFrameLimit, fitting))
    }

    /// The pixels of one frame in all images together, read from the image headers. The
    /// same sum as `MCPixelsPerFrame` in the engine.
    public var pixelsPerFrame: Int {
        guard frameCount > 0 else { return 0 }
        return representations.reduce(0) { sum, data in
            guard let pixels = Self.pixelSize(of: data) else { return sum }
            return sum + Int(pixels.width) * (Int(pixels.height) / frameCount)
        }
    }

    /// The most frames this cursor may have when applied: `maximumFrameCount`, or more
    /// when the engine can register long animations (`Engine.longAnimations` in the app).
    public func frameLimit(longAnimations: Bool) -> Int {
        Self.frameLimit(pixelsPerFrame: pixelsPerFrame, longAnimations: longAnimations)
    }

    /// Frames left when applying an animation longer than `limit`: the engine keeps every
    /// n-th frame.
    public static func reducedFrameCount(_ frameCount: Int, limit: Int = maximumFrameCount) -> Int {
        guard frameCount > limit else { return frameCount }
        let step = (frameCount + limit - 1) / limit
        return (frameCount + step - 1) / step
    }

    /// How many frames the engine registers when applying: frames with their own durations
    /// are picked by time, longer animations reduced to every n-th frame.
    public func appliedFrameCount(longAnimations: Bool = false) -> Int {
        let limit = frameLimit(longAnimations: longAnimations)
        if let frameDurations { return FrameSelection.byTime(durations: frameDurations, count: limit).frames.count }
        return Self.reducedFrameCount(frameCount, limit: limit)
    }

    /// A copy within the frame limit, the same way the engine reduces it when applying:
    /// frames with their own durations are picked by time; otherwise every n-th frame is
    /// kept and shown n times as long, so the animation keeps its speed. Returns the cursor
    /// unchanged when there's nothing to do, nil if an image can't be decoded.
    public func reducingFrames(longAnimations: Bool = false) -> CapeCursor? {
        let limit = frameLimit(longAnimations: longAnimations)
        if let frameDurations {
            let timing = FrameSelection.byTime(durations: frameDurations, count: limit)
            return keepingFrames(timing.frames, frameDuration: timing.duration)
        }
        guard frameCount > limit else { return self }
        let kept = FrameSelection.everyNth(of: frameCount, limit: limit)
        return keepingFrames(kept, frameDuration: FrameSelection.loopPreservingDuration(
            frameDuration: frameDuration, frameCount: frameCount, kept: kept.count))
    }

    /// A copy with only the given frames (0-based, in the order given), each shown for
    /// `frameDuration`. Nil if an index is out of range or an image can't be decoded.
    public func keepingFrames(_ indices: [Int], frameDuration: Double) -> CapeCursor? {
        guard !indices.isEmpty, indices.allSatisfy({ (0..<frameCount).contains($0) }) else { return nil }
        guard let rebuilt = Self.sheets(representations, frameCount: frameCount, keeping: indices),
              let leftHanded = Self.sheets(leftHandedRepresentations, frameCount: frameCount, keeping: indices)
        else { return nil }
        var copy = self
        copy.frameDurations = nil                               // the frames are new
        copy.representations = rebuilt
        copy.leftHandedRepresentations = leftHanded
        copy.frameCount = indices.count
        copy.frameDuration = frameDuration
        return copy
    }

    /// Each sheet rebuilt from the frames at `indices`, in that order (indices checked by
    /// the caller).
    private static func sheets(_ sheets: [Data], frameCount: Int, keeping indices: [Int]) -> [Data]? {
        CursorSheet.rebuild(sheets, frameCount: frameCount) { frames in indices.map { frames[$0] } }
    }

    /// A copy without the transparent margin around the artwork: cut to the area any frame
    /// at any scale draws into (faint shadows count), plus `margin` points, and always
    /// keeping the hot spot inside. Imported themes often put every cursor on one large
    /// canvas; on screen nothing changes, but the size says what's really there and the
    /// editor shows the artwork filling its preview. Returns the cursor unchanged when
    /// there's nothing to cut, nil if an image can't be decoded.
    public func trimmingTransparentMargins(margin: Int = 1) -> CapeCursor? {
        let pointWidth = Int(size.width), pointHeight = Int(size.height)
        guard frameCount > 0, pointWidth > 0, pointHeight > 0,
              Double(pointWidth) == size.width, Double(pointHeight) == size.height else { return self }

        // The visible area of all frames of all sheets, in points.
        var visible: (minX: Int, minY: Int, maxX: Int, maxY: Int)?
        for data in representations {
            guard let image = CursorSheet.decode(data),
                  image.width % pointWidth == 0, image.height % frameCount == 0,
                  let pixels = Self.rgbaPixels(of: image) else { return nil }
            let scale = image.width / pointWidth
            let frameHeight = image.height / frameCount
            var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
            for y in 0..<image.height {
                let frameY = y % frameHeight
                for x in 0..<image.width where pixels[(y * image.width + x) * 4 + 3] > 0 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, frameY); maxY = max(maxY, frameY)
                }
            }
            guard maxX >= 0 else { continue }
            let area = (minX: minX / scale, minY: minY / scale,
                        maxX: (maxX + scale) / scale, maxY: (maxY + scale) / scale)   // exclusive
            visible = visible.map { (min($0.minX, area.minX), min($0.minY, area.minY),
                                     max($0.maxX, area.maxX), max($0.maxY, area.maxY)) } ?? area
        }
        guard let visible else { return self }                      // fully transparent

        let hotX = Int(hotSpot.x.rounded(.down)), hotY = Int(hotSpot.y.rounded(.down))
        let minX = max(0, min(visible.minX - margin, hotX))
        let minY = max(0, min(visible.minY - margin, hotY))
        let maxX = min(pointWidth, max(visible.maxX + margin, hotX + 1))
        let maxY = min(pointHeight, max(visible.maxY + margin, hotY + 1))
        let width = maxX - minX, height = maxY - minY
        guard width < pointWidth || height < pointHeight, width > 0, height > 0 else { return self }

        guard let trimmed = CursorSheet.rebuild(representations, frameCount: frameCount, { frames in
            let scale = frames[0].width / pointWidth
            let crop = CGRect(x: minX * scale, y: minY * scale, width: width * scale, height: height * scale)
            let cropped = frames.compactMap { $0.cropping(to: crop) }
            return cropped.count == frames.count ? cropped : nil
        }) else { return nil }
        var copy = self
        copy.representations = trimmed
        copy.size = CGSize(width: width, height: height)
        copy.hotSpot = CGPoint(x: hotSpot.x - Double(minX), y: hotSpot.y - Double(minY))
        return copy
    }

    /// The image as RGBA bytes, rows top to bottom.
    private static func rgbaPixels(of image: CGImage) -> [UInt8]? {
        // Its own buffer rather than CursorSheet.context, to read the bytes afterwards.
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                                          bitsPerComponent: 8, bytesPerRow: image.width * 4, space: sRGB,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        return drawn ? pixels : nil
    }

    /// The representation whose width matches `scale` times the point width.
    public func representation(for scale: Int) -> Data? {
        representations.first { Self.scale(of: $0, pointWidth: size.width) == scale }
    }

    /// Replaces (or with nil removes) the representation at `scale`.
    public mutating func setRepresentation(_ data: Data?, for scale: Int) {
        representations.removeAll { Self.scale(of: $0, pointWidth: size.width) == scale }
        if let data { representations.append(data) }
        representations.sort { Self.pixelWidth(of: $0) < Self.pixelWidth(of: $1) }
    }

    /// Pixel size a sheet at `scale` must have: one frame wide, all frames high.
    public func expectedPixelSize(for scale: Int) -> CGSize {
        CGSize(width: size.width * Double(scale), height: size.height * Double(scale) * Double(frameCount))
    }

    /// Everything that would stop this cursor from applying, or make it look wrong, without
    /// long animations.
    public var problems: [CursorProblem] { problems(longAnimations: false) }

    /// Everything that would stop this cursor from applying, or make it look wrong; with
    /// `longAnimations`, animations up to `frameLimit(longAnimations:)` frames are kept.
    public func problems(longAnimations: Bool) -> [CursorProblem] {
        var problems: [CursorProblem] = []
        if representations.isEmpty { problems.append(.noImages) }
        if frameCount < 1 { problems.append(.frameCountOutOfRange) }
        let limit = frameLimit(longAnimations: longAnimations)
        if frameDurations != nil {
            problems.append(.timedByDurations(from: frameCount, to: appliedFrameCount(longAnimations: longAnimations)))
        } else if frameCount > limit {
            problems.append(.framesWillBeReduced(from: frameCount, to: Self.reducedFrameCount(frameCount, limit: limit)))
        }
        if !Self.hotSpot(hotSpot, isWithin: size) { problems.append(.hotSpotOutside) }
        for data in representations {
            guard let pixels = Self.pixelSize(of: data) else {
                problems.append(.unreadableImage)
                continue
            }
            if !sheetFits(pixels) {
                let expected = size.height * Double(pixels.width) / size.width * Double(frameCount)
                problems.append(.heightDoesNotMatchFrames(pixels, expected: Int(expected.rounded())))
            }
        }
        for data in leftHandedRepresentations {
            guard let pixels = Self.pixelSize(of: data) else {
                problems.append(.unreadableImage)
                continue
            }
            if !sheetFits(pixels) { problems.append(.leftHandedImageDoesNotFit(pixels)) }
        }
        if let spot = leftHandedHotSpot, hasOwnLeftHandedImages, !Self.hotSpot(spot, isWithin: size) {
            problems.append(.hotSpotOutside)
        }
        return problems
    }

    /// Whether the hot spot lies on the cursor, its edges included: 0 ≤ x ≤ width and
    /// 0 ≤ y ≤ height. macOS refuses one on the right or bottom edge (x == width), which
    /// Xcursor themes often have, but the engine moves it a point in without anyone
    /// noticing, so only a hot spot beyond the edges is worth a warning.
    static func hotSpot(_ spot: CGPoint, isWithin size: CGSize) -> Bool {
        spot.x >= 0 && spot.y >= 0 && spot.x <= size.width && spot.y <= size.height
    }

    /// Whether a sheet of `pixels` holds the frames at the density its width gives. Any
    /// density counts, as macOS takes any; the frames must split the height evenly, each
    /// as high as the cursor at that density. Other tools write fractional densities (a
    /// 25.6-point cursor in 26 pixels), so those may be a pixel off.
    func sheetFits(_ pixels: CGSize) -> Bool {
        guard size.width > 0, size.height > 0, pixels.width > 0, frameCount > 0 else { return false }
        let density = pixels.width / size.width
        let frameHeight = pixels.height / Double(frameCount)
        let tolerance = density.rounded() == density ? 0.5 : 1
        return frameHeight.rounded() == frameHeight && abs(frameHeight - size.height * density) <= tolerance
    }

    /// Pixels per point of an image: its width over the cursor's width.
    public func density(of data: Data) -> Double? {
        guard size.width > 0, let pixels = Self.pixelSize(of: data) else { return nil }
        return pixels.width / size.width
    }

    /// Images at densities without a well in the editor (3x, 4x, fractional ones), sparsest
    /// first.
    public var otherRepresentations: [Data] {
        representations.filter { !Self.hasStandardScale($0, pointWidth: size.width) }
    }

    /// Left-handed images at densities without a well, like `otherRepresentations`.
    public var otherLeftHandedRepresentations: [Data] {
        leftHandedRepresentations.filter { !Self.hasStandardScale($0, pointWidth: size.width) }
    }

    public mutating func removeRepresentation(_ data: Data) {
        representations.removeAll { $0 == data }
    }

    public mutating func removeLeftHandedRepresentation(_ data: Data) {
        leftHandedRepresentations.removeAll { $0 == data }
    }

    static func hasStandardScale(_ data: Data, pointWidth: Double) -> Bool {
        scale(of: data, pointWidth: pointWidth).map(standardScales.contains) ?? false
    }

    /// Image data from any format NSImage reads, as PNG in sRGB (what the engine expects).
    /// Nil if the data is not an image.
    public static func normalizedPNG(from imageData: Data) -> (png: Data, pixelSize: CGSize)? {
        guard let rep = NSBitmapImageRep(data: imageData) else { return nil }
        let target: NSColorSpace = rep.colorSpace.numberOfColorComponents == 1 ? .genericGamma22Gray : .sRGB
        let tagged = rep.retagging(with: target) ?? rep
        guard let png = tagged.representation(using: .png, properties: [:]) else { return nil }
        return (png, CGSize(width: rep.pixelsWide, height: rep.pixelsHigh))
    }

    /// Read from the image header, without decoding the pixels.
    static func pixelSize(of data: Data) -> CGSize? {
        CursorSheet.pixelSize(of: data)
    }

    static func pixelWidth(of data: Data) -> Int {
        Int(pixelSize(of: data)?.width ?? 0)
    }

    static func scale(of data: Data, pointWidth: Double) -> Int? {
        guard pointWidth > 0 else { return nil }
        let scale = Double(pixelWidth(of: data)) / pointWidth
        return scale.rounded() == scale ? Int(scale) : nil
    }
}

public enum CursorProblem: Equatable, Sendable, CustomStringConvertible {
    case noImages
    case frameCountOutOfRange
    case framesWillBeReduced(from: Int, to: Int)
    case timedByDurations(from: Int, to: Int)
    case notMirroredLikeArrow
    case leftHandedImageDoesNotFit(CGSize)
    case hotSpotOutside
    case unreadableImage
    case heightDoesNotMatchFrames(CGSize, expected: Int)

    /// True when the cursor won't apply or will look wrong; false for things macOS works
    /// around (a reduced animation, a hot spot off the image).
    public var isError: Bool {
        switch self {
        case .framesWillBeReduced, .timedByDurations, .hotSpotOutside, .notMirroredLikeArrow: false
        default: true
        }
    }

    /// True for what macOS (or the engine) adjusts when applying; false for errors and for
    /// hints that need a decision, like uneven left-handed mirroring.
    public var isAdjustment: Bool {
        switch self {
        case .framesWillBeReduced, .timedByDurations, .hotSpotOutside: true
        default: false
        }
    }

    public var description: String {
        switch self {
        case .noImages:
            String(localized: "No images yet.")
        case .frameCountOutOfRange:
            String(localized: "A cursor needs at least one frame.")
        case .framesWillBeReduced(let from, let to):
            String(localized: "More frames than Mousecape applies: the \(from) frames are reduced to \(to) when applied.")
        case .timedByDurations(let from, let to):
            String(localized: "The \(from) frames have different durations, but macOS shows every frame equally long: when applied, they become \(to) frames picked by time, so the timing stays.")
        case .notMirroredLikeArrow:
            String(localized: "Looks like a pointer (hot spot top left), but isn't mirrored in left-handed mode while the arrow is. Edit → Left-handed mode → Mirror.")
        case .leftHandedImageDoesNotFit(let px):
            String(localized: "A left-handed image is \(Int(px.width)) × \(Int(px.height)) px, which doesn't fit the cursor's size and frames.")
        case .hotSpotOutside:
            String(localized: "The hot spot lies outside the cursor; it is moved onto its edge when applied.")
        case .unreadableImage:
            String(localized: "An image cannot be read.")
        case .heightDoesNotMatchFrames(let px, let expected):
            String(localized: "An image is \(Int(px.height)) px high; the frames need \(expected) px.")
        }
    }
}

extension Cape {
    /// A new, empty cape with an identifier unique enough for a local library.
    public static func untitled(author: String) -> Cape {
        let stamp = Int(Date().timeIntervalSince1970)
        return Cape(identifier: "local.\(slug(author, otherwise: "user")).untitled.\(stamp)",
                    name: String(localized: "Untitled"), author: author)
    }

    /// `text` lowercased, letters and digits only: a safe identifier part. `otherwise` when
    /// nothing is left.
    static func slug(_ text: String, otherwise fallback: String) -> String {
        let slug = text.lowercased().filter { $0.isLetter || $0.isNumber }
        return slug.isEmpty ? fallback : slug
    }

    /// A cape converted from a theme: identifier `local.<kind>.<name slug>`.
    static func converted(kind: String, name: String, author: String, cursors: [CapeCursor]) -> Cape {
        var cape = Cape(identifier: "local.\(kind).\(slug(name, otherwise: "theme"))",
                        name: name, author: author, version: 1, cursors: cursors)
        cape.isHiDPI = cape.hasSharpImages
        return cape
    }

    /// System cursors this cape does not replace yet, in display order. Not core cursors 0
    /// and 1: applying gives them the cape's Arrow and IBeam anyway.
    public var missingCursorIdentifiers: [String] {
        let used = Set(cursors.map(\.identifier))
        return CursorNames.all.keys
            .filter { !used.contains($0) && CursorNames.coreAliases[$0] == nil }
            .sorted {
                let ra = CursorNames.rank(of: $0), rb = CursorNames.rank(of: $1)
                if ra != rb { return ra < rb }
                return CursorNames.name(for: $0).localizedStandardCompare(CursorNames.name(for: $1)) == .orderedAscending
            }
    }

    /// Adds an empty cursor for a system identifier (32 × 32 points, hot spot top left).
    @discardableResult
    public mutating func addCursor(identifier: String) -> CapeCursor {
        let cursor = CapeCursor(identifier: identifier, size: CGSize(width: 32, height: 32), representations: [])
        cursors.append(cursor)
        cursors.sort(by: CapeCursor.displayOrder)
        return cursor
    }

    public mutating func removeCursor(identifier: String) {
        cursors.removeAll { $0.identifier == identifier }
    }

    /// Problems per cursor identifier, only for cursors that have any.
    public var problems: [String: [CursorProblem]] {
        problems(leftHanded: false)
    }

    /// Problems per cursor identifier, only for cursors that have any; in left-handed mode
    /// also the cursors mirrored unlike the arrow (`unevenMirroring`). `longAnimations` as
    /// in `CapeCursor.problems(longAnimations:)`.
    public func problems(leftHanded: Bool, longAnimations: Bool = false) -> [String: [CursorProblem]] {
        var found: [String: [CursorProblem]] = Dictionary(uniqueKeysWithValues: cursors.compactMap { cursor in
            let problems = cursor.problems(longAnimations: longAnimations)
            return problems.isEmpty ? nil : (cursor.identifier, problems)
        })
        if leftHanded {
            for (identifier, problem) in unevenMirroring { found[identifier, default: []].append(problem) }
        }
        return found
    }
}

/// Ways to pick the frames of an animation that has more than macOS shows. `limit` and
/// `count` default to `CapeCursor.maximumFrameCount`; with long animations, pass the
/// cursor's `frameLimit(longAnimations:)`.
public enum FrameSelection {
    /// Every n-th frame, n as small as possible to stay within the limit (what the engine
    /// does when applying).
    public static func everyNth(of frameCount: Int, limit: Int = CapeCursor.maximumFrameCount) -> [Int] {
        let step = max(1, (frameCount + limit - 1) / limit)
        return Array(stride(from: 0, to: frameCount, by: step))
    }

    /// `count` frames spread as evenly as possible over the whole animation.
    public static func spread(of frameCount: Int, count: Int = CapeCursor.maximumFrameCount) -> [Int] {
        guard count < frameCount else { return Array(0..<frameCount) }
        return (0..<count).map { Int((Double($0) * Double(frameCount) / Double(count)).rounded(.down)) }
    }

    /// The first `count` frames.
    public static func first(of frameCount: Int, count: Int = CapeCursor.maximumFrameCount) -> [Int] {
        Array(0..<min(count, frameCount))
    }

    /// The shortest frame worth making: one refresh of a 60 Hz display. A shorter frame is
    /// never seen, it only makes the animation longer in frames (and memory). Sampling a
    /// loop with 5 ms slots once gave 256 frames that the app's preview, and possibly the
    /// window server, played far too slowly.
    public static let shortestFrame = 1.0 / 60

    /// The longest a frame counts, in seconds. Longer ones are taken as this long: a huge
    /// duration in a cape file overflowed the tick counts and crashed the app.
    public static let longestFrame = 3600.0

    /// For frames with their own durations: the frames to show, one duration for all, so the
    /// animation keeps its timing. Repeats each frame in units of the durations' common
    /// divisor when that fits in `count` frames and the unit is at least `shortestFrame`
    /// (exact); otherwise samples the loop at evenly spaced moments (the middle of each
    /// slot) and keeps the frame shown then, with as many slots as fit in `count` without
    /// one being shorter than `shortestFrame`. Frames may repeat; short ones may be left out.
    public static func byTime(durations: [Double], count: Int = CapeCursor.maximumFrameCount) -> (frames: [Int], duration: Double) {
        guard !durations.isEmpty, count > 0, durations.allSatisfy({ $0 > 0 }) else { return ([], 1) }
        let durations = durations.map { min($0, longestFrame) }
        let total = durations.reduce(0, +)
        // Exactly, in the unit the durations came in: jiffies (Windows) or milliseconds.
        for unit in [1.0 / 60, 0.001] {
            let ticks = durations.map { $0 / unit }
            guard ticks.allSatisfy({ abs($0 - $0.rounded()) < 0.01 && $0.rounded() >= 1 }) else { continue }
            let whole = ticks.map { Int($0.rounded()) }
            let divisor = whole.reduce(0) { gcd($0, $1) }
            // Counted before expanding: a tiny divisor would ask for millions of frames.
            if whole.reduce(0, { $0 + $1 / divisor }) <= count && Double(divisor) * unit >= shortestFrame - 1e-9 {
                let expanded = whole.enumerated().flatMap { index, n in Array(repeating: index, count: n / divisor) }
                return (expanded, Double(divisor) * unit)
            }
            break
        }
        var ends: [Double] = []
        var elapsed = 0.0
        for duration in durations { elapsed += duration; ends.append(elapsed) }
        // The small addition keeps a loop of whole display frames (0.5 s: 30) from losing
        // one to rounding.
        let slots = min(count, max(1, Int((total / shortestFrame + 1e-6).rounded(.down))))
        let slot = total / Double(slots)
        let frames = (0..<slots).map { k -> Int in
            let moment = (Double(k) + 0.5) * slot
            return ends.firstIndex { moment < $0 } ?? durations.count - 1
        }
        return (frames, slot)
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : gcd(b, a % b)
    }

    /// Duration per frame that keeps one loop as long as the original.
    public static func loopPreservingDuration(frameDuration: Double, frameCount: Int, kept: Int) -> Double {
        guard kept > 0 else { return frameDuration }
        return frameDuration * Double(frameCount) / Double(kept)
    }

    /// Whether the kept frames are unevenly spaced (counting the wrap back to the start).
    /// With one duration for all frames, uneven gaps make steady motion stutter.
    public static func isUneven(_ indices: [Int], frameCount: Int) -> Bool {
        let sorted = indices.sorted()
        guard sorted.count > 1 else { return false }
        var gaps = zip(sorted, sorted.dropFirst()).map { $1 - $0 }
        gaps.append(sorted[0] + frameCount - sorted[sorted.count - 1])
        return Set(gaps).count > 1
    }
}
