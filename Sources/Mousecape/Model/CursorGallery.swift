import Foundation
import CryptoKit
import Observation
import os
import CapeKit

/// The cursor themes of a catalogue and their downloads: opendesktop.org (through
/// pling.com's API) page by page, or MaCursor's Theme Gallery from its one index. The app
/// goes online only here, when the gallery window is open; nothing runs in the background.
@MainActor @Observable
final class CursorGallery {
    /// All themes in the catalogue, or only those installed from here (to look for updates).
    enum Scope: Hashable {
        case all
        case installed
    }

    var search = ""
    /// The catalogue shown; the gallery opens with the one chosen last.
    var site: GallerySite = CursorGallery.savedSite {
        didSet { UserDefaults.standard.set(site.rawValue, forKey: Self.siteKey) }
    }

    static let siteKey = "gallerySite"

    static var savedSite: GallerySite {
        UserDefaults.standard.string(forKey: siteKey).flatMap(GallerySite.init(rawValue:)) ?? .pling
    }

    /// The order of the themes on opendesktop.org; the gallery opens with the one chosen
    /// last. MaCursor's gallery has only its own order, by name.
    var sort: PlingCatalog.Sort = CursorGallery.savedSort {
        didSet { UserDefaults.standard.set(sort.rawValue, forKey: Self.sortKey) }
    }

    static let sortKey = "galleryOrder"

    /// The order chosen last (the API's name for it), or Most Downloaded.
    static var savedSort: PlingCatalog.Sort {
        UserDefaults.standard.string(forKey: sortKey).flatMap(PlingCatalog.Sort.init(rawValue:)) ?? .popular
    }
    var scope: Scope = .all
    /// Only this author's themes (pling.com user name, MaCursor's creator), or nil for
    /// everyone's.
    var author: String?
    /// The themes of a catalogue installed from the gallery whose capes are still in the
    /// library (set by the app model, which knows the library).
    @ObservationIgnored var installedThemeIDs: (GallerySite) -> [GalleryTheme.ID] = { _ in [] }
    private(set) var themes: [GalleryTheme] = []
    private(set) var totalCount = 0
    private(set) var isLoading = false
    private(set) var reachedEnd = false
    var errorMessage: String?
    /// Themes being downloaded, by id.
    private(set) var downloading: Set<GalleryTheme.ID> = []
    /// MaCursor's index, read once while the window is open: it holds every theme, and
    /// search and filters work on it here.
    @ObservationIgnored private var maCursorIndex: [GalleryTheme]?

    @ObservationIgnored private var nextPage = 0
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Counts reloads. A cancelled load still runs to its end; only the current one may
    /// change the state. Otherwise a reload while a page was loading (a search typed
    /// right after opening, or More by, which changes three settings at once) found
    /// isLoading still set, loaded nothing, and showed "No Results".
    @ObservationIgnored private var generation = 0

    /// All themes by `author` in the catalogue shown: leaves Installed and the search,
    /// which would hide most of them. The view reloads on the change.
    func showThemes(by author: String) {
        search = ""
        scope = .all
        self.author = author
    }

    /// Starts over with the current search and order.
    func reload() {
        loadTask?.cancel()
        generation += 1
        isLoading = false
        themes = []
        totalCount = 0
        nextPage = 0
        reachedEnd = false
        errorMessage = nil
        loadMore()
    }

    /// The next page, unless one is loading or there are no more.
    func loadMore() {
        guard !isLoading, !reachedEnd else { return }
        isLoading = true
        if site == .maCursor {
            loadMaCursor()
            return
        }
        if scope == .installed {
            loadInstalled()
            return
        }
        let url = PlingCatalog.listURL(search: search, sort: sort, page: nextPage, author: author)
        let current = generation
        loadTask = Task {
            defer { if generation == current { isLoading = false } }
            do {
                let page = try PlingCatalog.page(from: try await Downloader.data(from: url, site: .pling))
                guard !Task.isCancelled, generation == current else { return }
                // A theme can move to another page between two requests; show it once.
                let known = Set(themes.map(\.id))
                themes += page.themes.filter { !known.contains($0.id) }
                totalCount = page.totalCount
                nextPage += 1
                reachedEnd = page.entryCount == 0 || nextPage * PlingCatalog.pageSize >= page.totalCount
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                if generation == current { errorMessage = error.localizedDescription }
            }
        }
    }

