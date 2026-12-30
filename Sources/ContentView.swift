import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: TodoStore
    @State private var draggingID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SectionView(kind: .goal, draggingID: $draggingID)
                    Divider()
                    SectionView(kind: .task, draggingID: $draggingID)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .frame(height: 480)
            Divider()
            FooterView()
        }
        .frame(width: 340)
        .onAppear {
            // Menu bar apps are not active by default; activate so the text
            // field can take keyboard focus right away.
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private var header: some View {
        HStack {
            Text("Todo")
                .font(.headline)
            Spacer()
            Text("Drag to reorder by importance")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Section

struct SectionView: View {
    @EnvironmentObject private var store: TodoStore
    let kind: TodoKind
    @Binding var draggingID: UUID?

    @State private var newTitle = ""
    @State private var showDone = false
    @FocusState private var addFieldFocused: Bool

    private var open: [TodoItem] { store.openItems(kind) }
    private var done: [TodoItem] { store.doneItems(kind) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(kind.title.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("\(open.count)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
            }

            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .foregroundStyle(.secondary)
                TextField("Add a \(kind.singular)…", text: $newTitle)
                    .textFieldStyle(.plain)
                    .focused($addFieldFocused)
                    .onSubmit(addNew)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))

            if open.isEmpty {
                Text(done.isEmpty ? "Nothing here yet." : "All done.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .padding(.leading, 4)
            } else {
                VStack(spacing: 1) {
                    ForEach(Array(open.enumerated()), id: \.element.id) { index, item in
                        TodoRow(item: item, rank: index + 1, count: open.count, draggingID: $draggingID)
                    }
                }
                .onDrop(of: [.utf8PlainText], delegate: EndDropDelegate(kind: kind, store: store, draggingID: $draggingID))
            }

            if !done.isEmpty {
                DisclosureGroup(isExpanded: $showDone) {
                    VStack(spacing: 1) {
                        ForEach(done) { item in
                            TodoRow(item: item, rank: nil, count: 0, draggingID: $draggingID)
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Clear done") {
                            store.clearDone(kind)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                } label: {
                    Text("Done (\(done.count))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)
            }
        }
    }

    private func addNew() {
        store.add(newTitle, kind: kind)
        newTitle = ""
        addFieldFocused = true
    }
}

// MARK: - Row

struct TodoRow: View {
    @EnvironmentObject private var store: TodoStore
    let item: TodoItem
    /// 1-based position among open items; nil for completed items.
    let rank: Int?
    let count: Int
    @Binding var draggingID: UUID?

    @State private var isEditing = false
    @State private var draft = ""
    @State private var isHovering = false
    @State private var isDropTarget = false
    @FocusState private var editFocused: Bool

    private var isTop: Bool { rank == 1 }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let rank {
                Text("\(rank)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isTop ? Color.accentColor : Color.secondary)
                    .frame(width: 16, alignment: .trailing)
            } else {
                Spacer().frame(width: 16)
            }

            Toggle("", isOn: Binding(
                get: { item.isDone },
                set: { store.setDone(item.id, $0) }
            ))
            .toggleStyle(.checkbox)
            .labelsHidden()

            if isEditing {
                TextField("", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($editFocused)
                    .onSubmit(commitEdit)
                    .onExitCommand(perform: cancelEdit)
                    // Single-parameter onChange keeps compatibility with macOS 13.
                    .onChange(of: editFocused) { focused in
                        if !focused && isEditing { commitEdit() }
                    }
            } else {
                Text(item.title)
                    .fontWeight(isTop ? .semibold : .regular)
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Color.secondary : Color.primary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { beginEdit() }
            }

            Button {
                store.delete(item.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Delete")
            .opacity(isHovering && !isEditing ? 1 : 0)
            .disabled(!isHovering || isEditing)

            if rank != nil {
                Image(systemName: "line.3.horizontal")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .opacity(isHovering ? 1 : 0)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isTop ? Color.accentColor.opacity(0.10) : (isHovering ? Color.primary.opacity(0.05) : Color.clear))
        )
        .overlay(alignment: .top) {
            if isDropTarget {
                Rectangle().fill(Color.accentColor).frame(height: 2)
            }
        }
        .opacity(draggingID == item.id ? 0.4 : 1)
        .onHover { isHovering = $0 }
        .modifier(DragIfOpen(item: item, enabled: rank != nil && !isEditing, draggingID: $draggingID))
        .onDrop(of: [.utf8PlainText], delegate: RowDropDelegate(target: item, store: store, draggingID: $draggingID, isTargeted: $isDropTarget))
        .contextMenu {
            Button("Rename") { beginEdit() }
            if rank != nil {
                Button("Move Up") { store.shift(item.id, by: -1) }
                    .disabled(rank == 1)
                Button("Move Down") { store.shift(item.id, by: 1) }
                    .disabled(rank == count)
                Button("Move to Top") { store.move(item.id, toOpenIndex: 0) }
                    .disabled(rank == 1)
            }
            Divider()
            Button(item.isDone ? "Mark as Not Done" : "Mark as Done") {
                store.setDone(item.id, !item.isDone)
            }
            Button("Delete", role: .destructive) { store.delete(item.id) }
        }
    }

    private func beginEdit() {
        draft = item.title
        isEditing = true
        DispatchQueue.main.async { editFocused = true }
    }

    private func commitEdit() {
        store.rename(item.id, to: draft)
        isEditing = false
    }

    private func cancelEdit() {
        isEditing = false
    }
}

/// Makes open rows draggable. Completed rows are not draggable.
struct DragIfOpen: ViewModifier {
    let item: TodoItem
    let enabled: Bool
    @Binding var draggingID: UUID?

    func body(content: Content) -> some View {
        if enabled {
            content.onDrag {
                draggingID = item.id
                return NSItemProvider(object: item.id.uuidString as NSString)
            }
        } else {
            content
        }
    }
}

/// Dropping onto a row puts the dragged item at that row's position.
struct RowDropDelegate: DropDelegate {
    let target: TodoItem
    let store: TodoStore
    @Binding var draggingID: UUID?
    @Binding var isTargeted: Bool

    func validateDrop(info: DropInfo) -> Bool {
        guard let id = draggingID, id != target.id,
              let dragged = store.items.first(where: { $0.id == id }) else { return false }
        return dragged.kind == target.kind && !dragged.isDone
    }

    func dropEntered(info: DropInfo) {
        if validateDrop(info: info) { isTargeted = true }
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        defer { draggingID = nil }
        guard let id = draggingID, validateDrop(info: info) else { return false }
        let open = store.openItems(target.kind)
        if target.isDone {
            // Dropped on a completed item: send it to the end of the open list.
            store.move(id, toOpenIndex: open.count - 1)
        } else if let index = open.firstIndex(where: { $0.id == target.id }) {
            store.move(id, toOpenIndex: index)
        }
        return true
    }
}

/// Dropping on the empty space of the list moves the item to the end.
struct EndDropDelegate: DropDelegate {
    let kind: TodoKind
    let store: TodoStore
    @Binding var draggingID: UUID?

    func performDrop(info: DropInfo) -> Bool {
        defer { draggingID = nil }
        guard let id = draggingID,
              let dragged = store.items.first(where: { $0.id == id }),
              dragged.kind == kind else { return false }
        store.move(id, toOpenIndex: store.openItems(kind).count - 1)
        return true
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

// MARK: - Footer

struct FooterView: View {
    @EnvironmentObject private var store: TodoStore
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let message = store.lastError ?? loginError {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
            HStack {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                .toggleStyle(.checkbox)
                .font(.caption)
                Spacer()
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
                } label: {
                    Image(systemName: "folder")
                }
                .buttonStyle(.borderless)
                .help("Show todos.json in Finder")
                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q")
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "Launch at login: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
