import Foundation
import Combine

enum TodoKind: String, Codable, CaseIterable, Identifiable {
    case goal
    case task

    var id: String { rawValue }

    var title: String {
        switch self {
        case .goal: return "Goals"
        case .task: return "Tasks"
        }
    }

    var singular: String {
        switch self {
        case .goal: return "goal"
        case .task: return "task"
        }
    }
}

struct TodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var kind: TodoKind
    var isDone: Bool = false
    var createdAt: Date = Date()
    var completedAt: Date? = nil
}

/// Items are stored in one array. The relative order of items of the same kind
/// is their importance: the first open item is number 1.
final class TodoStore: ObservableObject {
    @Published private(set) var items: [TodoItem] = []
    @Published var lastError: String?

    let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? TodoStore.defaultFileURL()
        load()
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("MenubarTodo", isDirectory: true).appendingPathComponent("todos.json")
    }

    var openTaskCount: Int {
        items.filter { $0.kind == .task && !$0.isDone }.count
    }

    func openItems(_ kind: TodoKind) -> [TodoItem] {
        items.filter { $0.kind == kind && !$0.isDone }
    }

    func doneItems(_ kind: TodoKind) -> [TodoItem] {
        items.filter { $0.kind == kind && $0.isDone }
    }

    // MARK: - Editing

    func add(_ rawTitle: String, kind: TodoKind) {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        // New items go to the end of the open list (lowest importance) so the
        // existing priority order is not disturbed.
        let item = TodoItem(title: title, kind: kind)
        if let lastOpen = items.lastIndex(where: { $0.kind == kind && !$0.isDone }) {
            items.insert(item, at: lastOpen + 1)
        } else if let firstOfKind = items.firstIndex(where: { $0.kind == kind }) {
            items.insert(item, at: firstOfKind)
        } else {
            items.append(item)
        }
        save()
    }

    func rename(_ id: UUID, to rawTitle: String) {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let index = items.firstIndex(where: { $0.id == id }) else { return }
        guard items[index].title != title else { return }
        items[index].title = title
        save()
    }

    func setDone(_ id: UUID, _ done: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }), items[index].isDone != done else { return }
        items[index].isDone = done
        items[index].completedAt = done ? Date() : nil
        save()
    }

    func delete(_ id: UUID) {
        guard items.contains(where: { $0.id == id }) else { return }
        items.removeAll { $0.id == id }
        save()
    }

    func clearDone(_ kind: TodoKind) {
        guard items.contains(where: { $0.kind == kind && $0.isDone }) else { return }
        items.removeAll { $0.kind == kind && $0.isDone }
        save()
    }

    /// Moves an open item of `kind` so that it ends up at position `target`
    /// in the list of open items of that kind (0 = most important).
    func move(_ id: UUID, toOpenIndex target: Int) {
        guard let item = items.first(where: { $0.id == id }), !item.isDone else { return }
        let kind = item.kind
        var open = openItems(kind)
        guard let from = open.firstIndex(where: { $0.id == id }) else { return }
        let clamped = max(0, min(target, open.count - 1))
        guard clamped != from else { return }
        let moved = open.remove(at: from)
        open.insert(moved, at: clamped)

        // Put the reordered open items back into the slots they occupied,
        // leaving done items and the other section untouched.
        var iterator = open.makeIterator()
        for index in items.indices where items[index].kind == kind && !items[index].isDone {
            if let next = iterator.next() {
                items[index] = next
            }
        }
        save()
    }

    /// Moves an item one step up (offset -1) or down (offset +1) in importance.
    func shift(_ id: UUID, by offset: Int) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        let open = openItems(item.kind)
        guard let index = open.firstIndex(where: { $0.id == id }) else { return }
        move(id, toOpenIndex: index + offset)
    }

    // MARK: - Persistence

    private struct StoreFile: Codable {
        var version: Int
        var items: [TodoItem]
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            items = try decoder.decode(StoreFile.self, from: data).items
        } catch {
            lastError = "Could not read todos.json: \(error.localizedDescription)"
        }
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(StoreFile(version: 1, items: items))
            try data.write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Could not save todos.json: \(error.localizedDescription)"
        }
    }
}
