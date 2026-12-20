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
    /// last.
    var sort: PlingCatalog.Sort = CursorGallery.savedSort(key: CursorGallery.sortKey, default: .popular) {
        didSet { UserDefaults.standard.set(sort.rawValue, forKey: Self.sortKey) }
    }

    /// The order of MaCursor's gallery, which knows only names and (from its history) the
    /// dates themes were added: `maCursorSorts`.
    var maCursorSort: PlingCatalog.Sort = CursorGallery.savedSort(key: CursorGallery.maCursorSortKey, default: .name) {
        didSet { UserDefaults.standard.set(maCursorSort.rawValue, forKey: Self.maCursorSortKey) }
    }

    static let sortKey = "galleryOrder"
    static let maCursorSortKey = "galleryOrderMaCursor"
    static let maCursorSorts: [PlingCatalog.Sort] = [.newest, .name]

    /// The order chosen last (the API's name for it), or `fallback`.
    static func savedSort(key: String, default fallback: PlingCatalog.Sort) -> PlingCatalog.Sort {
        UserDefaults.standard.string(forKey: key).flatMap(PlingCatalog.Sort.init(rawValue:)) ?? fallback
    }

    /// The orders the catalogue shown offers.
    var sorts: [PlingCatalog.Sort] {
        site == .maCursor ? Self.maCursorSorts : PlingCatalog.Sort.allCases
    }

    /// The order of the catalogue shown.
    var currentSort: PlingCatalog.Sort {
        get { site == .maCursor ? maCursorSort : sort }
        set { if site == .maCursor { maCursorSort = newValue } else { sort = newValue } }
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
    /// When MaCursor's themes were added, kept between launches (see `MaCursorHistory`).
    @ObservationIgnored private var maCursorHistory = CursorGallery.storedHistory
    @ObservationIgnored private var historyTask: Task<Void, Never>?
    /// The visits before this one, by catalogue: the themes added since are marked New.
    private(set) var previousVisits: [GallerySite: GalleryVisit] = [:]

    static let historyKey = "galleryMaCursorHistory"
    static let visitsKey = "galleryVisits"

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
                recordVisit(to: .pling, themes: [])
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
            themes = Self.sorted(found, by: sort)
            totalCount = themes.count
            reachedEnd = true
        }
    }

    /// Themes in the given order; ties, and themes without the value, by name.
    static func sorted(_ themes: [GalleryTheme], by sort: PlingCatalog.Sort) -> [GalleryTheme] {
        themes.sorted { first, second in
            func byName() -> Bool { first.name.localizedStandardCompare(second.name) == .orderedAscending }
            func compare<T: Comparable>(_ a: T?, _ b: T?) -> Bool {
                switch (a, b) {
                case let (a?, b?) where a != b: a > b
                case (_?, nil): true
                case (nil, _?): false
                default: byName()
                }
            }
            switch sort {
            case .popular: return compare(first.downloads, second.downloads)
            case .newest: return compare(first.created, second.created)
            case .updated: return compare(first.changed, second.changed)
            case .rating: return compare(first.score, second.score)
            case .name: return byName()
            }
        }
    }

    /// Whether the theme came to its catalogue since the last visit.
    func isNew(_ theme: GalleryTheme) -> Bool {
        previousVisits[theme.site]?.isNew(theme) ?? false
    }

    /// Notes the visit to a catalogue the first time it shows this session. The visit read
    /// before stays in `previousVisits` for the marks; the new one is stored at once, so
    /// the marks go at the next launch, also if the app doesn't quit normally.
    private func recordVisit(to site: GallerySite, themes: [GalleryTheme]) {
        guard previousVisits[site] == nil else { return }
        var stored = Self.storedVisits
        let previous = stored[site.rawValue] ?? GalleryVisit()
        previousVisits[site] = previous
        stored[site.rawValue] = previous.visited(at: .now, site: site, themes: themes)
        if let data = try? JSONEncoder().encode(stored) { UserDefaults.standard.set(data, forKey: Self.visitsKey) }
    }

    static var storedVisits: [String: GalleryVisit] {
        UserDefaults.standard.data(forKey: visitsKey)
            .flatMap { try? JSONDecoder().decode([String: GalleryVisit].self, from: $0) } ?? [:]
    }

    static var storedHistory: MaCursorHistory {
        UserDefaults.standard.data(forKey: historyKey)
            .flatMap { try? JSONDecoder().decode(MaCursorHistory.self, from: $0) } ?? MaCursorHistory()
    }

    /// MaCursor's gallery: its index, read on the first load, filtered by the search, the
    /// author and Installed, all on one page. The dates come from the history, which is
    /// brought up to date once a launch, after the themes show.
    private func loadMaCursor() {
        let current = generation
        loadTask = Task {
            defer { if generation == current { isLoading = false } }
            do {
                let index = try await maCursorThemes()
                guard !Task.isCancelled, generation == current else { return }
                recordVisit(to: .maCursor, themes: index)
                showMaCursorThemes()
                updateMaCursorHistory()
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                if generation == current { errorMessage = error.localizedDescription }
            }
        }
    }

    /// The index read, with its dates, as the search, the author, Installed and the order
    /// want it.
    private func showMaCursorThemes() {
        guard site == .maCursor, let maCursorIndex else { return }
        let installed = Set(installedThemeIDs(.maCursor))
        let shown = maCursorHistory.dated(maCursorIndex).filter { theme in
            theme.matches(search: search, author: author) && (scope == .all || installed.contains(theme.id))
        }
        themes = Self.sorted(shown, by: maCursorSort)
        totalCount = themes.count
        reachedEnd = true
    }

    /// Reads the commits of MaCursor's history not read yet, once a launch, and shows the
    /// dates when they change. It runs on its own, not cancelled by a reload. Failures are
    /// quiet (GitHub allows only 60 requests an hour): the themes show without dates, and
    /// the next launch tries again.
    private func updateMaCursorHistory() {
        guard historyTask == nil else { return }
        historyTask = Task {
            let updated = await Self.reading(maCursorHistory)
            guard updated != maCursorHistory else { return }
            maCursorHistory = updated
            if let data = try? JSONEncoder().encode(updated) { UserDefaults.standard.set(data, forKey: Self.historyKey) }
            showMaCursorThemes()
        }
    }

    /// The history with the commits since its newest one read. They are read oldest first
    /// and the reading stops at the first failure, so no older commit is ever skipped: the
    /// next look starts after the newest one read.
    private static func reading(_ known: MaCursorHistory) async -> MaCursorHistory {
        var history = known
        do {
            var commits: [MaCursorHistory.Commit] = []
            for page in 1...MaCursorHistory.maximumPages {
                let url = MaCursorHistory.commitListURL(since: history.newestCommit, page: page)
                let (found, isLastPage) = try MaCursorHistory.commits(from: try await Downloader.data(from: url, site: .maCursor))
                commits += found
                if isLastPage { break }
            }
            for commit in commits.sorted(by: { $0.date < $1.date }) where history.needsReading(commit) {
                var changes: [MaCursorHistory.FileChange] = []
                for page in 1...MaCursorHistory.maximumPages {
                    let url = MaCursorHistory.commitURL(sha: commit.sha, page: page)
                    let (found, isLastPage) = try MaCursorHistory.fileChanges(from: try await Downloader.data(from: url, site: .maCursor))
                    changes += found
                    if isLastPage { break }
                }
                history.record(commit, changes: changes)
            }
        } catch {
            Logger(subsystem: "Mousecape", category: "gallery")
                .info("MaCursor's history stopped: \(error.localizedDescription, privacy: .public)")
        }
        return history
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
