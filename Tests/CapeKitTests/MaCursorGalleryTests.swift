import Foundation
import Testing
@testable import CapeKit

/// Reading the index of MaCursor's Theme Gallery (`gallery.json`). The entries are made up,
/// in the shape the index has.

private let checksum = String(repeating: "ab", count: 32)

private func index(_ entries: [[String: Any]]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["themes": entries])
}

private func entry(_ identifier: String, file: String? = nil, sha256: String = checksum,
                   size: Any = 1_436_926) -> [String: Any] {
    ["identifier": identifier, "name": "A White Glove Cursor", "creator": "oba",
     "file": file ?? "\(identifier).cursor", "picture": "\(identifier).png",
     "sha256": sha256.uppercased(), "size": size, "pictureSha256": checksum]
}

@Test func readsAThemeFromTheIndex() throws {
    let themes = try MaCursorGallery.themes(from: index([entry("AWhiteGloveCursor")]))
    let theme = try #require(themes.first)
    #expect(theme.id == GalleryTheme.ID(site: .maCursor, key: "AWhiteGloveCursor"))
    #expect(theme.name == "A White Glove Cursor")
    #expect(theme.author == "oba")
    #expect(theme.plingID == nil)
    // What the index doesn't tell stays unknown, not zero.
    #expect(theme.downloads == nil)
    #expect(theme.rating == nil)
    #expect(theme.licence == nil)
    #expect(theme.detailPage == nil)
    // Links come from the release's address and the plain name.
    let base = "https://github.com/writronic/MaCursor/releases/download/gallery/"
    #expect(theme.thumbnail?.absoluteString == base + "AWhiteGloveCursor.png")
    #expect(theme.previews == [theme.thumbnail])
    let file = try #require(theme.files.first)
    #expect(theme.files.count == 1)
    #expect(file.name == "AWhiteGloveCursor.cursor")
    #expect(file.url.absoluteString == base + "AWhiteGloveCursor.cursor")
    #expect(file.size == 1_436_926)
    #expect(file.sha256 == checksum)
    #expect(file.md5 == nil)
}

/// An entry that breaks a rule is left out, the rest of the index stays.
@Test func leavesOutBrokenEntries() throws {
    var noName = entry("NoName")
    noName["name"] = "  "
    noName["creator"] = 5
    let entries: [[String: Any]] = [
        entry("../Escape"),
        entry("Path", file: "../../evil.cursor"),
        entry("Query", file: "x.cursor?y=1"),
        entry("Hidden", file: ".hidden.cursor"),
        entry("NotACursor", file: "NotACursor.zip"),
        entry("BadChecksum", sha256: "1234"),
        entry("TooLarge", size: MaCursorGallery.maximumThemeSize + 1),
        entry("Ünicode"),
        entry("Good"),
        entry("Good"),                      // a second entry with the same key
        noName,
        ["identifier": "Missing"],
    ]
    let themes = try MaCursorGallery.themes(from: index(entries))
    #expect(themes.map(\.id.key) == ["Good", "NoName"])
    // Without a name the identifier shows; without a creator, "Unknown".
    #expect(themes[1].name == "NoName")
    #expect(themes[1].author == String(localized: "Unknown"))
}

@Test func refusesAnUnreadableIndex() throws {
    #expect(throws: MaCursorGallery.IndexError.unreadable) { try MaCursorGallery.themes(from: Data("<html>".utf8)) }
    #expect(throws: MaCursorGallery.IndexError.unreadable) {
        try MaCursorGallery.themes(from: JSONSerialization.data(withJSONObject: ["themes": "none"]))
    }
    let huge = Data(count: MaCursorGallery.maximumIndexSize + 1)
    #expect(throws: MaCursorGallery.IndexError.unreadable) { try MaCursorGallery.themes(from: huge) }
}

/// Names and creators are one line of plain text, of bounded length.
@Test func cleansTexts() {
    #expect(MaCursorGallery.text("A\nB\u{0}C ") == "A B C")
    #expect(MaCursorGallery.text(String(repeating: "x", count: 500))?.count == MaCursorGallery.maximumTextLength)
    #expect(MaCursorGallery.text(42) == nil)
}

/// A cape from MaCursor's gallery stores the theme's name as its key and the SHA-256, and
/// finds its theme again.
@Test func sourceOfAMaCursorTheme() throws {
    let theme = try #require(try MaCursorGallery.themes(from: index([entry("Haand")])).first)
    let file = try #require(theme.files.first)
    var cape = Cape(identifier: "local.haand", name: "Haand", author: "oba")
    cape.source = CapeSource(theme: theme, file: file)
    let read = try Cape(propertyListData: cape.propertyListData())
    #expect(read.source == cape.source)
    #expect(read.source?.site == "macursor")
    #expect(read.source?.themeID == "Haand")
    #expect(read.source?.sha256 == checksum)
    #expect(read.source?.galleryID == theme.id)
    #expect(read.source?.siteName == GallerySite.maCursor.name)
    #expect(read.propertyList["Source"].flatMap { ($0 as? [String: Any])?["ID"] as? String } == "Haand")
}

/// pling.com's ids stay numbers in the file, as earlier versions wrote them; an unknown
/// site keeps its key but belongs to no gallery.
@Test func themeKeysInCapeFiles() throws {
    let pling = CapeSource(site: CapeSource.plingSite, themeID: "1393084")
    let stored = try #require(pling.propertyList["ID"] as? Int)
    #expect(stored == 1393084)
    #expect(pling.galleryID == GalleryTheme.ID(site: .pling, key: "1393084"))
    #expect(CapeSource(site: "example.org", themeID: "x").galleryID == nil)
    #expect(CapeSource.themeKey(0) == nil)
    #expect(CapeSource.themeKey("") == nil)
    #expect(CapeSource.themeKey("a\u{7}b") == nil)
    #expect(CapeSource.themeKey(" 12 ") == "12")
}

/// MaCursor's themes are compared by SHA-256: a new version under the same name is an
/// update, the same checksum is not.
@Test func findsUpdatesBySHA256() throws {
    let theme = try #require(try MaCursorGallery.themes(from: index([entry("Haand")])).first)
    let files = theme.files
    #expect(theme.updatedFile(installedName: "Haand.cursor", installedMD5: nil, installedSHA256: checksum,
                              among: files) == nil)
    let older = String(repeating: "cd", count: 32)
    #expect(theme.updatedFile(installedName: "Haand.cursor", installedMD5: nil, installedSHA256: older,
                              among: files)?.name == "Haand.cursor")
    // An MD5 from the install says nothing about a file that has only a SHA-256.
    #expect(theme.updatedFile(installedName: "Haand.cursor", installedMD5: String(repeating: "a", count: 32),
                              among: files) == nil)
}

/// The installed themes and MaCursor's gallery are filtered here, by name and creator.
@Test func searchesMaCursorThemes() throws {
    let theme = try #require(try MaCursorGallery.themes(from: index([entry("Haand")])).first)
    #expect(theme.matches(search: "glove"))
    #expect(theme.matches(search: "OBA"))
    #expect(!theme.matches(search: "bibata"))
    #expect(theme.matches(search: "", author: "oba"))
}
