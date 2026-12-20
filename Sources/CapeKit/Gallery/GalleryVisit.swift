import Foundation

/// The last visit to a catalogue, to mark the themes added since. The app keeps one per
/// catalogue, reads it when the gallery first shows that catalogue, and stores the new
/// visit right away; the marks of this session come from the one read.
///
/// On opendesktop.org a theme is new when it was added after the visit (the catalogue
/// gives the date). MaCursor's gallery is small, and its dates come later or not at all
/// (`MaCursorHistory`), so the visit keeps the keys of all its themes instead, and a
/// theme is new when it wasn't among them. On the first visit nothing is new.
public struct GalleryVisit: Codable, Equatable, Sendable {
    public var date: Date?
    /// The keys of the themes seen, for catalogues small enough to list (MaCursor's).
    public var seenThemes: Set<String> = []

    public init(date: Date? = nil, seenThemes: Set<String> = []) {
        self.date = date
        self.seenThemes = seenThemes
    }

    /// Whether the theme came to the catalogue after this visit.
    public func isNew(_ theme: GalleryTheme) -> Bool {
        switch theme.site {
        case .pling:
            guard let date, let created = theme.created else { return false }
            return created > date
        case .maCursor:
            return !seenThemes.isEmpty && !seenThemes.contains(theme.id.key)
        }
    }

    /// This visit, made `now`, with `themes` shown: for MaCursor's gallery its whole index,
    /// added to what was seen before (a theme removed and put back isn't new again).
    public func visited(at now: Date, site: GallerySite, themes: [GalleryTheme]) -> GalleryVisit {
        var visit = self
        visit.date = now
        if site == .maCursor {
            visit.seenThemes.formUnion(themes.filter { $0.site == .maCursor }.map(\.id.key))
        }
        return visit
    }
}
