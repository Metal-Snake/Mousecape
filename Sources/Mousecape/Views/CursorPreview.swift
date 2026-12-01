import SwiftUI
import CapeKit

/// A cursor drawn at `zoom` times its real size, animated when it has several frames (with
/// each frame's own duration when the cursor has them).
struct CursorPreview: View {
    let cursor: CapeCursor
    var zoom: CGFloat = 1
    /// Draws a small red dot where the click lands.
    var showsHotSpot = false

    @Environment(\.displayScale) private var displayScale
    @State private var frames: [CGImage] = []
    /// Whether the frames have been decoded at least once. Until then a spinner stands in for
    /// the cursor, so a big cape's tiles aren't empty squares; a cursor that can't be decoded
    /// shows a sign instead.
    @State private var loaded = false

    private var displaySize: CGSize {
        CGSize(width: cursor.size.width * zoom, height: cursor.size.height * zoom)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !frames.isEmpty {
                AnimatedFrames(frames: frames, frameDuration: cursor.frameDuration, durations: cursor.frameDurations)
                    .frame(width: displaySize.width, height: displaySize.height)
            } else if !loaded {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: displaySize.width, height: displaySize.height)
            } else {
                Image(systemName: "questionmark.square.dashed")
                    .foregroundStyle(.secondary)
                    .frame(width: displaySize.width, height: displaySize.height)
            }
            if showsHotSpot {
                Circle()
                    .fill(.red)
                    .frame(width: 5, height: 5)
                    .offset(x: cursor.hotSpot.x * zoom - 2.5, y: cursor.hotSpot.y * zoom - 2.5)
            }
        }
        .frame(width: displaySize.width, height: displaySize.height)
        .task(id: cursor) {     // the whole cursor, so edited images and frame counts show
            frames = await FrameCache.shared.frames(for: cursor, scale: Int((displayScale * zoom).rounded(.up)))
            loaded = true
        }
        .accessibilityLabel(cursor.name)
    }
}

/// How the library shows cursors: as macOS shows them once applied. In left-handed mode,
/// with Settings → Show Cursors as Applied on, that is mirrored (or the cursor's own
/// left-handed images) where the engine does so. Both settings are watched, so the
/// pictures change with them.
struct AppliedLook: DynamicProperty {
    /// The engine's setting, in its domain.
    @AppStorage("MCHandedness", store: EnginePreferences.defaults) private var leftHanded = false
    @AppStorage(AppliedLook.settingKey) private var showsAsApplied = true

    static let settingKey = "showsCursorsAsApplied"

    /// The left-handed look to show, or nil to show the cursor as it is drawn.
    func look(of cursor: CapeCursor, in cape: Cape) -> CapeCursor.LeftHandedLook? {
        guard leftHanded, showsAsApplied else { return nil }
        let look = cape.leftHandedLook(of: cursor)
        return look == .unchanged ? nil : look
    }
}

/// A `CursorPreview` of the cursor with a left-handed look. Own images are swapped in at
/// once; mirroring decodes and flips every image, so it runs in the background, with a
/// spinner rather than the unmirrored cursor in the meantime.
struct AppliedCursorPreview: View {
    let cursor: CapeCursor
    let look: CapeCursor.LeftHandedLook?
    var zoom: CGFloat = 1
    var showsHotSpot = false

    @State private var mirrored: CapeCursor?

    private struct MirrorKey: Equatable {
        let cursor: CapeCursor
        let isMirrored: Bool
    }

    var body: some View {
        Group {
            switch look {
            case nil, .unchanged?:
                CursorPreview(cursor: cursor, zoom: zoom, showsHotSpot: showsHotSpot)
            case .ownImages?:
                CursorPreview(cursor: cursor.leftHanded(as: .ownImages) ?? cursor, zoom: zoom, showsHotSpot: showsHotSpot)
            case .mirrored?:
                if let mirrored, mirrored.identifier == cursor.identifier {
                    CursorPreview(cursor: mirrored, zoom: zoom, showsHotSpot: showsHotSpot)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: cursor.size.width * zoom, height: cursor.size.height * zoom)
                }
            }
        }
        .task(id: MirrorKey(cursor: cursor, isMirrored: look == .mirrored)) {
            guard look == .mirrored else { mirrored = nil; return }
            let source = cursor
            mirrored = await Task.detached { source.leftHanded(as: .mirrored) ?? source }.value
        }
    }
}
