import SwiftUI
import CapeKit

/// The main window: capes on the left, the selected cape on the right.
struct LibraryView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            if let cape = model.selectedCape {
                CapeDetailView(cape: cape,
                               isApplied: cape.identifier == model.library.appliedIdentifier,
                               problems: model.library.problems[cape.id] ?? [:],
                               onApply: { model.apply(cape) },
                               onEdit: { model.edit(cape, cursor: $0) })
            } else if model.library.capes.isEmpty {
                ContentUnavailableView {
                    Label("No Capes", systemImage: "cursorarrow.rays")
                } description: {
                    Text("Drop .cape files or Windows cursors here, or choose File → Import.")
                } actions: {
                    Button("Import…") { model.showImportPanel() }
                    Button("New Cape") { model.newCape() }
                }
            } else {
                ContentUnavailableView("Select a Cape", systemImage: "cursorarrow")
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    model.showImportPanel()
                } label: {
                    Label("Import", systemImage: "plus")
                }
                .help("Import capes or MightyMouse files")
            }
            ToolbarItem(placement: .navigation) {
                Button {
                    openWindow(id: "gallery")
                } label: {
                    Label("Browse Online", systemImage: "globe")
                }
                .help("Browse cursor themes on opendesktop.org (gnome-look.org)")
            }
            ToolbarItem {
                Button {
                    model.resetToDefault()
                } label: {
                    Label("Reset to Default", systemImage: "arrow.uturn.backward")
                }
                .help("Use the macOS cursors again")
                .disabled(model.library.appliedIdentifier == nil)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter { ["cape", "mightymouse", MaCursorTheme.fileExtension].contains($0.pathExtension.lowercased()) || ThemeImport.handles($0) }
            model.importFiles(files)
            return !files.isEmpty
        }
        .sheet(item: $model.historyCape) { cape in
            HistoryView(model: model, cape: cape)
        }
        .sheet(item: $model.themeChoice) { choice in
            ThemeChoiceView(choice: choice) { model.importVersions($0) }
        }
        .sheet(item: $model.editorSession) { session in
            CapeEditorView(session: session) { model.save($0, from: session) }
        }
        .alert("Mousecape", isPresented: errorBinding) {
            Button("OK") { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .confirmationDialog(replaceTitle, isPresented: replaceBinding) {
            Button("Replace") { model.confirmReplacement() }
            if model.pendingReplacement?.canKeepBoth == true {
                Button("Keep Both") { model.keepBoth() }
            }
            Button("Cancel", role: .cancel) { model.cancelReplacement() }
        } message: {
            Text(replaceMessage)
        }
        .confirmationDialog(revertTitle, isPresented: revertBinding) {
            Button("Revert") { model.confirmRevert() }
            Button("Cancel", role: .cancel) { model.capeToRevert = nil }
        } message: {
            Text("The cape goes back to how it came into the library. The current state stays in its history.")
        }
        .confirmationDialog(deleteTitle, isPresented: deleteBinding) {
            Button("Move to Trash", role: .destructive) { model.confirmDelete() }
            Button("Cancel", role: .cancel) { model.capeToDelete = nil }
        } message: {
            if model.capeToDelete?.identifier == model.library.appliedIdentifier {
                Text("The cape is applied; the macOS cursors come back.")
            }
        }
        .onAppear {
            if model.selection == nil {
                model.selection = model.library.appliedCape?.id ?? model.library.capes.first?.id
            }
        }
    }

    private var sidebar: some View {
        ScrollViewReader { proxy in
            capeList
                // A cape the app selects (an import, a new cape, a duplicate) may be outside
                // the visible part; bring it into view, moving the list as little as needed.
                .onChange(of: model.selection) { _, id in
                    guard let id else { return }
                    proxy.scrollTo(id)
                }
        }
    }

    private var capeList: some View {
        List(selection: $model.selection) {
            ForEach(model.library.capes) { cape in
                CapeRow(cape: cape, isApplied: cape.identifier == model.library.appliedIdentifier,
                        isEdited: model.library.editedIdentifiers.contains(cape.identifier),
                        problems: model.library.problems[cape.id] ?? [:])
                    .tag(cape.id)
            }
            if !model.library.duplicates.isEmpty {
                Section("Duplicate identifiers") {
                    ForEach(model.library.duplicates, id: \.self) { url in
                        Label(url.lastPathComponent, systemImage: "doc.on.doc")
                            .foregroundStyle(.secondary)
                            .help("Another cape in the library has the same identifier. Remove this file or change its identifier.")
                            .contextMenu {
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                            }
                    }
                }
            }
            if !model.library.unreadable.isEmpty {
                Section("Unreadable") {
                    ForEach(model.library.unreadable, id: \.self) { url in
                        Label(url.lastPathComponent, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        // A double click (or Return) applies the cape, as in the original by default.
        .contextMenu(forSelectionType: Cape.ID.self) { ids in
            if let cape = cape(for: ids) { contextMenu(for: cape) }
        } primaryAction: { ids in
            if let cape = cape(for: ids) { model.apply(cape) }
        }
        .onDeleteCommand {
            model.capeToDelete = model.selectedCape
        }
    }

    private func cape(for ids: Set<Cape.ID>) -> Cape? {
        guard ids.count == 1, let id = ids.first else { return nil }
        return model.library.capes.first { $0.id == id }
    }

    @ViewBuilder
    private func contextMenu(for cape: Cape) -> some View {
        Button("Apply") { model.apply(cape) }
            .disabled(cape.identifier == model.library.appliedIdentifier)
        Button("Edit…") { model.edit(cape) }
        Button("Duplicate") { model.duplicate(cape) }
        Button("History…") { model.historyCape = cape }
        if model.library.editedIdentifiers.contains(cape.identifier) {
            Button("Revert to Original…") { model.capeToRevert = cape }
        }
        Divider()
        Button("Show in Finder") { model.revealInFinder(cape) }
        Divider()
        Button("Move to Trash…", role: .destructive) { model.capeToDelete = cape }
    }

    // MARK: - Dialog bindings

    private var errorBinding: Binding<Bool> {
        Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    }

    private var replaceBinding: Binding<Bool> {
        Binding(get: { model.pendingReplacement != nil }, set: { if !$0 { model.cancelReplacement() } })
    }

    private var revertBinding: Binding<Bool> {
        Binding(get: { model.capeToRevert != nil }, set: { if !$0 { model.capeToRevert = nil } })
    }

    private var revertTitle: String {
        String(localized: "Revert “\(model.capeToRevert?.name ?? "")” to the original?")
    }

    private var deleteBinding: Binding<Bool> {
        Binding(get: { model.capeToDelete != nil }, set: { if !$0 { model.capeToDelete = nil } })
    }

    private var replaceTitle: String {
        guard let pending = model.pendingReplacement, pending.count > 1 else {
            return String(localized: "Replace “\(model.pendingReplacement?.existing.name ?? "")”?")
        }
        return String(localized: "Replace \(pending.count) Capes?")
    }

    private var replaceMessage: String {
        guard let pending = model.pendingReplacement else { return "" }
        if case .converted(let versions) = pending.source, versions.count > 1 {
            if pending.count == versions.count {
                return String(localized: "All \(versions.count) versions are in the library already. Replace keeps their current state in their history; Keep Both adds them as new capes.")
            }
            if pending.count == 1 {
                return String(localized: "Of the \(versions.count) versions, “\(pending.existing.name)” is in the library already. Replace keeps its current state in its history; Keep Both adds it as a new cape.")
            }
            let names = versions.compactMap(\.existing?.name).formatted(.list(type: .and))
            return String(localized: "Of the \(versions.count) versions, these are in the library already: \(names). Replace keeps their current state in their history; Keep Both adds them as new capes.")
        }
        return String(localized: "A cape with the same identifier is already in the library. Replace keeps its current state in its history.")
    }

    private var deleteTitle: String {
        String(localized: "Move “\(model.capeToDelete?.name ?? "")” to the Trash?")
    }
}

private struct CapeRow: View {
    let cape: Cape
    let isApplied: Bool
    let isEdited: Bool
    let problems: [String: [CursorProblem]]
    var appliedLook = AppliedLook()

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let arrow = cape.cursors.first {
                    AppliedCursorPreview(cursor: arrow, look: appliedLook.look(of: arrow, in: cape),
                                         zoom: min(1, 28 / max(arrow.size.width, arrow.size.height)))
                }
            }
            .frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(cape.name)
                    .lineLimit(1)
                if !cape.author.isEmpty {
                    Text(cape.author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if isEdited {
                Image(systemName: "pencil")
                    .foregroundStyle(.secondary)
                    .help("Edited; its history keeps how it came in")
            }
            if !problems.isEmpty {
                ProblemBadge(problems: problems.values.flatMap { $0 })
                    .help(ProblemBadge.summary(cursorCount: problems.count))
            }
            if isApplied {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .help("Applied")
            }
        }
        .padding(.vertical, 2)
    }
}
