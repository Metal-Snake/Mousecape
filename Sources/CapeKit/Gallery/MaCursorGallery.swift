import Foundation

/// MaCursor's Theme Gallery: one GitHub release (`gallery` in writronic/MaCursor) that holds
/// `.cursor` themes, a preview PNG for each and `gallery.json`, the index MaCursor's own
/// gallery reads. This part only builds the URLs and reads the index; the app does the
/// networking.
///
/// The index is untrusted. Only names that are plain file names are taken, and every link is
/// built here from the fixed release address and such a name, never taken from the index.
/// Each theme comes with a SHA-256 checksum, so a download is checked before it is imported.
public enum MaCursorGallery {
    static let releaseBase = "https://github.com/writronic/MaCursor/releases/download/gallery/"
    public static let indexURL = URL(string: releaseBase + "gallery.json")!
    /// The release on GitHub, the gallery's only web page.
    public static let releasePage = URL(string: "https://github.com/writronic/MaCursor/releases/tag/gallery")!
    /// The index is about 40 KB for 102 themes; MaCursor itself stops at 2 MB and 1000
    /// entries.
    public static let maximumIndexSize = 2 * 1024 * 1024
    static let maximumEntries = 1000
    /// The largest theme in the gallery is 15 MB.
    static let maximumThemeSize = 64 * 1024 * 1024
    /// Names and creators are short; this keeps a crafted index from filling the window.
    static let maximumTextLength = 200

    public enum IndexError: LocalizedError, Equatable {
        case unreadable

        public var errorDescription: String? {
            String(localized: "The index of the MaCursor Gallery could not be read.")
        }
    }

    /// Reads `gallery.json`: `{"themes": [{identifier, name, creator, file, picture, sha256,
    /// size, pictureSha256}, …]}`. Entries that break a rule are left out, not the whole
    /// index. In the index's order, which is by name.
    public static func themes(from data: Data) throws -> [GalleryTheme] {
        guard data.count <= maximumIndexSize,
              let index = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = index["themes"] as? [[String: Any]] else {
            throw IndexError.unreadable
        }
        var seen: Set<String> = []
        return entries.prefix(maximumEntries).compactMap { entry in
            guard let theme = theme(from: entry), seen.insert(theme.id.key).inserted else { return nil }
            return theme
        }
    }

    static func theme(from entry: [String: Any]) -> GalleryTheme? {
        guard let identifier = entry["identifier"] as? String, isPlainName(identifier),
              let file = entry["file"] as? String, isPlainName(file),
              file.lowercased().hasSuffix("." + MaCursorTheme.fileExtension),
              let fileURL = url(for: file),
              let sha256 = GalleryTheme.File.hexDigest(entry["sha256"] as? String, length: 64) else { return nil }
        // A theme the index says is too large isn't offered; one without a size still is,
        // and the download stops at the app's limit.
        let declaredSize = PlingCatalog.integer(entry["size"])
        if let declaredSize, declaredSize > maximumThemeSize { return nil }
        let size = declaredSize.flatMap { $0 > 0 ? $0 : nil }
        let picture = (entry["picture"] as? String).flatMap { isPlainName($0) ? url(for: $0) : nil }
        let name = text(entry["name"]) ?? identifier
        return GalleryTheme(
            id: GalleryTheme.ID(site: .maCursor, key: identifier),
            name: name,
            author: text(entry["creator"]) ?? String(localized: "Unknown"),
            previews: picture.map { [$0] } ?? [],
            thumbnail: picture,
            files: [GalleryTheme.File(id: 1, name: file, url: fileURL, size: size, sha256: sha256)])
    }

    /// A file of the release. The name must already be plain (`isPlainName`).
    static func url(for name: String) -> URL? {
        URL(string: releaseBase + name)
    }

    /// Letters, digits, dot, dash and underscore, not starting with a dot: the rule MaCursor
    /// checks its own index against. Such a name can't leave a folder or a URL path.
    static func isPlainName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 200, !name.hasPrefix(".") else { return false }
        return name.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || "._-".unicodeScalars.contains(scalar))
        }
    }

    /// A name or creator as plain text on one line, or nil when empty.
    static func text(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let line = String(string.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : Character($0) })
            .trimmingCharacters(in: .whitespaces)
        return line.isEmpty ? nil : String(line.prefix(maximumTextLength))
    }
}
