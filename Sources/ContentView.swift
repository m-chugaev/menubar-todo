import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: TodoStore
    @State private var draggingID: UUID?
    @State private var contentHeight: CGFloat = 320

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SectionView(kind: .task, draggingID: $draggingID)
                    Divider()
                    IncomeGoalView()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                    }
                )
            }
            .frame(height: min(max(contentHeight, 120), 560))
            .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }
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

private struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 320
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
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
    /// 1-based position among open items; nil for completed items. Used for reordering, not displayed.
    let rank: Int?
    let count: Int
    @Binding var draggingID: UUID?

    @State private var isEditing = false
    @State private var draft = ""
    @State private var isHovering = false
    @State private var isDropTarget = false
    @FocusState private var editFocused: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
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
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isHovering ? Color.primary.opacity(0.05) : Color.clear)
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

// MARK: - Income goal

extension IncomeSource {
    var color: Color {
        switch self {
        case .content: return Color(red: 0.36, green: 0.62, blue: 0.98)
        case .blog: return Color(red: 0.72, green: 0.52, blue: 0.96)
        case .freelance: return Color(red: 0.98, green: 0.66, blue: 0.28)
        case .other: return Color(red: 0.55, green: 0.60, blue: 0.66)
        }
    }
}

struct IncomeGoalView: View {
    @EnvironmentObject private var store: TodoStore
    /// Collapsed by default; remembered between launches.
    @AppStorage("incomeDetailsExpanded") private var expanded = false
    @State private var showAddForm = false
    @State private var editingTarget = false
    @State private var targetDraft = ""

    @State private var amountText = ""
    @State private var source: IncomeSource = .content
    @State private var note = ""
    @State private var entryDate = Date()
    @State private var showMoreFields = false
    @FocusState private var amountFocused: Bool
    @FocusState private var targetFocused: Bool

