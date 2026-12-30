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

    init(id: UUID = UUID(), title: String, kind: TodoKind, isDone: Bool = false, createdAt: Date = Date(), completedAt: Date? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.isDone = isDone
        self.createdAt = createdAt
        self.completedAt = completedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, kind, isDone, createdAt, completedAt
    }

    /// Lenient: missing or malformed fields fall back to defaults instead of failing the whole file.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let raw = try? c.decodeIfPresent(String.self, forKey: .id), let uuid = UUID(uuidString: raw) {
            id = uuid
        } else {
            id = UUID()
        }
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        if let raw = try? c.decodeIfPresent(String.self, forKey: .kind), let parsed = TodoKind(rawValue: raw) {
            kind = parsed
        } else {
            kind = .task
        }
        isDone = (try? c.decodeIfPresent(Bool.self, forKey: .isDone)) ?? false
        createdAt = LenientDate.decode(c, .createdAt) ?? Date()
        completedAt = LenientDate.decode(c, .completedAt)
    }
}

enum LenientDate {
    static func decode<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Date? {
        if let date = try? c.decodeIfPresent(Date.self, forKey: key) { return date }
        if let raw = try? c.decodeIfPresent(String.self, forKey: key) {
            let iso = ISO8601DateFormatter()
            if let date = iso.date(from: raw) { return date }
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: raw) { return date }
        }
        if let seconds = try? c.decodeIfPresent(Double.self, forKey: key) {
            if seconds > 1_000_000_000 {
                return Date(timeIntervalSince1970: seconds)
            }
            return Date(timeIntervalSinceReferenceDate: seconds)
        }
        return nil
    }
}

// MARK: - Income goal

enum IncomeSource: String, Codable, CaseIterable, Identifiable {
    case content
    case blog
    case freelance
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .content: return "Content"
        case .blog: return "Blog"
        case .freelance: return "Freelance"
        case .other: return "Other"
        }
    }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = IncomeSource(rawValue: raw.lowercased()) ?? .other
    }
}

struct IncomeEntry: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var amount: Double
    var source: IncomeSource
    var note: String = ""
    var date: Date = Date()

    init(id: UUID = UUID(), amount: Double, source: IncomeSource, note: String = "", date: Date = Date()) {
        self.id = id
        self.amount = amount
        self.source = source
        self.note = note
        self.date = date
    }

    private enum CodingKeys: String, CodingKey {
        case id, amount, source, note, date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let raw = try? c.decodeIfPresent(String.self, forKey: .id), let uuid = UUID(uuidString: raw) {
            id = uuid
        } else {
            id = UUID()
        }
        if let value = try? c.decodeIfPresent(Double.self, forKey: .amount) {
            amount = value
        } else if let raw = try? c.decodeIfPresent(String.self, forKey: .amount), let value = Double(raw) {
            amount = value
        } else {
            amount = 0
        }
        source = (try? c.decodeIfPresent(IncomeSource.self, forKey: .source)) ?? .other
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        date = LenientDate.decode(c, .date) ?? Date()
    }
}

struct IncomeGoal: Codable, Equatable {
    static let defaultTarget: Double = 1_000_000
    static let year = 2027

    var target: Double = IncomeGoal.defaultTarget
    var entries: [IncomeEntry] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case target, entries
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? c.decodeIfPresent(Double.self, forKey: .target), value > 0 {
            target = value
        } else {
            target = IncomeGoal.defaultTarget
        }
        let wrapped = (try? c.decodeIfPresent([Failable<IncomeEntry>].self, forKey: .entries)) ?? []
        entries = wrapped.compactMap { $0.value }
    }
}

/// Decodes an element, turning failures into nil so one bad record does not drop the rest.
struct Failable<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

enum MoneyFormat {
    /// Ruble amount with a narrow no-break space between groups, e.g. 1 000 000 ₽.
    static func rubles(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        let negative = rounded < 0
        let digits = String(abs(rounded))
        var grouped = ""
        for (offset, ch) in digits.reversed().enumerated() {
            if offset > 0 && offset % 3 == 0 { grouped.append("\u{202F}") }
            grouped.append(ch)
        }
        let number = String(grouped.reversed())
        return (negative ? "−" : "") + number + "\u{202F}₽"
    }

    /// Parses "312500", "312 500", "312,500.50", "312 500,5".
    static func parseAmount(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(of: "₽", with: "")
        s = s.replacingOccurrences(of: "\u{00A0}", with: "")
        s = s.replacingOccurrences(of: "\u{202F}", with: "")
        s = s.replacingOccurrences(of: " ", with: "")
        s = s.replacingOccurrences(of: "_", with: "")
        guard !s.isEmpty else { return nil }
        if s.contains(",") && s.contains(".") {
            if let lastComma = s.lastIndex(of: ","), let lastDot = s.lastIndex(of: ".") {
                if lastComma > lastDot {
                    s = s.replacingOccurrences(of: ".", with: "")
                    s = s.replacingOccurrences(of: ",", with: ".")
                } else {
                    s = s.replacingOccurrences(of: ",", with: "")
                }
            }
        } else if s.contains(",") {
            let parts = s.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count == 2 && parts[1].count != 3 {
                s = s.replacingOccurrences(of: ",", with: ".")
            } else {
                s = s.replacingOccurrences(of: ",", with: "")
            }
        }
        guard let value = Double(s), value.isFinite else { return nil }
        return value
    }
}

