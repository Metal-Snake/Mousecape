import Foundation

/// When each theme of MaCursor's gallery was added and last changed. The index has no dates,
/// and the release's files all carry the date of the last upload (MaCursor's workflow
/// uploads every file again), so the dates come from the git history of the repository's
/// `themes/` folder, whose files are the ones the release serves.
///
/// GitHub's API allows 60 requests an hour without logging in. The history is read once
/// (about 10 requests: the list of commits, then the files of each) and kept; later, only
/// commits newer than the newest one seen are asked for, usually one request. Commits
/// already read are never read again. Everything in the answers is untrusted: commit ids
/// must be hex, file names plain (`MaCursorGallery.isPlainName`).
public struct MaCursorHistory: Codable, Equatable, Sendable {
    static let apiBase = "https://api.github.com/repos/writronic/MaCursor/commits"
    /// Commits per page of the list (the API's maximum).
    static let commitsPerPage = 100
    /// Files per page of one commit (the API's maximum); a release commit can change more.
    public static let filesPerPage = 300
    /// The most pages read of one list, as a bound against a crafted or broken answer.
    public static let maximumPages = 10

    /// When each file under `themes/` was first added, by file name.
    public private(set) var added: [String: Date] = [:]
    /// When each file was last added or changed, by file name.
    public private(set) var lastChange: [String: Date] = [:]
    /// The commits read so far.
    public private(set) var readCommits: Set<String> = []
    /// The date of the newest commit read; the next look asks only from there on.
    public private(set) var newestCommit: Date?

    public init() {}

    /// A commit in the list: its id and when it was committed.
    public struct Commit: Equatable, Sendable {
        public let sha: String
        public let date: Date
    }

    /// One page of the commits that changed `themes/`, newest first, from `since` on.
    public static func commitListURL(since: Date?, page: Int) -> URL {
        var components = URLComponents(string: apiBase)!
        components.queryItems = [
            URLQueryItem(name: "path", value: "themes"),
            URLQueryItem(name: "per_page", value: String(commitsPerPage)),
            URLQueryItem(name: "page", value: String(max(1, page))),
        ]
        if let since {
            components.queryItems?.append(URLQueryItem(name: "since", value: since.formatted(.iso8601)))
        }
        return components.url!
    }

    /// One page of a commit's files. `sha` must come from `commits(from:)`.
    public static func commitURL(sha: String, page: Int) -> URL {
        URL(string: "\(apiBase)/\(sha)?per_page=\(filesPerPage)&page=\(max(1, page))")!
    }

    /// Reads a page of the commit list. A page with fewer than `commitsPerPage` entries is
    /// the last one.
    public static func commits(from data: Data) throws -> (commits: [Commit], isLastPage: Bool) {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw MaCursorGallery.IndexError.unreadable
        }
        let commits = list.compactMap { entry -> Commit? in
            guard let sha = GalleryTheme.File.hexDigest(entry["sha"] as? String, length: 40),
                  let details = entry["commit"] as? [String: Any],
                  let committer = details["committer"] as? [String: Any],
                  let text = committer["date"] as? String,
                  let date = try? Date(text, strategy: .iso8601) else { return nil }
            return Commit(sha: sha, date: date)
        }
        return (commits, list.count < commitsPerPage)
    }

    /// A change to a theme file in a commit.
    public struct FileChange: Equatable, Sendable {
        public enum Kind: Sendable { case added, changed }
        public let name: String
        public let kind: Kind
    }

    /// Reads a page of a commit's files: the `.cursor` files directly in `themes/`. A file
    /// renamed into the folder counts as added. A page with fewer than `filesPerPage`
    /// files is the last one.
    public static func fileChanges(from data: Data) throws -> (changes: [FileChange], isLastPage: Bool) {
        guard let commit = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let files = commit["files"] as? [[String: Any]] else {
            throw MaCursorGallery.IndexError.unreadable
        }
        let changes = files.compactMap { file -> FileChange? in
            guard let path = file["filename"] as? String, path.hasPrefix("themes/"),
                  let status = file["status"] as? String else { return nil }
            let name = String(path.dropFirst("themes/".count))
            guard MaCursorGallery.isPlainName(name),
                  name.lowercased().hasSuffix("." + MaCursorTheme.fileExtension) else { return nil }
            switch status {
            case "added", "renamed", "copied": return FileChange(name: name, kind: .added)
            case "modified", "changed": return FileChange(name: name, kind: .changed)
            default: return nil         // removed, or a status this doesn't know
            }
        }
        return (changes, files.count < filesPerPage)
    }

    /// Whether the commit still has to be read.
    public func needsReading(_ commit: Commit) -> Bool {
        !readCommits.contains(commit.sha)
    }

    /// Records a commit's changes, once all its pages are read. Commits can come in any
    /// order: the earliest addition and the latest change win.
    public mutating func record(_ commit: Commit, changes: [FileChange]) {
        guard readCommits.insert(commit.sha).inserted else { return }
        for change in changes {
            // A file removed and added again later stays as old as its first addition;
            // the later one counts as a change.
            if change.kind == .added {
                added[change.name] = min(added[change.name] ?? commit.date, commit.date)
            }
            lastChange[change.name] = max(lastChange[change.name] ?? commit.date, commit.date)
        }
        newestCommit = max(newestCommit ?? commit.date, commit.date)
    }

    /// The themes with their dates, where the history knows them. A change on the day of
    /// the addition doesn't count as a change.
    public func dated(_ themes: [GalleryTheme]) -> [GalleryTheme] {
        themes.map { theme in
            guard let file = theme.files.first?.name, let created = added[file] else { return theme }
            var dated = theme
            dated.created = created
            dated.changed = lastChange[file].flatMap { $0.timeIntervalSince(created) > 86_400 ? $0 : nil }
            return dated
        }
    }
}
