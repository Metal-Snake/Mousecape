import Foundation

/// The cursor themes on pling.com (the catalogue behind gnome-look.org and store.kde.org),
/// read through its public OCS API, the one KDE's "Get New Stuff" uses. This part only
/// builds the requests and reads the answers; the app does the networking.
///
/// Everything in an answer is untrusted: names and descriptions are shown as plain text,
/// links must be HTTPS, file names are cleaned before they touch the disk, and themes the
/// catalogue keeps out of apps (`ghns_excluded`) are left out here too.
public enum PlingCatalog {
    /// The OCS category of cursor themes.
    public static let cursorCategory = 107
    static let apiBase = "https://api.pling.com/ocs/v1/content/data"
    /// Themes per page. The API returns at least 10.
    public static let pageSize = 40
    /// The catalogue's name for users. pling.com, where the API lives, redirects every
    /// page to opendesktop.org, so users never see "pling.com".
    public static let siteName = "opendesktop.org"
    /// The most files read from one theme. Themes with dozens exist (Simp1e Cursors has
    /// 49, one per colour scheme); the bound keeps a crafted entry from listing thousands.
    static let maximumFiles = 100

    public enum Sort: String, CaseIterable, Identifiable, Sendable {
        case popular = "down"
        case newest = "new"         // by `created`
        /// By the last change. pling.com sorts by a time of its own, close to `changed`
        /// but not always the same: themes changed on nearby days can swap places.
        case updated = "update"
        case rating = "high"
        case name = "alpha"

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .popular: String(localized: "Most Downloaded")
            case .newest: String(localized: "Newest")
            case .updated: String(localized: "Recently Updated")
            case .rating: String(localized: "Highest Rated")
            case .name: String(localized: "Name")
            }
        }
    }

    /// One page of themes; `page` counts from 0. With `author`, only that person's themes
    /// (the API's `user`, which matches the name exactly, ignoring case).
    public static func listURL(search: String = "", sort: Sort = .popular, page: Int = 0,
                               author: String? = nil) -> URL {
        var components = URLComponents(string: apiBase)!
        components.queryItems = [
            URLQueryItem(name: "categories", value: String(cursorCategory)),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "sortmode", value: sort.rawValue),
            URLQueryItem(name: "pagesize", value: String(pageSize)),
            URLQueryItem(name: "page", value: String(max(0, page))),
        ]
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !search.isEmpty { components.queryItems?.append(URLQueryItem(name: "search", value: search)) }
        if let author = author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "user", value: author))
        }
        return components.url!
    }

    /// One theme, for download links: they are signed and expire after a while, so they are
    /// fetched again right before a download.
    public static func themeURL(id: Int) -> URL {
        URL(string: "\(apiBase)/\(id)?format=json")!
    }

    public struct Page: Sendable {
        public let themes: [GalleryTheme]
        /// All themes that match, on all pages.
        public let totalCount: Int
        /// Entries in the answer, including those left out; an empty page means the end.
        public let entryCount: Int
    }

    public enum CatalogError: LocalizedError, Equatable {
        case unreadable
        case refused(String)

        public var errorDescription: String? {
            switch self {
            case .unreadable: String(localized: "The answer from opendesktop.org could not be read.")
            case .refused(let message): String(localized: "opendesktop.org refused the request: \(message)")
            }
        }
    }

    /// Reads an answer of the list or the single theme request.
    public static func page(from data: Data) throws -> Page {
        guard let answer = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CatalogError.unreadable
        }
        guard answer["status"] as? String == "ok" else {
            let message = (answer["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "\(answer["statuscode"] ?? "?")"
            throw CatalogError.refused(message)
        }
        let entries: [[String: Any]]
        if let list = answer["data"] as? [[String: Any]] {
            entries = list
        } else if let single = answer["data"] as? [String: Any] {
            entries = [single]
        } else {
            entries = []
        }
        let themes = entries.compactMap(GalleryTheme.init(plingEntry:)).filter { !$0.isExcludedFromApps }
        let total = integer(answer["totalitems"]) ?? themes.count
        return Page(themes: themes, totalCount: total, entryCount: entries.count)
    }

    /// A theme page on www.pling.com as the page it redirects to on www.opendesktop.org,
    /// so that the link shows (and opens) where users end up. Other links stay.
    static func publicPage(_ url: URL) -> URL {
        guard let host = url.host?.lowercased(), host == "pling.com" || host == "www.pling.com",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.host = "www.opendesktop.org"
        return components.url ?? url
    }

    /// The catalogue's image cache serves smaller sizes under another path: 280 × 171
    /// instead of 770 × 540, a quarter of the bytes.
    static func smallVersion(of url: URL) -> URL {
        guard url.host == "images.pling.com", url.path.hasPrefix("/cache/") else { return url }
        var parts = url.path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count > 2 else { return url }
        parts[1] = "280x171"
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.path = "/" + parts.joined(separator: "/")
        return components?.url ?? url
    }

    /// The API sends numbers sometimes as numbers, sometimes as strings.
    static func integer(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID():
            let double = number.doubleValue
            return double.isFinite && abs(double) < 1e15 ? Int(double) : nil
        case let string as String:
            return Int(string.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    static func string(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Only HTTPS links are followed.
    static func secureURL(_ value: Any?) -> URL? {
        guard let text = string(value), let url = URL(string: text), url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false else { return nil }
        return url
    }
}

extension GalleryTheme {
    /// Licence tags as pling uses them, and how to show them.
    static let plingLicences: [(tag: String, name: String)] = [
        ("gplv3", "GPL-3.0"), ("gplv2", "GPL-2.0"), ("agplv3", "AGPL-3.0"),
        ("lgplv3", "LGPL-3.0"), ("lgplv2", "LGPL-2.1"), ("lgplv21", "LGPL-2.1"),
        ("mit-license", "MIT"), ("mit", "MIT"), ("apache-license", "Apache-2.0"),
        ("bsd-license", "BSD"), ("bsd", "BSD"), ("mpl", "MPL-2.0"),
        ("cc0", "CC0"), ("cc-by", "CC BY"), ("cc-by-sa", "CC BY-SA"), ("cc-by-nc", "CC BY-NC"),
        ("cc-by-nc-sa", "CC BY-NC-SA"), ("cc-by-nd", "CC BY-ND"), ("cc-by-nc-nd", "CC BY-NC-ND"),
        ("public-domain", "Public Domain"), ("artistic-license", "Artistic-2.0"),
    ]

    /// A theme from an entry of the pling catalogue; nil without an id or a name.
    init?(plingEntry entry: [String: Any]) {
        guard let number = PlingCatalog.integer(entry["id"]), number > 0,
              let name = PlingCatalog.string(entry["name"]) else { return nil }
        let previews = (1...9).compactMap { PlingCatalog.secureURL(entry["previewpic\($0)"]) }
        let tags = Set((PlingCatalog.string(entry["tags"]) ?? "").lowercased().split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) })
        let files: [File] = (1...PlingCatalog.maximumFiles).compactMap { number in
            guard let url = PlingCatalog.secureURL(entry["downloadlink\(number)"]) else { return nil }
            let name = File.safeName(PlingCatalog.string(entry["downloadname\(number)"]) ?? url.lastPathComponent)
            let kilobytes = PlingCatalog.integer(entry["downloadsize\(number)"])
            return File(id: number, name: name, url: url, size: kilobytes.flatMap { $0 > 0 ? $0 * 1024 : nil },
                        md5: File.hexDigest(PlingCatalog.string(entry["downloadmd5sum\(number)"]), length: 32))
        }
        self.init(
            id: ID(site: .pling, key: String(number)),
            name: PlainText.from(html: name),
            author: PlingCatalog.string(entry["personid"]) ?? String(localized: "Unknown"),
            summary: PlainText.from(html: PlingCatalog.string(entry["summary"]) ?? ""),
            description: PlainText.from(html: PlingCatalog.string(entry["description"]) ?? ""),
            detailPage: PlingCatalog.secureURL(entry["detailpage"]).map(PlingCatalog.publicPage),
            previews: previews,
            thumbnail: (PlingCatalog.secureURL(entry["smallpreviewpic1"]) ?? previews.first).map { PlingCatalog.smallVersion(of: $0) },
            downloads: max(0, PlingCatalog.integer(entry["downloads"]) ?? 0),
            score: min(100, max(0, PlingCatalog.integer(entry["score"]) ?? 50)),
            licence: Self.plingLicences.first { tags.contains($0.tag) }?.name,
            created: PlingCatalog.string(entry["created"]).flatMap { try? Date($0, strategy: .iso8601) },
            changed: PlingCatalog.string(entry["changed"]).flatMap { try? Date($0, strategy: .iso8601) },
            files: files,
            isExcludedFromApps: (PlingCatalog.integer(entry["ghns_excluded"]) ?? 0) != 0)
    }

    /// The theme's number on pling.com, for its own request; nil for other catalogues.
    public var plingID: Int? {
        site == .pling ? Int(id.key) : nil
    }
}

/// HTML from the catalogue as plain text: tags removed, line breaks kept, entities decoded.
enum PlainText {
    static func from(html: String) -> String {
        var text = html.replacingOccurrences(of: "\r\n", with: "\n")
        // Line breaks the HTML makes, before the tags go.
        text = text.replacingOccurrences(of: #"<\s*br\s*/?\s*>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<\s*/\s*(p|div|li|h[1-6])\s*>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<\s*li[^>]*>"#, with: "• ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
                                "#39": "'", "hellip": "…", "ndash": "–", "mdash": "—"]

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = Substring(text)
        while let ampersand = rest.firstIndex(of: "&") {
            result += rest[..<ampersand]
            let afterAmpersand = rest.index(after: ampersand)
            guard let semicolon = rest[afterAmpersand...].prefix(10).firstIndex(of: ";") else {
                result += "&"
                rest = rest[afterAmpersand...]
                continue
            }
            let entity = String(rest[afterAmpersand..<semicolon])
            if let replacement = named[entity.lowercased()] ?? numericEntity(entity) {
                result += replacement
            } else {
                result += rest[ampersand...semicolon]
            }
            rest = rest[rest.index(after: semicolon)...]
        }
        return result + rest
    }

    private static func numericEntity(_ entity: String) -> String? {
        guard entity.hasPrefix("#") else { return nil }
        let digits = entity.dropFirst()
        let value = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        guard let value, let scalar = Unicode.Scalar(value), value >= 32 else { return nil }
        return String(Character(scalar))
    }
}