struct IncomePace {
    enum State {
        case notStarted
        case running
        case finished
    }

    let state: State
    let expected: Double
    let difference: Double
    /// Amount still needed per month for the rest of the year; nil when not applicable.
    let monthlyNeed: Double?

    static func compute(total: Double, target: Double, now: Date = Date()) -> IncomePace {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let start = calendar.date(from: DateComponents(year: IncomeGoal.year, month: 1, day: 1)) ?? now
        let end = calendar.date(from: DateComponents(year: IncomeGoal.year + 1, month: 1, day: 1)) ?? now
        let remaining = max(0, target - total)

        if now < start {
            return IncomePace(state: .notStarted, expected: 0, difference: total, monthlyNeed: remaining > 0 ? remaining / 12 : nil)
        }
        if now >= end {
            return IncomePace(state: .finished, expected: target, difference: total - target, monthlyNeed: nil)
        }
        let day = calendar.ordinality(of: .day, in: .year, for: now) ?? 1
        let days = calendar.range(of: .day, in: .year, for: now)?.count ?? 365
        let expected = target * Double(day) / Double(days)
        let month = calendar.component(.month, from: now)
        let monthsLeft = Double(max(1, 12 - month + 1))
        return IncomePace(
            state: .running,
            expected: expected,
            difference: total - expected,
            monthlyNeed: remaining > 0 ? remaining / monthsLeft : nil
        )
    }
}

/// Items are stored in one array. The relative order of items of the same kind
/// is their importance: the first open item is the most important.
final class TodoStore: ObservableObject {
    @Published private(set) var items: [TodoItem] = []
    @Published private(set) var income = IncomeGoal()
    @Published var lastError: String?

    let fileURL: URL
    /// Set when the file exists but could not be read, so a later save keeps a backup.
    private var loadFailed = false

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

    /// Moves an open item of the given kind so that it ends up at position target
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

    // MARK: - Income

    var incomeTotal: Double {
        income.entries.reduce(0) { $0 + $1.amount }
    }

    func incomeTotal(for source: IncomeSource) -> Double {
        income.entries.filter { $0.source == source }.reduce(0) { $0 + $1.amount }
    }

    /// Newest first.
    var incomeEntriesNewestFirst: [IncomeEntry] {
        income.entries.enumerated().sorted { a, b in
            if a.element.date != b.element.date { return a.element.date > b.element.date }
            return a.offset > b.offset
        }.map { $0.element }
    }

    @discardableResult
    func addIncome(amount: Double, source: IncomeSource, note: String = "", date: Date = Date()) -> Bool {
        guard amount.isFinite, amount != 0 else { return false }
        income.entries.append(IncomeEntry(amount: amount, source: source, note: note.trimmingCharacters(in: .whitespacesAndNewlines), date: date))
        save()
        return true
    }

    func deleteIncome(_ id: UUID) {
        guard income.entries.contains(where: { $0.id == id }) else { return }
        income.entries.removeAll { $0.id == id }
        save()
    }

    @discardableResult
    func setIncomeTarget(_ value: Double) -> Bool {
        guard value.isFinite, value > 0 else { return false }
        income.target = value
        save()
        return true
    }

    // MARK: - Persistence

    private struct StoreFile: Codable {
        var version: Int
        var items: [TodoItem]
        var income: IncomeGoal
    }

    private struct StoreFileReader: Decodable {
        var items: [TodoItem]
        var income: IncomeGoal?

        private enum CodingKeys: String, CodingKey {
            case items, income
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let wrapped = (try? c.decodeIfPresent([Failable<TodoItem>].self, forKey: .items)) ?? []
            items = wrapped.compactMap { $0.value }.filter { !$0.title.isEmpty }
            income = try? c.decodeIfPresent(IncomeGoal.self, forKey: .income)
        }
    }

    func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                _ = object
                let file = try decoder.decode(StoreFileReader.self, from: data)
                items = file.items
                income = file.income ?? IncomeGoal()
            } else if let wrapped = try? decoder.decode([Failable<TodoItem>].self, from: data) {
                items = wrapped.compactMap { $0.value }
                income = IncomeGoal()
            } else {
                throw NSError(domain: "MenubarTodo", code: 1, userInfo: [NSLocalizedDescriptionKey: "unrecognized format"])
            }
            loadFailed = false
        } catch {
            loadFailed = true
            lastError = "Could not read todos.json: \(error.localizedDescription)"
        }
    }

    func save() {
        do {
            let folder = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if loadFailed && FileManager.default.fileExists(atPath: fileURL.path) {
                let backup = folder.appendingPathComponent("todos.unreadable-backup.json")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try? FileManager.default.copyItem(at: fileURL, to: backup)
                }
                loadFailed = false
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            // Old goal items stay in the file untouched even though they are no longer shown.
            let data = try encoder.encode(StoreFile(version: 2, items: items, income: income))
            try data.write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Could not save todos.json: \(error.localizedDescription)"
        }
    }
}
