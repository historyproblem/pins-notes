#if os(macOS)
import SwiftUI

// AppKit may dismiss a transient popover and deliver the same Escape to
// the editor underneath it. Consume that keystroke at the popover level.
@Observable
final class TaskPopupState {
    var current: UUID? {
        didSet {
            if oldValue != nil && current == nil { dismissed = .now }
        }
    }
    private var dismissed: ContinuousClock.Instant?

    func consumeEscape() -> Bool {
        if current != nil {
            current = nil
            return true
        }
        guard let dismissed else { return false }
        self.dismissed = nil
        return dismissed.duration(to: .now) < .milliseconds(200)
    }
}

struct TaskPopupButton<Label: View, Popup: View>: View {
    @Environment(TaskPopupState.self) private var owner: TaskPopupState?
    @State private var local = TaskPopupState()
    @State private var id = UUID()
    @ViewBuilder let label: () -> Label
    @ViewBuilder let popup: (Binding<Bool>) -> Popup

    var body: some View {
        let state = owner ?? local
        let shown = Binding(get: { state.current == id }, set: { value in
            if value { state.current = id }
            else if state.current == id { state.current = nil }
        })
        Button { shown.wrappedValue = true } label: { label() }
            .buttonStyle(FlatButton())
            .popover(isPresented: shown) { popup(shown) }
    }
}

func priorityColor(_ value: Int?) -> Color {
    switch value {
    case 3: Color(rgb: 0xE46B77)
    case 2: .orange
    case 1: Palette.accent
    default: Palette.muted
    }
}

struct ProjectButton: View {
    let board: Board
    @Binding var entry: Entry
    var compact = false
    var header = false

    private var inbox: Bool { !entry.isNote && entry.project == nil && entry.day == nil && !entry.deferred }

    var body: some View {
        TaskPopupButton {
            if header {
                Text(board.location(entry)).font(.system(size: 12)).foregroundStyle(Palette.muted)
                    .lineLimit(1).frame(height: 28)
            } else if compact {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").frame(width: 28, height: 28)
                    .foregroundStyle(Palette.muted)
            } else {
                ParameterLabel(symbol: inbox ? "tray" : "shuffle", title: board.location(entry),
                               active: inbox || entry.project != nil).frame(maxWidth: 200)
            }
        } popup: { _ in
            DestinationPicker(projects: board.data.projects.filter { entry.isNote || !$0.isBook }, entry: $entry, inbox: inbox)
        }
        .help("Перенести в проект")
        .accessibilityLabel((header ? "Проект, " : "Куда, ") + board.location(entry))
    }
}

private struct DestinationPicker: View {
    let projects: [Project]
    @Binding var entry: Entry
    let inbox: Bool
    @State private var search = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    private func matches(_ text: String) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || text.localizedStandardContains(query)
    }

    var body: some View {
        let filtered = projects.filter { matches($0.title) }
        let showInbox = !entry.isNote && matches("Входящие")
        let showUnassigned = matches("Без проекта")
        VStack(spacing: 4) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Куда", text: $search).textFieldStyle(.plain).focused($focused)
                    .onSubmit {
                        guard !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            dismiss()
                            return
                        }
                        if showInbox { entry.moveToInbox() }
                        else if showUnassigned { entry.project = nil }
                        else if let first = filtered.first { entry.project = first.id }
                        else { return }
                        dismiss()
                    }
            }.frame(height: 32).padding(.horizontal, 8)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    if showInbox {
                        row("Входящие", "tray", Palette.accent, inbox) { entry.moveToInbox() }
                    }
                    if showUnassigned {
                        row("Без проекта", "shuffle", Palette.muted, !inbox && entry.project == nil) {
                            entry.project = nil
                        }
                    }
                    ForEach(filtered) { project in
                        row(project.title, "circle", Palette.projects[project.color], entry.project == project.id) {
                            entry.project = project.id
                        }
                    }
                    if !showInbox && !showUnassigned && filtered.isEmpty {
                        Text("Ничего не найдено").foregroundStyle(Palette.muted).frame(height: 32)
                    }
                }
            }.frame(height: CGFloat(min(8, projects.count + 2)) * 32)
        }
        .font(.system(size: 14)).padding(8).frame(width: 280)
        .task { focused = true }
        .onExitCommand { dismiss() }
    }

    private func row(_ name: String, _ symbol: String, _ color: Color, _ selected: Bool,
                     action: @escaping () -> Void) -> some View {
        Button { action(); dismiss() } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(color).frame(width: 18)
                Text(name).lineLimit(1)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Palette.accent) }
            }.padding(.horizontal, 8).frame(height: 32)
        }.buttonStyle(FlatButton(selected: selected)).accessibilityLabel(name)
    }
}

