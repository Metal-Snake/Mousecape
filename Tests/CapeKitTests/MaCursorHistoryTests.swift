import Foundation
import Testing
@testable import CapeKit

/// The dates of MaCursor's themes from the git history, and the marks for themes added
/// since the last visit. The answers are made up, in the shape GitHub's API sends.

private func sha(_ number: Int) -> String {
    String(format: "%040x", number)
}

private func day(_ text: String) throws -> Date {
    try Date("\(text)T12:00:00Z", strategy: .iso8601)
}

private func commitList(_ commits: [(Int, String)]) throws -> Data {
    try JSONSerialization.data(withJSONObject: commits.map { number, date in
        ["sha": sha(number), "commit": ["committer": ["date": "\(date)T12:00:00Z"]]]
    })
}

private func commitFiles(_ files: [(String, String)]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["files": files.map { ["filename": $0.0, "status": $0.1] }])
}

@Test func readsTheCommitList() throws {
    var list = try JSONSerialization.jsonObject(with: commitList([(1, "2026-06-03"), (2, "2026-11-20")])) as! [[String: Any]]
    list.append(["sha": "not-hex", "commit": ["committer": ["date": "2026-11-21T00:00:00Z"]]])
    list.append(["sha": sha(3)])
    let (commits, isLastPage) = try MaCursorHistory.commits(from: JSONSerialization.data(withJSONObject: list))
    #expect(commits.map(\.sha) == [sha(1), sha(2)])
    #expect(commits[1].date == (try day("2026-11-20")))
    #expect(isLastPage)
    #expect(throws: MaCursorGallery.IndexError.unreadable) { try MaCursorHistory.commits(from: Data("{}".utf8)) }
}

/// Only `.cursor` files right in `themes/`, with plain names; renamed counts as added,
/// removed not at all.
@Test func readsACommitsThemeFiles() throws {
    let data = try commitFiles([
        ("themes/Haand.cursor", "added"), ("themes/Blau.cursor", "modified"), ("themes/Moved.cursor", "renamed"),
        ("themes/Gone.cursor", "removed"), ("themes/sub/Deep.cursor", "added"), ("themes/README.md", "added"),
        ("docs/Other.cursor", "added"), ("themes/Odd name.cursor", "added"),
    ])
    let (changes, isLastPage) = try MaCursorHistory.fileChanges(from: data)
    #expect(changes == [.init(name: "Haand.cursor", kind: .added), .init(name: "Blau.cursor", kind: .changed),
                        .init(name: "Moved.cursor", kind: .added)])
    #expect(isLastPage)
}

/// The earliest addition and the latest change win, in whatever order the commits come;
/// each commit counts once; a change on the day of the addition isn't one.
@Test func datesThemesFromTheHistory() throws {
    var history = MaCursorHistory()
    let first = MaCursorHistory.Commit(sha: sha(1), date: try day("2026-06-03"))
    let later = MaCursorHistory.Commit(sha: sha(2), date: try day("2026-11-20"))
    history.record(later, changes: [.init(name: "Haand.cursor", kind: .changed), .init(name: "Blau.cursor", kind: .added)])
    history.record(first, changes: [.init(name: "Haand.cursor", kind: .added)])
    history.record(first, changes: [.init(name: "Other.cursor", kind: .added)])      // read again: ignored
    #expect(!history.needsReading(first))
    #expect(history.newestCommit == later.date)
    #expect(history.added["Other.cursor"] == nil)

    let index = try MaCursorGallery.themes(from: JSONSerialization.data(withJSONObject: ["themes": [
        ["identifier": "Haand", "file": "Haand.cursor", "sha256": String(repeating: "a", count: 64)],
        ["identifier": "Blau", "file": "Blau.cursor", "sha256": String(repeating: "b", count: 64)],
        ["identifier": "Unknown", "file": "Unknown.cursor", "sha256": String(repeating: "c", count: 64)],
    ]]))
    let dated = history.dated(index)
    #expect(dated[0].created == first.date)
    #expect(dated[0].changed == later.date)
    #expect(dated[1].created == later.date)
    #expect(dated[1].changed == nil)
    #expect(dated[2].created == nil)

    // Kept between launches.
    let stored = try JSONDecoder().decode(MaCursorHistory.self, from: JSONEncoder().encode(history))
    #expect(stored == history)
}

/// The next look asks only from the newest commit read on.
@Test func asksOnlyForNewerCommits() throws {
    let first = MaCursorHistory.commitListURL(since: nil, page: 1)
    #expect(first.absoluteString == "https://api.github.com/repos/writronic/MaCursor/commits?path=themes&per_page=100&page=1")
    let later = MaCursorHistory.commitListURL(since: try day("2026-11-20"), page: 2)
    #expect(later.absoluteString.contains("since=2026-11-20T12:00:00Z"))
    #expect(later.absoluteString.contains("page=2"))
    #expect(MaCursorHistory.commitURL(sha: sha(7), page: 1).absoluteString.hasSuffix("/\(sha(7))?per_page=300&page=1"))
}

/// New on opendesktop.org: added after the last visit. New in MaCursor's gallery: not
/// among the themes seen. Nothing is new on the first visit.
@Test func marksThemesAddedSinceTheLastVisit() throws {
    let lastVisit = try day("2026-12-01")
    let older = GalleryTheme(id: .init(site: .pling, key: "1"), name: "Old", author: "a",
                             created: try day("2026-11-01"), files: [])
    let newer = GalleryTheme(id: .init(site: .pling, key: "2"), name: "New", author: "a",
                             created: try day("2026-12-10"), files: [])
    let visit = GalleryVisit(date: lastVisit)
    #expect(!visit.isNew(older))
    #expect(visit.isNew(newer))
    #expect(!GalleryVisit().isNew(newer))

    let haand = GalleryTheme(id: .init(site: .maCursor, key: "Haand"), name: "Haand", author: "a", files: [])
    let blau = GalleryTheme(id: .init(site: .maCursor, key: "Blau"), name: "Blau", author: "a", files: [])
    let firstVisit = GalleryVisit().visited(at: lastVisit, site: .maCursor, themes: [haand])
    #expect(!GalleryVisit().isNew(blau))
    #expect(firstVisit.seenThemes == ["Haand"])
    #expect(!firstVisit.isNew(haand))
    #expect(firstVisit.isNew(blau))
    // Themes seen once stay seen, also when the index leaves them out for a while.
    let secondVisit = firstVisit.visited(at: .now, site: .maCursor, themes: [blau])
    #expect(secondVisit.seenThemes == ["Haand", "Blau"])
}