    /// The installed themes, one request each (there are only a few), in the chosen order;
    /// the search filters them by name and author, as pling.com's own search does.
    private func loadInstalled() {
        let ids = installedThemeIDs(.pling).compactMap { Int($0.key) }
        let search = search, author = author
        let sort = sort
        let current = generation
        loadTask = Task {
            defer { if generation == current { isLoading = false } }
            var found: [GalleryTheme] = []
            for id in ids {
                guard !Task.isCancelled else { return }
                do {
                    let answer = try await Downloader.data(from: PlingCatalog.themeURL(id: id), site: .pling)
                    found += try PlingCatalog.page(from: answer).themes
                } catch {
                    if generation == current { errorMessage = error.localizedDescription }   // the others still show
                }
            }
            guard !Task.isCancelled, generation == current else { return }
            found = found.filter { $0.matches(search: search, author: author) }
            themes = found.sorted { first, second in
                switch sort {
                case .popular: (first.downloads ?? 0) > (second.downloads ?? 0)
                case .newest: (first.created ?? .distantPast) > (second.created ?? .distantPast)
                case .updated: (first.changed ?? .distantPast) > (second.changed ?? .distantPast)
                case .rating: (first.score ?? 0) > (second.score ?? 0)
                case .name: first.name.localizedStandardCompare(second.name) == .orderedAscending
                }
            }
            totalCount = themes.count
            reachedEnd = true
        }
    }

    /// MaCursor's gallery: its index, read on the first load, filtered by the search, the
    /// author and Installed. All on one page, in the index's order (by name).
    private func loadMaCursor() {
        let search = search, author = author, scope = scope
        let installed = Set(installedThemeIDs(.maCursor))
        let current = generation
        loadTask = Task {
            defer { if generation == current { isLoading = false } }
            do {
                let index = try await maCursorThemes()
                guard !Task.isCancelled, generation == current else { return }
                themes = index.filter { theme in
                    theme.matches(search: search, author: author) && (scope == .all || installed.contains(theme.id))
                }
                totalCount = themes.count
                reachedEnd = true
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                if generation == current { errorMessage = error.localizedDescription }
            }
        }
    }

    /// MaCursor's index, from the copy read earlier unless `fresh`.
    private func maCursorThemes(fresh: Bool = false) async throws -> [GalleryTheme] {
        if !fresh, let maCursorIndex { return maCursorIndex }
        let data = try await Downloader.data(from: MaCursorGallery.indexURL, site: .maCursor,
                                             maximumSize: MaCursorGallery.maximumIndexSize)
        let index = try MaCursorGallery.themes(from: data)
        maCursorIndex = index
        return index
    }

    /// The theme's files as its catalogue gives them now. On opendesktop.org the links in a
    /// list are signed and expire, so the theme is fetched again for fresh ones; MaCursor's
    /// index is read again, as a theme's checksum changes with each new version.
    private func currentFiles(of theme: GalleryTheme) async throws -> [GalleryTheme.File] {
        switch theme.site {
        case .pling:
            guard let number = theme.plingID else { return [] }
            let answer = try await Downloader.data(from: PlingCatalog.themeURL(id: number), site: .pling)
            return try PlingCatalog.page(from: answer).themes.first { $0.id == theme.id }?.files ?? []
        case .maCursor:
            return try await maCursorThemes(fresh: true).first { $0.id == theme.id }?.files ?? []
        }
    }