enum Parameter: Int, CaseIterable, Identifiable {
    case priority = 1, pin = 2, project = 4, date = 8, series = 32, deadline = 16, checks = 64, children = 128

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .priority: "Приоритет"
        case .pin: "Закрепить"
        case .project: "Проект"
        case .date: "Дата старта"
        case .deadline: "Крайний срок"
        case .series: "Повторять"
        case .checks: "Чек-лист"
        case .children: "Подзадачи"
        }
    }
    var symbol: String {
        switch self {
        case .priority: "exclamationmark.circle"
        case .pin: "pin"
        case .project: "shuffle"
        case .date: "calendar"
        case .deadline: "flag"
        case .series: "repeat"
        case .checks: "checklist"
        case .children: "list.bullet.indent"
        }
    }
    func isSet(on entry: Entry) -> Bool {
        switch self {
        case .priority: entry.priority != nil
        case .pin: entry.pinned == true
        case .project: entry.project != nil
        case .date: entry.day != nil || entry.deferred
        case .deadline: entry.deadline != nil
        case .series: entry.recurrence != nil
        case .checks: !entry.checks.isEmpty
        case .children: false
        }
    }
    static let noteDefaults = project.rawValue | date.rawValue | checks.rawValue
    var supportsNote: Bool { [.project, .date, .pin, .checks].contains(self) }
    static func ordered(_ string: String) -> [Parameter] {
        let order = string.split(separator: ",").compactMap { Int($0) }.compactMap(Parameter.init(rawValue:))
        return order.count == allCases.count && Set(order).count == allCases.count ? order : allCases
    }
    static let defaults = priority.rawValue | project.rawValue | date.rawValue | deadline.rawValue | series.rawValue | checks.rawValue | children.rawValue
}

struct TaskParameters: View {
    let board: Board
    @Binding var entry: Entry
    @AppStorage("alwaysVisibleTaskParameters") private var taskBits = Parameter.defaults
    @AppStorage("noteParameters") private var noteBits = Parameter.noteDefaults
    @AppStorage("parameterOrder") private var order = ""
    private var always: Int {
        get { entry.isNote ? noteBits : taskBits }
        nonmutating set { if entry.isNote { noteBits = newValue } else { taskBits = newValue } }
    }
    private var parameters: [Parameter] { Parameter.ordered(order).filter { !entry.isNote || $0.supportsNote } }
    @AppStorage("hasContentParameters") private var migrated = false