    private var total: Double { store.incomeTotal }
    private var target: Double { store.income.target }
    private var fraction: Double { target > 0 ? total / target : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerRow
            summary
                .contentShape(Rectangle())
                .onTapGesture { withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() } }
            if showAddForm {
                addForm
            }
            if expanded {
                details
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.045)))
        .contextMenu {
            Button(showAddForm ? "Hide Add Income" : "Add Income…") { toggleAddForm() }
            Button("Edit Target…") { beginTargetEdit() }
            Divider()
            Button(expanded ? "Hide Details" : "Show Details") {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Text("INCOME 2027")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                toggleAddForm()
            } label: {
                Image(systemName: showAddForm ? "minus" : "plus")
                    .font(.caption.weight(.semibold))
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
            }
            .buttonStyle(.borderless)
            .help("Add income")
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { expanded.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .frame(width: 16, height: 18)
            }
            .buttonStyle(.borderless)
            .help(expanded ? "Hide details" : "Show details")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(MoneyFormat.rubles(total))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("/ \(MoneyFormat.rubles(target))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Spacer(minLength: 4)
                Text(percentText)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            StackedProgressBar(segments: segments, fraction: fraction)
                .frame(height: 6)
            Text(paceText)
                .font(.caption)
                .foregroundStyle(paceColor)
        }
    }

    private var percentText: String {
        let pct = fraction * 100
        if pct > 0 && pct < 1 { return String(format: "%.1f%%", pct) }
        return "\(Int(pct.rounded(.down)))%"
    }

    private var segments: [(IncomeSource, Double)] {
        IncomeSource.allCases.map { ($0, max(0, store.incomeTotal(for: $0))) }
    }

    private var pace: IncomePace {
        IncomePace.compute(total: total, target: target)
    }

    private var paceText: String {
        let p = pace
        switch p.state {
        case .notStarted:
            if total > 0 {
                return "Starts Jan 1 · \(MoneyFormat.rubles(total)) already in"
            }
            return "Starts Jan 1, 2027"
        case .running, .finished:
            let diff = p.difference
            if abs(diff) < 0.5 { return p.state == .finished ? "Year finished · on target" : "On plan" }
            let word = diff > 0 ? "Ahead" : "Behind"
            let prefix = p.state == .finished ? "Year finished · " : ""
            return "\(prefix)\(word) \(MoneyFormat.rubles(abs(diff)))"
        }
    }

    private var paceColor: Color {
        let p = pace
        if p.state == .notStarted { return .secondary }
        if p.difference > 0.5 { return Color(red: 0.35, green: 0.75, blue: 0.45) }
        if p.difference < -0.5 { return Color(red: 0.95, green: 0.62, blue: 0.25) }
        return .secondary
    }

    // MARK: Add form

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField("Amount, ₽", text: $amountText)
                    .textFieldStyle(.roundedBorder)
                    .focused($amountFocused)
                    .onSubmit(saveIncome)
                    .frame(width: 96)
                Picker("", selection: $source) {
                    ForEach(IncomeSource.allCases) { s in
                        Text(s.title).tag(s)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity)
                Button("Add", action: saveIncome)
                    .controlSize(.small)
                    .keyboardShortcut(.defaultAction)
                    .disabled(parsedAmount == nil)
            }
            if showMoreFields {
                HStack(spacing: 6) {
                    TextField("Note (optional)", text: $note)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(saveIncome)
                    DatePicker("", selection: $entryDate, displayedComponents: .date)
                        .labelsHidden()
                        .datePickerStyle(.field)
                }
            } else {
                Button("Note and date…") { showMoreFields = true }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            if !amountText.trimmingCharacters(in: .whitespaces).isEmpty && parsedAmount == nil {
                Text("Enter a number, for example 25 000")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        .onExitCommand { showAddForm = false }
    }

    private var parsedAmount: Double? {
        guard let value = MoneyFormat.parseAmount(amountText), value != 0 else { return nil }
        return value
    }

    private func toggleAddForm() {
        showAddForm.toggle()
        if showAddForm {
            entryDate = Date()
            DispatchQueue.main.async { amountFocused = true }
        }
    }

    private func saveIncome() {
        guard let amount = parsedAmount else { return }
        store.addIncome(amount: amount, source: source, note: showMoreFields ? note : "", date: showMoreFields ? entryDate : Date())
        amountText = ""
        note = ""
        entryDate = Date()
        showMoreFields = false
        amountFocused = true
    }

    // MARK: Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                ForEach(IncomeSource.allCases) { s in
                    let sum = store.incomeTotal(for: s)
                    HStack(spacing: 6) {
                        Circle().fill(s.color).frame(width: 7, height: 7)
                        Text(s.title)
                            .font(.callout)
                        Spacer()
                        Text(MoneyFormat.rubles(sum))
                            .font(.callout)
                            .monospacedDigit()
                        Text(shareText(sum))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }
            if let monthly = pace.monthlyNeed {
                Text(monthlyText(monthly))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if total >= target {
                Text("Target reached")
                    .font(.caption)
                    .foregroundStyle(Color(red: 0.35, green: 0.75, blue: 0.45))
            }
            targetRow
            entriesList
        }
    }

    private func shareText(_ sum: Double) -> String {
        guard total > 0 else { return "0%" }
        return "\(Int((sum / total * 100).rounded()))%"
    }

    private func monthlyText(_ monthly: Double) -> String {
        if pace.state == .notStarted {
            return "Need ~\(MoneyFormat.rubles(monthly))/month over 12 months"
        }
        return "Need ~\(MoneyFormat.rubles(monthly))/month for the rest of the year"
    }

    private var targetRow: some View {
        HStack(spacing: 6) {
            if editingTarget {
                Text("Target")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Target, ₽", text: $targetDraft)
                    .textFieldStyle(.roundedBorder)
                    .focused($targetFocused)
                    .onSubmit(commitTarget)
                    .onExitCommand { editingTarget = false }
                    .frame(width: 110)
                Button("Save", action: commitTarget)
                    .controlSize(.small)
                Button("Cancel") { editingTarget = false }
                    .controlSize(.small)
            } else {
                Text("Target \(MoneyFormat.rubles(target))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Edit") { beginTargetEdit() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
            Spacer()
        }
    }

    private func beginTargetEdit() {
        expanded = true
        targetDraft = String(Int(target.rounded()))
        editingTarget = true
        DispatchQueue.main.async { targetFocused = true }
    }

    private func commitTarget() {
        guard let value = MoneyFormat.parseAmount(targetDraft), store.setIncomeTarget(value) else { return }
        editingTarget = false
    }

    private var entriesList: some View {
        let entries = store.incomeEntriesNewestFirst
        return VStack(alignment: .leading, spacing: 2) {
            Text(entries.isEmpty ? "No income recorded yet." : "Entries (\(entries.count))")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(entries) { entry in
                IncomeEntryRow(entry: entry)
            }
        }
    }
}

struct IncomeEntryRow: View {
    @EnvironmentObject private var store: TodoStore
    let entry: IncomeEntry
    @State private var isHovering = false

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d MMM"
        return f
    }()

    var body: some View {
        HStack(spacing: 6) {
            Text(Self.dayFormatter.string(from: entry.date))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 44, alignment: .leading)
            Circle().fill(entry.source.color).frame(width: 6, height: 6)
            Text(entry.source.title)
                .font(.caption)
            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(MoneyFormat.rubles(entry.amount))
                .font(.caption)
                .monospacedDigit()
            Button {
                store.deleteIncome(entry.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Delete entry")
            .opacity(isHovering ? 1 : 0)
            .disabled(!isHovering)
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 4).fill(isHovering ? Color.primary.opacity(0.05) : Color.clear))
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("Delete", role: .destructive) { store.deleteIncome(entry.id) }
        }
    }
}

/// Slim bar filled by source. Segments are shares of the target; if the total
/// exceeds the target, they share the full width.
struct StackedProgressBar: View {
    let segments: [(IncomeSource, Double)]
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let positive = segments.map { max(0, $0.1) }
            let sum = positive.reduce(0, +)
            let filled = width * CGFloat(min(max(fraction, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.10))
                HStack(spacing: 0) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                        if sum > 0 && segment.1 > 0 {
                            Rectangle()
                                .fill(segment.0.color)
                                .frame(width: filled * CGFloat(max(0, segment.1) / sum))
                        }
                    }
                }
                .clipShape(Capsule())
            }
        }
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
