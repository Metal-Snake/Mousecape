import Foundation

/// Where a cape was downloaded from, stored in the cape itself (the optional `Source`
/// dictionary), so that it travels with the file: the page to credit and visit, and the
/// downloaded file's name and checksum, to notice when the author uploads a new version.
///
/// The original Mousecape ignores the key and its editor drops it on save. The values come
/// from a file, so they are untrusted: the page must be an HTTPS link, the checksum hex.
public struct CapeSource: Equatable, Sendable {
    /// The catalogue, such as `pling.com` (`GallerySite`'s raw values).
    public var site: String
    /// The theme's key in that catalogue: a number on pling.com (stored as one), a name in
    /// MaCursor's gallery.
    public var themeID: String
    public var page: URL?
    /// The downloaded file's name.
    public var fileName: String?
    /// The downloaded file's MD5, lower-case hex.
    public var md5: String?
    /// The downloaded file's SHA-256, lower-case hex, where the catalogue gives one.
    public var sha256: String?
    /// Which theme in the file, when it holds several (an archive with a Regular and a Large
    /// version): the theme's folder in the archive. An update takes the same one again.
    public var variant: String?

    /// The stored name of the catalogue. It stays "pling.com", which identifies the themes
    /// installed from it; users see the catalogue as opendesktop.org (`siteName`).
    public static let plingSite = GallerySite.pling.rawValue

    /// The catalogue as users know it: pling.com sends every visitor on to opendesktop.org,
    /// so that name is the one they have seen.
    public var siteName: String {
        GallerySite(rawValue: site)?.name ?? site
    }

    /// The gallery theme the cape came from, when its catalogue is one the gallery reads.
    public var galleryID: GalleryTheme.ID? {
        GallerySite(rawValue: site).map { GalleryTheme.ID(site: $0, key: themeID) }
    }

    public init(site: String, themeID: String, page: URL? = nil, fileName: String? = nil, md5: String? = nil,
                sha256: String? = nil, variant: String? = nil) {
        self.site = site
        self.themeID = themeID
        self.page = page
        self.fileName = fileName
        self.md5 = md5
        self.sha256 = sha256
        self.variant = variant
    }

    /// A theme from a gallery catalogue, the file it was installed from and, when the file
    /// holds several themes, which one.
    public init(theme: GalleryTheme, file: GalleryTheme.File, variant: String? = nil) {
        self.init(site: theme.site.rawValue, themeID: theme.id.key, page: theme.detailPage, fileName: file.name,
                  md5: file.md5, sha256: file.sha256, variant: variant)
    }

    init?(propertyList value: Any?) {
        guard let dict = value as? [String: Any], let site = dict[Key.site] as? String, !site.isEmpty,
              let themeID = Self.themeKey(dict[Key.themeID]) else { return nil }
        self.site = site
        self.themeID = themeID
        page = PlingCatalog.secureURL(dict[Key.page]).map(PlingCatalog.publicPage)
        fileName = (dict[Key.file] as? String).map(GalleryTheme.File.safeName)
        md5 = GalleryTheme.File.hexDigest(dict[Key.md5] as? String, length: 32)
        sha256 = GalleryTheme.File.hexDigest(dict[Key.sha256] as? String, length: 64)
        // Only ever compared, never used as a path; still, nothing odd is kept.
        variant = (dict[Key.variant] as? String).flatMap { value in
            let plain = !value.isEmpty && value.count <= 255
                && !value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
            return plain ? value : nil
        }
    }

    var propertyList: [String: Any] {
        // A number stays a number, as earlier versions wrote pling.com's ids.
        var dict: [String: Any] = [Key.site: site, Key.themeID: Int(themeID).map { $0 as Any } ?? themeID]
        dict[Key.page] = page?.absoluteString
        dict[Key.file] = fileName
        dict[Key.md5] = md5
        dict[Key.sha256] = sha256
        dict[Key.variant] = variant
        return dict
    }

    /// A theme's key from a cape file: a positive number (pling.com's ids, which also come
    /// as strings), or a plain name of up to 200 characters.
    static func themeKey(_ value: Any?) -> String? {
        if let number = PlingCatalog.integer(value) { return number > 0 ? String(number) : nil }
        guard let text = value as? String, !text.isEmpty, text.count <= 200,
              !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return text
    }

    enum Key {
        static let site = "Site"
        static let themeID = "ID"
        static let page = "Page"
        static let file = "File"
        static let md5 = "MD5"
        static let sha256 = "SHA256"
        static let variant = "Variant"
    }
}