    /// The files of a theme Mousecape can import: archives of Windows or Linux themes,
    /// capes and MaCursor themes.
    static func installableFiles(of theme: GalleryTheme) -> [GalleryTheme.File] {
        theme.files.filter { isInstallable($0.name) }
    }

    static func isInstallable(_ fileName: String) -> Bool {
        let url = URL(fileURLWithPath: fileName)
        let ext = url.pathExtension.lowercased()
        return ThemeImport.isArchive(url) || ext == "cape" || ext == MaCursorTheme.fileExtension
    }

    /// Downloads `files` of a theme, each into a new temporary folder, and checks them; the
    /// caller imports them and removes the folders. The catalogue is asked again first for
    /// the files as they are now (`currentFiles`). Returns each file on disk and the
    /// catalogue's entry for it.
    func download(_ files: [GalleryTheme.File], of theme: GalleryTheme) async throws -> [(file: URL, info: GalleryTheme.File)] {
        downloading.insert(theme.id)
        defer { downloading.remove(theme.id) }
        let current = try await currentFiles(of: theme)
        var downloads: [(file: URL, info: GalleryTheme.File)] = []
        do {
            for file in files {
                guard let info = current.first(where: { $0.name == file.name }) ?? current.first(where: { $0.id == file.id }) else {
                    throw GalleryError.fileGone(file.name, theme.site)
                }
                downloads.append((try await Downloader.file(info, site: theme.site), info))
            }
        } catch {
            for download in downloads { try? FileManager.default.removeItem(at: download.file.deletingLastPathComponent()) }
            throw error
        }
        return downloads
    }

    func download(_ file: GalleryTheme.File, of theme: GalleryTheme) async throws -> (file: URL, info: GalleryTheme.File) {
        try await download([file], of: theme)[0]
    }
}

enum GalleryError: LocalizedError {
    case fileGone(String, GallerySite)
    case tooLarge(String)
    case checksumMismatch(String)
    case httpStatus(Int, GallerySite)
    /// Too many requests (HTTP 429), still after waiting and asking again.
    case busy(GallerySite)
    case versionGone(String)

    var errorDescription: String? {
        switch self {
        case .fileGone(let name, let site): String(localized: "“\(name)” is no longer offered on \(site.name).")
        case .tooLarge(let name): String(localized: "“\(name)” is larger than a cursor theme can be; it wasn't downloaded.")
        case .checksumMismatch(let name): String(localized: "“\(name)” arrived damaged (its checksum doesn't match); it wasn't imported.")
        case .httpStatus(let code, let site): String(localized: "\(site.name) answered with error \(code).")
        case .busy(let site): String(localized: "\(site.name) is getting too many requests right now. Try again in a minute.")
        case .versionGone(let name): String(localized: "The new file no longer has the version you installed (“\(name)”). Install the theme again to choose one.")
        }
    }
}

