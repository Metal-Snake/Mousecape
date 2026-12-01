import SwiftUI
import CapeKit

/// The cape editor sheet: cape details and the cursor list on the left, the selected part
/// on the right. Works on the session's draft; nothing touches the library until Save.
/// Every edit goes through `EditorSession.change`, so Edit > Undo can take it back.
struct CapeEditorView: View {
    @Bindable var session: EditorSession
    /// Saves the draft; returns false if it failed (the sheet then stays open).
    let onSave: (Cape) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    typealias Item = EditorSession.Item

    private var draft: Cape { session.draft }

    /// The draft for the controls; what they set is recorded for Undo.
    private var draftBinding: Binding<Cape> {
        Binding { session.draft } set: { session.change(to: $0) }
    }

    /// Problems per cursor, as the library shows them (left-handed hints included).
    private var problems: [String: [CursorProblem]] {
        draft.problems(leftHanded: EnginePreferences.leftHanded, longAnimations: Engine.longAnimations)
    }

    private var hasChanges: Bool { session.hasChanges }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 230)
                Divider()
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        .frame(minWidth: 860, idealWidth: 920, maxWidth: .infinity, minHeight: 540, idealHeight: 600, maxHeight: .infinity)
        .resizableSheet(minWidth: 860, minHeight: 540, sizeKey: "capeEditor")
        .interactiveDismissDisabled(hasChanges)
        .dismissesOnOutsideClick(draft == session.original)   // as Cancel: never with edits
        .confirmationDialog("Discard your changes to “\(draft.name)”?", isPresented: $confirmDiscard) {
            Button("Discard Changes", role: .destructive) { dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $session.selection) {
                Label("Cape Details", systemImage: "info.circle")
                    .tag(Item.info)
                Section("Cursors") {
                    ForEach(draft.cursors) { cursor in
                        CursorRow(cursor: cursor, problems: problems[cursor.identifier] ?? [])
                            .tag(Item.cursor(cursor.identifier))
                    }
                }
            }
            .onDeleteCommand(perform: removeSelectedCursor)

            Divider()
            HStack(spacing: 4) {
                Menu {
                    ForEach(draft.missingCursorIdentifiers, id: \.self) { identifier in
                        Button(CursorNames.name(for: identifier)) { addCursor(identifier) }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .disabled(draft.missingCursorIdentifiers.isEmpty)
                .help("Add a cursor")

                Button(action: removeSelectedCursor) {
                    Image(systemName: "minus")
                }
                .buttonStyle(.borderless)
                .disabled(selectedCursorIdentifier == nil)
                .help("Remove the selected cursor")
                Spacer()
            }
            .padding(8)
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detail: some View {
        switch session.selection {
        case .info, nil:
            CapeInfoForm(cape: draftBinding, problems: problems) { session.selection = .cursor($0) }
        case .cursor(let identifier):
            if let binding = cursorBinding(identifier) {
                CursorEditorView(cursor: binding, problems: problems[identifier] ?? [],
                                 inLeftHandedCape: draft.isDrawnLeftHanded)
                    .id(identifier)
            } else {
                ContentUnavailableView("No Cursor Selected", systemImage: "cursorarrow")
            }
        }
    }

    private var footer: some View {
        HStack {
            let problemCount = problems.count
            if problemCount > 0 {
                Label(ProblemBadge.summary(cursorCount: problemCount), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
            Spacer()
            Button("Cancel", role: .cancel) {
                if hasChanges && draft != session.original { confirmDiscard = true } else { dismiss() }
            }
            .keyboardShortcut(.cancelAction)
            Button("Save") { _ = onSave(draft) }
                .keyboardShortcut("s")
                .buttonStyle(.borderedProminent)
                .disabled(!hasChanges)
        }
        .padding(12)
    }

    // MARK: - Cursors

    private var selectedCursorIdentifier: String? {
        if case .cursor(let identifier) = session.selection { identifier } else { nil }
    }

    private func cursorBinding(_ identifier: String) -> Binding<CapeCursor>? {
        guard draft.cursors.contains(where: { $0.identifier == identifier }) else { return nil }
        // The fallback only shows for the instant a removed cursor is still on screen.
        return Binding {
            draft.cursors.first { $0.identifier == identifier }
                ?? CapeCursor(identifier: identifier, size: CGSize(width: 32, height: 32), representations: [])
        } set: { newValue in
            session.change { cape in
                if let index = cape.cursors.firstIndex(where: { $0.identifier == identifier }) {
                    cape.cursors[index] = newValue
                }
            }
        }
    }

    private func addCursor(_ identifier: String) {
        session.change { _ = $0.addCursor(identifier: identifier) }
        session.selection = .cursor(identifier)
    }

    private func removeSelectedCursor() {
        guard let identifier = selectedCursorIdentifier,
              let index = draft.cursors.firstIndex(where: { $0.identifier == identifier }) else { return }
        session.change { $0.removeCursor(identifier: identifier) }
        let next = draft.cursors.indices.contains(index) ? draft.cursors[index] : draft.cursors.last
        session.selection = next.map { .cursor($0.identifier) } ?? .info
    }
}

private struct CursorRow: View {
    let cursor: CapeCursor
    let problems: [CursorProblem]

    var body: some View {
        HStack(spacing: 8) {
            CursorPreview(cursor: cursor, zoom: min(1, 22 / max(cursor.size.width, cursor.size.height)))
                .frame(width: 24, height: 24)
            Text(cursor.name)
                .lineLimit(1)
            Spacer()
            if !problems.isEmpty {
                ProblemBadge(problems: problems)
                    .help(problems.map(\.description).joined(separator: "\n"))
            }
        }
    }
}

/// Name, author, identifier and version of the cape, and the cursors with problems.
private struct CapeInfoForm: View {
    @Binding var cape: Cape
    let problems: [String: [CursorProblem]]
    let onSelectCursor: (String) -> Void

    var body: some View {
        Form {
            Section("Cape") {
                TextField("Name", text: $cape.name)
                TextField("Author", text: $cape.author)
                TextField("Version", value: $cape.version, format: .number)
                // A fact of the images, not a setting: the arrow (or first cursor) at 2x or more.
                LabeledContent("HiDPI images") {
                    Text(cape.hasSharpImages ? "Yes, sharp on Retina displays" : "No, soft on Retina displays")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                LabeledContent("Identifier") {
                    TextField("Identifier", text: $cape.identifier)
                        .labelsHidden()
                        .font(.body.monospaced())
                        .multilineTextAlignment(.trailing)
                }
            } footer: {
                Text("Unique reverse-DNS name, e.g. com.yourname.capename. It is the file name in the library; importing a cape with the same identifier replaces this one.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                LabeledContent("Cursors", value: "\(cape.cursors.count)")
                if cape.cursors.isEmpty {
                    Text("Add cursors with the + button below the list.")
                        .foregroundStyle(.secondary)
                }
            }
            if !problems.isEmpty {
                Section("Warnings") {
                    ForEach(cape.cursors.filter { problems[$0.identifier] != nil }) { cursor in
                        let found = problems[cursor.identifier] ?? []
                        Button {
                            onSelectCursor(cursor.identifier)
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                ProblemBadge(problems: found)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cursor.name)
                                        .font(.body.weight(.medium))
                                    ForEach(Array(found.enumerated()), id: \.offset) { _, problem in
                                        Text(problem.description)
                                            .font(.callout)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Show \(cursor.name)")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
