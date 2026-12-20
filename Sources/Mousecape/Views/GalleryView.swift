import SwiftUI
import CapeKit

/// The cursor themes of a catalogue (opendesktop.org, also known as gnome-look.org, or
/// MaCursor's Theme Gallery) as a grid with search and order. A double-click installs a
/// theme; its details show all files, the licence and a link to its page.
struct GalleryView: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @State private var detailTheme: GalleryTheme?
    @State private var updateRequest: UpdateRequest?
    @State private var installChoice: ThemeChoice?
    @State private var previewRequest: PreviewRequest?
    @FocusState private var isSearchFocused: Bool

    private var gallery: CursorGallery { model.gallery }

    var body: some View {
        @Bindable var gallery = gallery
        VStack(spacing: 0) {
            if let author = gallery.author {
                authorBar(author)
                Divider()
            }
            content
            Divider()
            footer
        }
        .frame(minWidth: 720, minHeight: 480)
        .searchable(text: $gallery.search, placement: .toolbar, prompt: "Search cursor themes")
        .modifier(SearchFocus(isFocused: $isSearchFocused))
        .focusedSceneValue(\.focusSearch, Self.canFocusSearch ? { isSearchFocused = true } : nil)
        .onSubmit(of: .search) { gallery.reload() }
        .onChange(of: gallery.search) { _, new in
            if new.isEmpty { gallery.reload() }     // the field's clear button
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Catalogue", selection: $gallery.site) {
                    ForEach(GallerySite.allCases) { Text($0.name).tag($0) }
                }
                .help("Where the themes come from")
            }
            ToolbarItem(placement: .navigation) {
                Picker("Show", selection: $gallery.scope) {
                    Text("All Themes").tag(CursorGallery.Scope.all)
                    Text("Installed").tag(CursorGallery.Scope.installed)
                }
                .pickerStyle(.segmented)
                .help("All themes in \(gallery.site.name), or those installed from there, to look for updates")
            }
            ToolbarItem {
                // Each catalogue offers the orders it has the values for.
                Picker("Order", selection: $gallery.currentSort) {
                    ForEach(gallery.sorts) { Text($0.title).tag($0) }
                }
                .help("Order of the themes")
            }
        }
        .onChange(of: gallery.site) {
            // An author of one catalogue means nothing in the other.
            gallery.author = nil
            gallery.reload()
        }
        .onChange(of: gallery.currentSort) { gallery.reload() }
        .onChange(of: gallery.scope) { gallery.reload() }
        .onChange(of: gallery.author) { gallery.reload() }
        .task {
            if gallery.themes.isEmpty { gallery.reload() }
        }
        .sheet(item: $detailTheme) { theme in
            ThemeDetailView(model: model, theme: theme, gallery: gallery,
                            onShowAuthor: { gallery.showThemes(by: $0) },
                            installedCape: model.library.cape(installedFromGalleryTheme: theme.id),
                            installedFiles: Set(model.library.capes(installedFromGalleryTheme: theme.id)
                                .compactMap(\.source?.fileName)),
                            update: model.update(for: theme),
                            onShowInLibrary: { show($0) },
                            onShowUpdate: { updateRequest = UpdateRequest(theme: theme, file: $0) },
                            onInstallSeveral: { installTheme(theme) }) { file in
                install([file], of: theme)
            }
        }
        .sheet(item: $installChoice) { choice in
            ThemeChoiceView(choice: choice, isInstalled: isInstalled) { options in
                model.install(options)
                openWindow(id: "library")
            }
        }
        .sheet(item: $previewRequest) { request in
            ThemePreviewView(model: model, theme: request.theme, files: request.files) {
                openWindow(id: "library")
            }
        }
        .sheet(item: $updateRequest) { request in
            UpdateView(model: model, request: request) { cape in show(cape) }
        }
    }

    @ViewBuilder
    private var content: some View {
        if gallery.themes.isEmpty && !gallery.isLoading {
            if let message = gallery.errorMessage {
                ContentUnavailableView {
                    Label("\(gallery.site.name) can't be reached", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") { gallery.reload() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Group {
                    if gallery.scope == .installed && gallery.search.isEmpty {
                        ContentUnavailableView("Nothing Installed from Here", systemImage: "globe",
                                               description: Text("Themes you install from the gallery show here, with their updates."))
                    } else {
                        ContentUnavailableView.search(text: gallery.search)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210, maximum: 280), spacing: 16)], spacing: 16) {
                    ForEach(gallery.themes) { theme in
                        let update = model.update(for: theme)
                        ThemeCard(theme: theme, isDownloading: gallery.downloading.contains(theme.id),
                                  installedCape: model.library.cape(installedFromGalleryTheme: theme.id),
                                  hasUpdate: update != nil, isNew: gallery.isNew(theme), sort: gallery.currentSort)
                            .onTapGesture(count: 2) {
                                if let update {
                                    updateRequest = UpdateRequest(theme: theme, file: update)
                                } else {
                                    installTheme(theme)
                                }
                            }
                            .onTapGesture { detailTheme = theme }
                            .onAppear {
                                if theme.id == gallery.themes.last?.id { gallery.loadMore() }
                            }
                            .contextMenu {
                                let installable = CursorGallery.installableFiles(of: theme)
                                Button("Install") { installTheme(theme) }
                                    .disabled(installable.isEmpty)
                                Button("Preview…") { previewRequest = PreviewRequest(theme: theme, files: installable) }
                                    .disabled(installable.isEmpty)
                                if let update {
                                    Button("Show Update…") { updateRequest = UpdateRequest(theme: theme, file: update) }
                                }
                                Button("Details…") { detailTheme = theme }
                                if gallery.author == nil {
                                    Button("More by \(theme.author)") { gallery.showThemes(by: theme.author) }
                                }
                                if let cape = model.library.cape(installedFromGalleryTheme: theme.id) {
                                    Button("Show in Library") { show(cape) }
                                }
                                if let page = theme.detailPage {
                                    Link("Open on \(theme.site.name)", destination: page)
                                }
                            }
                    }
                }
                .padding(16)
                if gallery.isLoading {
                    ProgressView()
                        .padding()
                } else if let message = gallery.errorMessage {
                    VStack {
                        Text(message).foregroundStyle(.secondary)
                        Button("Try Again") { gallery.loadMore() }
                    }
                    .padding()
                }
            }
        }
    }

    /// Says whose themes are shown, with the way back to everyone's.
    private func authorBar(_ author: String) -> some View {
        HStack {
            Label("Themes by \(author)", systemImage: "person")
                .font(.headline)
            Button {
                gallery.author = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Show themes by everyone")
            .accessibilityLabel("Show themes by everyone")
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack {
            Group {
                switch gallery.site {
                case .pling:
                    Text("Themes from opendesktop.org, also known as gnome-look.org. They are made by others: check each theme's licence before you share or change it.")
                case .maCursor:
                    Text("Themes from the [MaCursor Gallery](https://github.com/writronic/MaCursor/releases/tag/gallery), most of them converted from themes by others. It names no licences: check the original theme's before you share or change one.")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            Spacer()
            if gallery.totalCount > 0 {
                Text("\(gallery.totalCount) themes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// Edit → Find (⌘F) puts the focus in the search field. SwiftUI can do that only from
    /// macOS 15 on (`searchFocused`); on macOS 14 the menu item stays disabled.
    private static var canFocusSearch: Bool {
        if #available(macOS 15, *) { true } else { false }
    }

    /// Installs a theme. When it offers several versions (files, or themes in one
    /// archive), all are downloaded and converted first, and a sheet shows how they differ.
    private func installTheme(_ theme: GalleryTheme) {
        let files = CursorGallery.installableFiles(of: theme)
        guard !files.isEmpty else {
            detailTheme = theme     // nothing Mousecape can import: the details say why
            return
        }
        install(files, of: theme)
    }

    /// Selects a cape in the library and brings the library forward.
    private func show(_ cape: Cape) {
        model.selection = cape.id
        openWindow(id: "library")
    }

    /// Installs, then brings the library forward: it shows the new cape, or asks whether to
    /// replace one with the same identifier. With several versions, asks which first.
    private func install(_ files: [GalleryTheme.File], of theme: GalleryTheme) {
        Task {
            if let choice = await model.prepareInstall(files, of: theme) {
                installChoice = choice
            } else {
                openWindow(id: "library")
            }
        }
    }

    /// Whether this version of a theme (file, and theme in it) is in the library.
    private func isInstalled(_ option: ThemeOption) -> Bool {
        guard let source = option.cape.source, let id = source.galleryID else { return false }
        return model.library.capes(installedFromGalleryTheme: id).contains { cape in
            cape.source?.fileName == source.fileName && cape.source?.variant == source.variant
        }
    }
}

/// One theme in the grid: preview, name, author, what the grid is ordered by (downloads,
/// date added, date changed or rating) and licence, and a mark when it is already in the library.
private struct ThemeCard: View {
    let theme: GalleryTheme
    let isDownloading: Bool
    let installedCape: Cape?
    let hasUpdate: Bool
    /// Added to the catalogue since the last visit.
    let isNew: Bool
    let sort: PlingCatalog.Sort

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ThemePreview(url: theme.thumbnail)
                .aspectRatio(280 / 171, contentMode: .fit)
                .overlay {
                    if isDownloading {
                        ProgressView()
                            .padding(10)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let installedCape {
                        InstalledBadge(hasUpdate: hasUpdate)
                            .padding(6)
                            .help(hasUpdate ? "A newer version is on \(theme.site.name); double-click to see what it changes"
                                            : "In your library as “\(installedCape.name)”")
                    }
                }
                .overlay(alignment: .topLeading) {
                    if isNew {
                        NewBadge()
                            .padding(6)
                            .help("Added to \(theme.site.name) since your last visit")
                    }
                }
            Text(theme.name)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 6) {
                Text(theme.author)
                    .lineLimit(1)
                Spacer()
                orderValue
                    .labelStyle(.titleAndIcon)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            LicenceBadge(licence: theme.licence)
        }
        .padding(8)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .help(hasUpdate ? "Double-click to see what the update changes; click for details"
                        : "Double-click to install; click for details")
    }

    /// The value the grid is ordered by, so that the order makes sense at a glance. By
    /// name, the name says it already; the downloads show then, as by default. Nothing for
    /// a catalogue that tells none of these (MaCursor's gallery).
    @ViewBuilder
    private var orderValue: some View {
        switch sort {
        case .newest where theme.created != nil:
            Label(theme.created!.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                .help("Added to \(theme.site.name)")
        case .updated where theme.changed != nil:
            Label(theme.changed!.formatted(date: .abbreviated, time: .omitted), systemImage: "clock.arrow.circlepath")
                .help("Last changed on \(theme.site.name)")
        case .rating where theme.rating != nil:
            Label(theme.rating!.formatted(.number.precision(.fractionLength(1))), systemImage: "star")
                .help("Rating on \(theme.site.name), out of 10")
        default:
            if let downloads = theme.downloads {
                Label("\(downloads.formatted(.number.notation(.compactName)))", systemImage: "arrow.down.circle")
                    .help("Downloads")
            }
        }
    }
}

/// Marks a theme that is already in the library, and whether its catalogue has a newer
/// version of it.
private struct InstalledBadge: View {
    var hasUpdate = false

    var body: some View {
        Group {
            if hasUpdate {
                Label("Update Available", systemImage: "arrow.down.circle.fill")
            } else {
                Label("Installed", systemImage: "checkmark.circle.fill")
            }
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .foregroundStyle(.white)
        .background(hasUpdate ? Color.blue : Color.green, in: Capsule())
        .shadow(radius: 2)
    }
}

/// Marks a theme added to its catalogue since the last visit.
private struct NewBadge: View {
    var body: some View {
        Label("New", systemImage: "sparkles")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(.white)
            .background(Color.indigo, in: Capsule())
            .shadow(radius: 2)
    }
}

private struct LicenceBadge: View {
    let licence: String?

    var body: some View {
        Text(licence ?? String(localized: "No licence named"))
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background((licence == nil ? Color.orange : Color.secondary).opacity(0.15), in: Capsule())
            .foregroundStyle(licence == nil ? .orange : .secondary)
    }
}

/// A preview image from a catalogue, with a placeholder while it loads or when it fails.
private struct ThemePreview: View {
    let url: URL?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(.quaternary)
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    Image(systemName: "photo").foregroundStyle(.tertiary)
                default:
                    ProgressView().controlSize(.small)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

/// A theme's previews, details, description and files.
private struct ThemeDetailView: View {
    let model: AppModel
    let theme: GalleryTheme
    let gallery: CursorGallery
    /// Shows only this author's themes in the gallery.
    let onShowAuthor: (String) -> Void
    /// The cape this theme was installed as, if it is in the library.
    let installedCape: Cape?
    /// The files capes in the library were installed from: only these say Install Again.
    let installedFiles: Set<String>
    /// The newer file, when the catalogue has one.
    let update: GalleryTheme.File?
    let onShowInLibrary: (Cape) -> Void
    let onShowUpdate: (GalleryTheme.File) -> Void
    /// Downloads every file and asks which versions to install, one or several.
    let onInstallSeveral: () -> Void
    let onInstall: (GalleryTheme.File) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var previewRequest: PreviewRequest?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    previews
                    header
                    files
                    if !theme.description.isEmpty {
                        Text(theme.description)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                if let page = theme.detailPage {
                    Link("Open on \(theme.site.name)", destination: page)
                } else {
                    Link("Open \(theme.site.name)", destination: theme.site.homePage)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(minWidth: 620, idealWidth: 680, maxWidth: .infinity, minHeight: 520, idealHeight: 640, maxHeight: .infinity)
        .resizableSheet(minWidth: 620, minHeight: 520, sizeKey: "themeDetail")
        .dismissesOnOutsideClick()
        // On top of the details, so that they are still there after the preview.
        .sheet(item: $previewRequest) { request in
            ThemePreviewView(model: model, theme: request.theme, files: request.files) {
                dismiss()
                openWindow(id: "library")
            }
        }
    }

    private var previews: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(theme.previews, id: \.self) { url in
                    ThemePreview(url: url)
                        .frame(width: 440, height: 308)
                }
            }
        }
        .frame(height: theme.previews.isEmpty ? 0 : 316)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(theme.name)
                .font(.title2.weight(.semibold))
            // Who and how well liked; then when, and the licence. Two lines, so that no
            // part wraps on its own.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        Text("by")
                        Button(theme.author) {
                            onShowAuthor(theme.author)
                            dismiss()
                        }
                        .buttonStyle(.link)
                        .foregroundStyle(.tint)     // the line around it is grey
                        .help("Show all themes by \(theme.author)")
                    }
                    if let downloads = theme.downloads {
                        Text("\(downloads.formatted()) downloads")
                    }
                    if let rating = theme.rating {
                        Text("rated \(rating.formatted(.number.precision(.fractionLength(1)))) of 10")
                    }
                }
                HStack(spacing: 12) {
                    if let created = theme.created {
                        Text("added \(created.formatted(date: .abbreviated, time: .omitted))")
                    }
                    // A change on the day it was added is part of putting it up.
                    if let changed = theme.changed, changed.timeIntervalSince(theme.created ?? .distantPast) > 86_400 {
                        Text("updated \(changed.formatted(date: .abbreviated, time: .omitted))")
                    }
                    LicenceBadge(licence: theme.licence)
                }
            }
            .lineLimit(1)
            .font(.callout)
            .foregroundStyle(.secondary)
            if let installedCape {
                HStack {
                    InstalledBadge(hasUpdate: update != nil)
                    Text("In your library as “\(installedCape.name)”.")
                        .foregroundStyle(.secondary)
                    Button("Show in Library") {
                        onShowInLibrary(installedCape)
                        dismiss()
                    }
                    .buttonStyle(.link)
                    if let update {
                        Button("Show Changes…") {
                            dismiss()
                            onShowUpdate(update)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Files").font(.headline)
                Spacer()
                // With several files, the versions of all of them side by side, to tick
                // one or more; as a double-click on the theme does.
                let installable = CursorGallery.installableFiles(of: theme)
                if installable.count > 1 {
                    Button("Preview All…") { previewRequest = PreviewRequest(theme: theme, files: installable) }
                        .help("Download every file and show the cursors of each version")
                    Button("Choose Versions…") {
                        onInstallSeveral()
                        dismiss()
                    }
                    .help("Download every file, then pick one or more versions to install")
                    .disabled(gallery.downloading.contains(theme.id))
                }
            }
            if theme.files.isEmpty {
                Text("This theme has no files to download here; its page may say where to get it.")
                    .foregroundStyle(.secondary)
            }
            ForEach(theme.files) { file in
                let installable = CursorGallery.isInstallable(file.name)
                HStack {
                    Image(systemName: installable ? "doc.zipper" : "doc")
                        .foregroundStyle(.secondary)
                    Text(file.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let size = file.size {
                        Text(Int64(size).formatted(.byteCount(style: .file)))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer()
                    if installable {
                        Button("Preview…") { previewRequest = PreviewRequest(theme: theme, files: [file]) }
                            .help("Download the file and show its cursors as Mousecape would install them")
                        Button(installedFiles.contains(file.name) ? "Install Again" : "Install") {
                            onInstall(file)
                            dismiss()
                        }
                        .disabled(gallery.downloading.contains(theme.id))
                    } else {
                        Text("Can't be imported")
                            .foregroundStyle(.secondary)
                            .help("Mousecape imports archives of Windows or Linux cursor themes, capes and MaCursor themes")
                    }
                }
            }
        }
    }
}

/// `searchFocused` where the system has it (macOS 15 and later).
private struct SearchFocus: ViewModifier {
    let isFocused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.searchFocused(isFocused)
        } else {
            content
        }
    }
}

/// An installed theme and its newer file, for `UpdateView`.
struct UpdateRequest: Identifiable {
    let theme: GalleryTheme
    let file: GalleryTheme.File
    var id: GalleryTheme.ID { theme.id }
}

/// What an update from a catalogue changes in the installed cape, before anything is saved:
/// it downloads and converts the newer file, then shows the differences, each cursor old
/// and new side by side.
private struct UpdateView: View {
    let model: AppModel
    let request: UpdateRequest
    let onShowInLibrary: (Cape) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var prepared: PreparedUpdate?
    @State private var diff: CapeDiff?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Update “\(request.theme.name)”")
                    .font(.title2.weight(.semibold))
                Text("The new file on \(request.theme.site.name) is \(request.file.name). Updating replaces the cursors of “\(prepared?.installed.name ?? request.theme.name)”, your own changes to them too. The current state stays in the cape's history, so History → Restore takes the update back.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Group {
                if let failure {
                    ContentUnavailableView("The update can't be shown", systemImage: "exclamationmark.triangle",
                                           description: Text(failure))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let diff, diff.isEmpty {
                    ContentUnavailableView("Nothing Changes", systemImage: "checkmark.circle",
                                           description: Text("The new file makes the same cape. It may change only what Mousecape doesn't use, such as cursors macOS has no place for."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let diff {
                    DiffList(diff: diff)
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Downloading and converting…")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                if let prepared, !prepared.skipped.isEmpty {
                    Text("Left out, as macOS has no matching cursor: \(prepared.skipped.joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if let prepared, let diff {
                    if diff.isEmpty {
                        Button("Mark as Up to Date") {
                            model.markUpToDate(prepared)
                            dismiss()
                        }
                        .keyboardShortcut(.defaultAction)
                    } else {
                        Button("Update") {
                            model.applyUpdate(prepared)
                            dismiss()
                            if let cape = model.library.cape(installedFromGalleryTheme: prepared.themeID) {
                                onShowInLibrary(cape)
                            }
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 720, maxWidth: .infinity, minHeight: 440, idealHeight: 540, maxHeight: .infinity)
        .resizableSheet(minWidth: 640, minHeight: 440, sizeKey: "update")
        .dismissesOnOutsideClick()
        .task {
            do {
                let update = try await model.prepareUpdate(request.file, of: request.theme)
                // The diff compares every image; not on the main thread.
                diff = await Task.detached { update.diff }.value
                prepared = update
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}