    var body: some View {
        ForEach(parameters) { parameter in
            if always & parameter.rawValue != 0 || parameter.isSet(on: entry) {
                control(parameter)
            }
        }
        if let project = board.project(entry.project), project.lanes != nil {
            Menu {
                ForEach(project.columns) { lane in Button(lane.title) { entry.lane = lane.id } }
            } label: {
                ParameterLabel(symbol: "rectangle.split.3x1", title: project.columns.first { $0.id == project.column(for: entry) }?.title ?? "Секция")
            }.menuIndicator(.hidden).menuStyle(.button).buttonStyle(FlatButton())
        }
        TaskPopupButton {
            ParameterLabel(symbol: "tag", title: entry.tags.sorted().joined(separator: " "), active: !entry.tags.isEmpty)
                .frame(maxWidth: 165, alignment: .leading).fixedSize(horizontal: entry.tags.isEmpty, vertical: false)
        } popup: { _ in
            TagChooser(board: board, entry: $entry)
        }.accessibilityLabel("Теги записи")
        TaskPopupButton {
            Image(systemName: "plus").font(.system(size: 14)).foregroundStyle(Palette.muted)
                .frame(width: 28, height: 28)
        } popup: { shown in
            VStack(alignment: .leading, spacing: 6) {
                Text("Показывать всегда").font(.headline).padding(.bottom, 4)
                ForEach(parameters) { parameter in
                    Toggle(isOn: Binding(get: { always & parameter.rawValue != 0 }, set: { value in
                        if value { always |= parameter.rawValue }
                        else { always &= ~parameter.rawValue }
                    })) {
                        Label(parameter.label, systemImage: parameter.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.toggleStyle(.switch).controlSize(.small)
                }
                Divider()
                Text("Остальные параметры видны, когда заполнены.")
                    .font(.caption).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                Button("Вернуть исходный набор") { always = entry.isNote ? Parameter.noteDefaults : Parameter.defaults }
                    .buttonStyle(.plain).foregroundStyle(Palette.accent)
            }.padding(14).frame(width: 262)
                .onExitCommand { shown.wrappedValue = false }
        }
        .onAppear {
            if !migrated {
                taskBits |= Parameter.series.rawValue | Parameter.checks.rawValue | Parameter.children.rawValue
                migrated = true
            }
        }
        .help("Настроить параметры…").accessibilityLabel("Настроить параметры")
    }

    @ViewBuilder private func control(_ parameter: Parameter) -> some View {
        switch parameter {
        case .priority:
            Button { entry.cyclePriority() } label: {
                Image(systemName: "exclamationmark.circle").font(.system(size: 16))
                    .foregroundStyle(entry.priority == nil ? .white : priorityColor(entry.priority))
                    .frame(width: 28, height: 28).background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
            }.buttonStyle(FlatButton()).help("Изменить приоритет")
                .accessibilityLabel("Приоритет").accessibilityValue(priorityName)
                .contextMenu {
                    Picker("Приоритет", selection: $entry.priority) {
                        Text("Без приоритета").tag(Int?.none)
                        Text("!  Низкий").tag(Optional(1))
                        Text("!!  Средний").tag(Optional(2))
                        Text("!!!  Высокий").tag(Optional(3))
                    }.pickerStyle(.inline)
                }
        case .pin:
            Button { entry.pinned = entry.pinned == true ? nil : true } label: {
                ParameterLabel(symbol: entry.pinned == true ? "pin.fill" : "pin", active: entry.pinned == true)
            }.buttonStyle(FlatButton()).help(entry.pinned == true ? "Открепить" : "Закрепить")
        case .project:
            ProjectButton(board: board, entry: $entry)
        case .date:
            DayButton(board: board, entry: $entry)
        case .series:
            if entry.successor == nil { RepeatButton(board: board, entry: $entry) }
        case .checks:
            Button { entry.addCheck() } label: {
                ParameterLabel(symbol: "checklist", title: "Чек-лист", active: !entry.checks.isEmpty)
            }.buttonStyle(FlatButton()).help("Добавить пункт чек-листа")
        case .children:
            if board.data.entries.contains(where: { $0.id == entry.id }) {
                Button { board.composeChild(of: entry) } label: {
                    ParameterLabel(symbol: "list.bullet.indent", title: "Подзадачи",
                                   active: !board.data.children(of: entry.id).isEmpty)
                }.buttonStyle(FlatButton()).help("Новая подзадача")
            }
        case .deadline:
            DayButton(board: board, entry: $entry, deadline: true)
        }
    }

    private var priorityName: String {
        switch entry.priority {
        case 3: "Высокий"
        case 2: "Средний"
        case 1: "Низкий"
        default: "Без приоритета"
        }
    }
}
#endif
