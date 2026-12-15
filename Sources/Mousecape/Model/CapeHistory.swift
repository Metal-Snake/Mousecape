import Foundation
import CapeKit

/// One stored state of a cape.
struct CapeVersion: Identifiable, Hashable {
    enum Kind: Hashable {
        /// How the cape came into the library (imported, or found there at first start).
        case original
        /// A state a later save replaced.
        case saved
    }

    let url: URL
    let kind: Kind
    /// When this state was written.
    let date: Date

    var id: URL { url }
}

/// How many saved states each cape keeps: a number of states, or the disk space they may
/// take. The original never counts and is always kept. A setting (Settings → History).
enum HistoryLimit: Equatable {
    case count(Int)
    case megabytes(Int)

    static let standard = HistoryLimit.count(20)
    static let countRange = 1...100
    static let megabyteChoices = [10, 25, 50, 100, 250, 500, 1000]

    private static let kindKey = "historyLimitKind"
    private static let countKey = "historyLimitCount"
    private static let megabytesKey = "historyLimitMegabytes"

    /// The limit in the app's preferences; the standard one when none is set.
    static func stored(in defaults: UserDefaults = .standard) -> HistoryLimit {
        defaults.string(forKey: kindKey) == "megabytes" ? storedSpace(in: defaults) : storedCount(in: defaults)
    }

    /// The last limit by number, also while the limit is by space (to switch back to).
    static func storedCount(in defaults: UserDefaults = .standard) -> HistoryLimit {
        let value = defaults.integer(forKey: countKey)
        return countRange.contains(value) ? .count(value) : standard
    }

    /// The last limit by space, also while the limit is by number.
    static func storedSpace(in defaults: UserDefaults = .standard) -> HistoryLimit {
        let value = defaults.integer(forKey: megabytesKey)
        return .megabytes(megabyteChoices.contains(value) ? value : 100)
    }

    func store(in defaults: UserDefaults = .standard) {
        switch self {
        case .count(let count):
            defaults.set("count", forKey: Self.kindKey)
            defaults.set(count, forKey: Self.countKey)
        case .megabytes(let megabytes):
            defaults.set("megabytes", forKey: Self.kindKey)
            defaults.set(megabytes, forKey: Self.megabytesKey)
        }
    }

    /// The saved states to drop, from `saved` ordered oldest first: beyond the number, or
    /// the oldest until the rest fit the space. The newest stays even when it alone is
    /// larger, so that the last save can always be taken back.
    func excess(of saved: [(url: URL, size: Int64)]) -> [URL] {
        switch self {
        case .count(let count):
            return saved.dropLast(max(count, 1)).map(\.url)
        case .megabytes(let megabytes):
            let allowed = Int64(megabytes) * 1_000_000
            var total = saved.reduce(0) { $0 + $1.size }
            var dropped: [URL] = []
            for state in saved.dropLast() where total > allowed {
                dropped.append(state.url)
                total -= state.size
            }
            return dropped
        }
    }
}

/// What the histories hold: the cape with the most saved states, the cape whose saved
/// states take the most space (the two the limit is about), and all files together.
struct HistoryUsage: Sendable {
    var mostStates: (identifier: String, count: Int)?
    var largest: (identifier: String, size: Int64)?
    var totalSize: Int64 = 0
}

/// The versions of each cape in the library, kept in `<folder>/<identifier>/`:
/// `original.cape` (the state the cape came into the library with) and one dated file per
/// state a save replaced. The current state is the library file itself.
struct CapeHistory {
    let folder: URL
    /// Saved states kept per cape; older ones go to the Trash.
    var limit: HistoryLimit = .standard

    /// Moves a file to the Trash and returns where it went.
    var moveToTrash: (URL) throws -> URL?

    private static let originalName = "original.cape"

    /// `<folder>/<identifier>`. Never outside `folder`: identifiers come from cape files, and
    /// this folder gets moved to the Trash, so an identifier like `../capes` must not reach
    /// here (they're refused when a cape is read; this is the second line).
    func capeFolder(for identifier: String) throws -> URL {
        guard Cape.isValidIdentifier(identifier) else { throw CapeError.invalidIdentifier(identifier) }
        return folder.appending(path: identifier, directoryHint: .isDirectory)
    }

    func originalURL(for identifier: String) throws -> URL {
        try capeFolder(for: identifier).appending(path: Self.originalName)
    }

    /// The original first, then the saved states from oldest to newest.
    func versions(for identifier: String) -> [CapeVersion] {
        guard let capeFolder = try? capeFolder(for: identifier) else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(
            at: capeFolder, includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles)) ?? []
        let versions = files.filter { $0.pathExtension == "cape" }.map { url in
            CapeVersion(url: url, kind: url.lastPathComponent == Self.originalName ? .original : .saved,
                        date: (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast)
        }
        return versions.sorted { a, b in
            if a.kind != b.kind { return a.kind == .original }
            if a.date != b.date { return a.date < b.date }
            return a.url.lastPathComponent < b.url.lastPathComponent
        }
    }

    /// Keeps `file` as the original when there is none yet.
    func ensureOriginal(for identifier: String, from file: URL) throws {
        let original = try originalURL(for: identifier)
        guard !FileManager.default.fileExists(atPath: original.path) else { return }
        try FileManager.default.createDirectory(at: capeFolder(for: identifier), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: original)
    }