/// Requests to the catalogues: HTTPS only, no cookies or cache kept, a size limit on every
/// download.
enum Downloader {
    /// No cursor theme comes near this; it keeps a wrong link from filling the disk.
    static let maximumFileSize: Int64 = 64 * 1024 * 1024
    static let maximumAnswerSize = 16 * 1024 * 1024

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.httpAdditionalHeaders = ["User-Agent": userAgent]
        return URLSession(configuration: configuration)
    }()

    /// The app and its version, nothing about the user.
    static var userAgent: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "Mousecape/\(version.split(separator: " ").first ?? "dev")"
    }

    /// How long to wait before asking again when the server is busy (HTTP 429 or 503):
    /// three more tries, about 17 seconds in all. A `Retry-After` the server sends counts
    /// instead, up to `longestWait`.
    static let retryDelays: [Duration] = [.seconds(2), .seconds(5), .seconds(10)]
    static let longestWait: Duration = .seconds(30)

    /// Makes a request, and while the server answers that it is busy, waits and makes it
    /// again. `discard` cleans up what a busy answer left (a downloaded error page).
    static func retryingWhenBusy<T>(delays: [Duration] = retryDelays,
                                    _ request: () async throws -> (T, URLResponse),
                                    discard: (T) -> Void = { _ in }) async throws -> (T, URLResponse) {
        for delay in delays {
            let (value, response) = try await request()
            guard let http = response as? HTTPURLResponse, [429, 503].contains(http.statusCode) else {
                return (value, response)
            }
            discard(value)
            let wait = retryAfter(http.value(forHTTPHeaderField: "Retry-After")) ?? delay
            try await Task.sleep(for: min(wait, longestWait))
        }
        return try await request()
    }

    /// The wait a `Retry-After` header asks for: seconds, or an HTTP date.
    static func retryAfter(_ value: String?, now: Date = .now) -> Duration? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let seconds = Int(value) { return .seconds(max(0, seconds)) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = formatter.date(from: value) else { return nil }
        return .seconds(max(0, Int(date.timeIntervalSince(now).rounded(.up))))
    }

    static func data(from url: URL, site: GallerySite, maximumSize: Int = maximumAnswerSize) async throws -> Data {
        guard url.scheme == "https" else { throw URLError(.badURL) }
        let (data, response) = try await retryingWhenBusy { try await session.data(from: url) }
        try check(response, site: site)
        guard data.count <= maximumSize else { throw URLError(.dataLengthExceedsMaximum) }
        return data
    }

    /// Downloads into a new temporary folder under the file's (cleaned) name, so that the
    /// importer can tell the kind of archive by its extension.
    static func file(_ file: GalleryTheme.File, site: GallerySite) async throws -> URL {
        if let size = file.size, size > maximumFileSize { throw GalleryError.tooLarge(file.name) }
        let limit = SizeLimit(maximum: maximumFileSize)
        let downloaded: URL
        let response: URLResponse
        do {
            (downloaded, response) = try await retryingWhenBusy({
                try await session.download(from: file.url, delegate: limit)
            }, discard: { try? FileManager.default.removeItem(at: $0) })
        } catch let error as URLError where error.code == .cancelled && limit.exceeded {
            throw GalleryError.tooLarge(file.name)
        }
        defer { try? FileManager.default.removeItem(at: downloaded) }
        try check(response, site: site)

        let folder = FileManager.default.temporaryDirectory.appending(path: "Mousecape-Download-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appending(path: file.name)
        do {
            try FileManager.default.moveItem(at: downloaded, to: destination)
            let size = (try destination.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
            guard size <= maximumFileSize else { throw GalleryError.tooLarge(file.name) }
            if file.sha256 != nil || file.md5 != nil {
                let data = try Data(contentsOf: destination, options: .mappedIfSafe)
                // The stronger checksum when the catalogue gives both.
                let matches = if let expected = file.sha256 {
                    hex(SHA256.hash(data: data)) == expected
                } else {
                    hex(Insecure.MD5.hash(data: data)) == file.md5
                }
                guard matches else { throw GalleryError.checksumMismatch(file.name) }
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return destination
    }

    private static func hex(_ digest: some Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func check(_ response: URLResponse, site: GallerySite) throws {
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw http.statusCode == 429 ? GalleryError.busy(site) : GalleryError.httpStatus(http.statusCode, site)
        }
    }
}

/// Cancels a download as soon as it grows past the limit, rather than after it is complete.
private final class SizeLimit: NSObject, URLSessionDownloadDelegate, Sendable {
    let maximum: Int64
    private let state = OSAllocatedUnfairLock(initialState: false)

    init(maximum: Int64) { self.maximum = maximum }

    var exceeded: Bool { state.withLock { $0 } }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if totalBytesWritten > maximum || totalBytesExpectedToWrite > maximum {
            state.withLock { $0 = true }
            downloadTask.cancel()
        }
    }

    // Required by the protocol; the async download hands over the file itself.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}
}
