import Foundation

/// The online catalogues the gallery reads. The raw value is what a cape's `Source` stores
/// as its `Site`, so it never changes.
public enum GallerySite: String, CaseIterable, Identifiable, Sendable {
    /// opendesktop.org (gnome-look.org), through pling.com's API: `PlingCatalog`.
    case pling = "pling.com"
    /// MaCursor's Theme Gallery, an index of `.cursor` themes in one GitHub release:
    /// `MaCursorGallery`.
    case maCursor = "macursor"

    public var id: String { rawValue }

    /// The catalogue as users know it. pling.com sends every visitor on to opendesktop.org,
    /// so that name is the one they have seen.
    public var name: String {
        switch self {
        case .pling: PlingCatalog.siteName
        case .maCursor: String(localized: "MaCursor Gallery")
        }
    }

    /// Where the gallery's own web page is, for a link when a theme has none of its own.
    public var homePage: URL {
        switch self {
        case .pling: URL(string: "https://www.opendesktop.org/browse?cat=107")!
        case .maCursor: MaCursorGallery.releasePage
        }
    }
}

/// A cursor theme in one of the online catalogues. What a catalogue doesn't tell (MaCursor's
/// gallery has no downloads, ratings or dates) is nil.
public struct GalleryTheme: Identifiable, Hashable, Sendable {
    /// The catalogue and the theme's key in it: a number on pling.com, a name in MaCursor's
    /// gallery. Stored in a cape's `Source`.
    public struct ID: Hashable, Sendable {
        public let site: GallerySite
        public let key: String

        public init(site: GallerySite, key: String) {
            self.site = site
            self.key = key
        }
    }

    /// A file to download; most themes have one, some offer variants.
    public struct File: Identifiable, Hashable, Sendable {
        /// Its number in the entry (1, 2, …).
        public let id: Int
        /// The name as given by the catalogue, cleaned (see `safeName`).
        public let name: String
        public let url: URL
        /// In bytes; nil when unknown.
        public let size: Int?
        /// Lower-case hex, to check the download; nil when the catalogue gives none.
        public let md5: String?
        /// Lower-case hex, the same; MaCursor's gallery gives this one.
        public let sha256: String?

        public init(id: Int, name: String, url: URL, size: Int?, md5: String? = nil, sha256: String? = nil) {
            self.id = id
            self.name = name
            self.url = url
            self.size = size
            self.md5 = md5
            self.sha256 = sha256
        }
    }

    public let id: ID
    public let name: String
    public let author: String
    /// Plain text, without the HTML of the catalogue.
    public let summary: String
    public let description: String
    public let detailPage: URL?
    /// Large previews, in order.
    public let previews: [URL]
    /// A small preview for the grid.
    public let thumbnail: URL?
    public let downloads: Int?
    /// 0 to 100; 50 means no votes either way.
    public let score: Int?
    /// The score as pling.com shows it: 0.0 to 10.0.
    public var rating: Double? { score.map { Double($0) / 10 } }
    /// The licence named in the tags, such as "GPL-3.0"; nil when none is named.
    public let licence: String?
    /// When the theme was put on the catalogue; "Newest" sorts by this. For MaCursor's
    /// gallery it comes later, from the history (`MaCursorHistory`).
    public internal(set) var created: Date?
    /// When it was last changed (a new file, a new description).
    public internal(set) var changed: Date?
    public let files: [File]
    /// The catalogue keeps this theme out of apps; it is only offered on the website.
    public let isExcludedFromApps: Bool

    public var site: GallerySite { id.site }

    public init(id: ID, name: String, author: String, summary: String = "", description: String = "",
                detailPage: URL? = nil, previews: [URL] = [], thumbnail: URL? = nil, downloads: Int? = nil,
                score: Int? = nil, licence: String? = nil, created: Date? = nil, changed: Date? = nil,
                files: [File], isExcludedFromApps: Bool = false) {
        self.id = id
        self.name = name
        self.author = author
        self.summary = summary
        self.description = description
        self.detailPage = detailPage
        self.previews = previews
        self.thumbnail = thumbnail
        self.downloads = downloads
        self.score = score
        self.licence = licence
        self.created = created
        self.changed = changed
        self.files = files
        self.isExcludedFromApps = isExcludedFromApps
    }

    /// Whether the theme fits a search in its name or its author's, as pling.com's own
    /// search does, and comes from `author` when one is given. For the installed themes and
    /// MaCursor's gallery, which are filtered here rather than by a server.
    public func matches(search: String, author: String? = nil) -> Bool {
        if let author, !author.isEmpty, self.author.caseInsensitiveCompare(author) != .orderedSame { return false }
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return search.isEmpty || name.localizedCaseInsensitiveContains(search)
            || self.author.localizedCaseInsensitiveContains(search)
    }
}

extension GalleryTheme {
    /// The newer version of an installed file: the file of the same name when its checksum
    /// changed. A file under a new name (authors often put the version in it) counts only
    /// when it is the theme's single candidate; with several variants, which one replaced
    /// the installed one can't be told. Without a checksum from the install, nothing can be
    /// told either. The installed checksums are compared with the file's of the same kind.
    public func updatedFile(installedName: String?, installedMD5: String?, installedSHA256: String? = nil,
                            among candidates: [File]) -> File? {
        guard installedMD5 != nil || installedSHA256 != nil else { return nil }
        /// Whether the file differs from the installed one; nil when no checksum of the same
        /// kind exists on both sides.
        func differs(_ file: File) -> Bool? {
            if let installedSHA256, let sha256 = file.sha256 { return sha256 != installedSHA256 }
            if let installedMD5, let md5 = file.md5 { return md5 != installedMD5 }
            return nil
        }
        if let installedName, let sameName = candidates.first(where: { $0.name == installedName }) {
            return differs(sameName) == true ? sameName : nil
        }
        guard candidates.count == 1, let only = candidates.first, differs(only) == true else { return nil }
        return only
    }
}

extension GalleryTheme.File {
    /// A file name that is safe to create: the last path part only, without control
    /// characters, not hidden, not empty.
    static func safeName(_ name: String) -> String {
        let last = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        var cleaned = String(last.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && $0 != ":" })
        while cleaned.hasPrefix(".") || cleaned.hasPrefix("~") { cleaned.removeFirst() }
        cleaned = cleaned.trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "download" : String(cleaned.prefix(200))
    }

    /// Lower-case hex of the given length, or nil: checksums from a catalogue or a cape file
    /// are untrusted.
    static func hexDigest(_ value: String?, length: Int) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespaces).lowercased(), value.count == length,
              value.allSatisfy(\.isHexDigit) else { return nil }
        return value
    }
}