    /// Whether `file` differs from the original (false when there is no original).
    func differsFromOriginal(_ file: URL, identifier: String) -> Bool {
        guard let original = try? originalURL(for: identifier),
              FileManager.default.fileExists(atPath: original.path) else { return false }
        return !Self.sameContents(file, original)
    }

    /// Keeps `file` (the state a save is about to replace) as a saved version, unless it
    /// equals the original or the newest saved version. Drops the oldest beyond the limit.
    func record(_ file: URL, for identifier: String) throws {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let existing = versions(for: identifier)
        if existing.contains(where: { $0.kind == .original && Self.sameContents($0.url, file) }) { return }
        if let newest = existing.last(where: { $0.kind == .saved }), Self.sameContents(newest.url, file) { return }
        try FileManager.default.copyItem(at: file, to: newSavedURL(for: identifier))
        trimSavedVersions(for: identifier)
    }

    /// A free, dated name for a saved state.
    private func newSavedURL(for identifier: String) throws -> URL {
        let capeFolder = try capeFolder(for: identifier)
        try FileManager.default.createDirectory(at: capeFolder, withIntermediateDirectories: true)
        // Local time, so the names match what Finder shows.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let stamp = formatter.string(from: Date())
        var destination = capeFolder.appending(path: "\(stamp).cape")
        var number = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = capeFolder.appending(path: "\(stamp) \(number).cape")
            number += 1
        }
        return destination
    }

    /// Over the limit, the oldest saved states go to the Trash; failing that only leaves
    /// one too many.
    func trimSavedVersions(for identifier: String) {
        let saved = versions(for: identifier).filter { $0.kind == .saved }.map { version in
            (url: version.url, size: Self.fileSize(version.url))
        }
        for old in limit.excess(of: saved) { _ = try? moveToTrash(old) }
    }

    /// What the histories hold now, to show next to the limit: the limit is per cape and
    /// counts only saved states, so the fullest and the largest history say how close a
    /// cape is to it; the total (originals included) says what all of them take on disk.
    func usage() -> HistoryUsage { Self.usage(in: folder) }

    /// `usage()` for a history folder alone. It needs no `moveToTrash`, a closure that isn't
    /// `Sendable`, so it can run in a detached task.
    static func usage(in folder: URL) -> HistoryUsage {
        var usage = HistoryUsage()
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        for capeFolder in folders {
            let identifier = capeFolder.lastPathComponent
            guard Cape.isValidIdentifier(identifier) else { continue }
            let files = (try? FileManager.default.contentsOfDirectory(
                at: capeFolder, includingPropertiesForKeys: [.fileSizeKey], options: .skipsHiddenFiles)) ?? []
            let saved = files.filter { $0.pathExtension == "cape" && $0.lastPathComponent != Self.originalName }
            let savedSize = saved.reduce(0) { $0 + Self.fileSize($1) }
            usage.totalSize += files.reduce(0) { $0 + Self.fileSize($1) }
            if saved.count > (usage.mostStates?.count ?? 0) {
                usage.mostStates = (identifier, saved.count)
            }
            if savedSize > (usage.largest?.size ?? 0) {
                usage.largest = (identifier, savedSize)
            }
        }
        return usage
    }

    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    /// Before an import replaces a cape (the same theme imported again): its original and
    /// its current state (`current`) become saved states, so that History can still bring
    /// them back. `setOriginal` then makes the import the new original.
    func keepStatesBeforeImport(for identifier: String, current: URL) throws {
        let original = try originalURL(for: identifier)
        if FileManager.default.fileExists(atPath: original.path) {
            let newest = versions(for: identifier).last { $0.kind == .saved }
            if let newest, Self.sameContents(newest.url, original) {
                _ = try moveToTrash(original)               // kept already
            } else {
                // Moving keeps the file's date, so it stays the oldest state.
                try FileManager.default.moveItem(at: original, to: newSavedURL(for: identifier))
            }
        }
        try record(current, for: identifier)
        trimSavedVersions(for: identifier)
    }

    /// Makes `file` the original, replacing the one there was.
    func setOriginal(for identifier: String, from file: URL) throws {
        let original = try originalURL(for: identifier)
        try FileManager.default.createDirectory(at: capeFolder(for: identifier), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: original.path) { try FileManager.default.removeItem(at: original) }
        try FileManager.default.copyItem(at: file, to: original)
    }

    /// Moves the saved states (not the original) to the Trash.
    func removeSavedVersions(for identifier: String) throws {
        for version in versions(for: identifier) where version.kind == .saved { _ = try moveToTrash(version.url) }
    }

    /// Moves a cape's whole history to the Trash (deleted, or left from a cape that is gone); returns
    /// where it went, nil when there was none.
    @discardableResult
    func discard(for identifier: String) throws -> URL? {
        let url = try capeFolder(for: identifier)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try moveToTrash(url)
    }

    /// Moves the history along with an identifier change.
    func rename(from old: String, to new: String) throws {
        let source = try capeFolder(for: old), destination = try capeFolder(for: new)
        guard old != new, FileManager.default.fileExists(atPath: source.path) else { return }
        try discard(for: new)
        try FileManager.default.moveItem(at: source, to: destination)
    }

    static func sameContents(_ a: URL, _ b: URL) -> Bool {
        let sizeA = (try? a.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        let sizeB = (try? b.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
        guard sizeA == sizeB else { return false }
        return (try? Data(contentsOf: a)) == (try? Data(contentsOf: b))
    }
}
