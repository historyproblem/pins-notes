#if os(macOS)
import SwiftUI

extension Board {
    func binding(for item: Entry) -> Binding<Entry> {
        Binding(get: {
            guard let selected = self.current, selected.id == item.id else { return item }
            return selected
        }, set: { self.edit($0) })
    }

    func location(_ item: Entry) -> String {
        project(item.project)?.title ?? (item.isNote ? "Заметки" : item.day == nil && !item.deferred ? "Входящие" : "Без проекта")
    }
}

struct TaskCheck: View {
    var done: Bool
    var priority: Int? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(done ? Palette.accent : priorityColor(priority), lineWidth: 1.5)
                .frame(width: 17, height: 17)
                .overlay { if done { Image(systemName: "checkmark").foregroundStyle(Palette.accent) } }
                .frame(width: 20, height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(done ? "Вернуть в работу" : "Завершить")
    }
}

struct DesktopRow: View {
    @Bindable var board: Board
    let item: Entry
    let creating: Bool
    var preview = false
    @FocusState private var editing: Bool
    @State private var hover = false
    private var selected: Bool { item.id == board.selected }
    private var metadata: Bool { item.day != nil || item.project != nil || item.deferred || item.deadline != nil }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if item.deleted {
                icon("arrow.uturn.backward", "Восстановить") {
                    var restored = item
                    restored.deleted = false
                    board.data.save(restored)
                    board.clearSelection()
                }
            } else {
                TaskCheck(done: item.done, priority: item.priority) {
                    var updated = item
                    updated.done.toggle()
                    if creating {
                        board.edit(updated)
                        board.finishInline()
                    } else {
                        board.data.save(updated)
                    }
                    if selected { board.clearSelection() }
                }.disabled(creating && item.trimmedTitle.isEmpty)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    if item.pinned == true {
                        Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(Palette.accent)
                    }
                    if item.day == board.today {
                        Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Palette.accent)
                    }
                    if let priority = item.priority {
                        Text(String(repeating: "!", count: min(3, max(1, priority)))).foregroundStyle(.orange)
                    }
                    if creating {
                        TextField("Новая задача", text: board.binding(for: item).title,
                                  prompt: Text("Новая задача").foregroundColor(Palette.muted))
                            .textFieldStyle(.plain).focused($editing)
                            .task {
                                // Let AppKit finish moving focus off the disappearing add button.
                                await Task.yield()
                                if board.inline?.id == item.id { editing = true }
                            }
                            .onSubmit { board.finishInline() }
                            .onExitCommand { board.finishInline() }
                            .onKeyPress(keys: [.return]) { event in
                                if event.modifiers.contains(.shift) { board.focusNote() }
                                else { board.finishInline() }
                                return .handled
                            }
                    } else {
                        Text(preview && item.title.isEmpty ? "Новая задача" : item.title)
                            .foregroundStyle(preview && item.title.isEmpty ? Palette.muted : .white)
                            .strikethrough(item.done).lineLimit(1)
                        Spacer(minLength: 0)
                        HStack(spacing: 5) {
                            if item.parent != nil { Image(systemName: "arrow.turn.down.right") }
                            if item.hasNote { Image(systemName: "note.text") }
                            if !item.checks.isEmpty {
                                Image(systemName: "checklist")
                                Text("\(item.completedChecks)/\(item.checks.count)")
                            }
                            if item.recurrence != nil { Image(systemName: "repeat") }
                            if item.time?.reminder != nil { Image(systemName: "bell") }
                        }.font(.caption).foregroundStyle(Palette.muted)
                    }
                }.font(.system(size: 14)).frame(height: 24)
                if metadata {
                    HStack(spacing: 6) {
                        if item.day != nil || item.deferred {
                            Text(item.day == board.today ? "Сегодня" : item.day?.text ?? "Когда-нибудь")
                            if let time = item.time { Text(time.text).foregroundStyle(Palette.accent) }
                            Text("/")
                        }
                        Circle().fill(board.project(item.project).map { Palette.projects[$0.color] } ?? Palette.accent)
                            .frame(width: 6, height: 6)
                        Text(board.location(item))
                        if let due = item.deadline {
                            Label(due.shortText, systemImage: "flag").foregroundStyle(due < board.today ? Color.red : Palette.muted)
                        }
                    }.font(.system(size: 12)).lineLimit(1).foregroundStyle(Palette.muted).frame(height: 16)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8).padding(.horizontal, 8)
        .background(selected ? Palette.selected : hover ? Palette.field : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { if !creating { board.open(item) } }
        .contextMenu {
            if !creating && !preview && !item.deleted {
                TaskActions(board: board, item: item)
            }
        }
        .onHover { hover = $0 }
        .padding(.horizontal, board.kanban && board.section == .today ? 4 : 42)
    }
}

struct TaskBar: View {
    @Bindable var board: Board
    @AppStorage("hideNoteShortcut") private var hideShortcut = false

    var body: some View {
        HStack(spacing: 12) {
            if board.inline == nil {
                Button {
                    board.createInList()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus").font(.system(size: 13))
                        Text(board.notebook ? "Новая заметка" : "Новая задача")
                    }
                    .font(.system(size: 12)).tracking(-0.1).padding(.horizontal, 10).frame(height: 32)
                    .foregroundStyle(Palette.accent)
                    .background(Palette.action, in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain).fixedSize().keyboardShortcut(.space, modifiers: [])
            }
            if let item = board.current, !item.deleted {
                let entry = board.binding(for: item)
                DayButton(board: board, entry: entry, compact: true)
                ProjectButton(board: board, entry: entry, compact: true)
                if !hideShortcut && board.showDetail && !board.planning {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 4) {
                            Button("⇧ ENTER к заметке и параметрам") { board.focusNote() }
                                .buttonStyle(.plain).font(.system(size: 12)).fixedSize()
                            tool("xmark", "Скрыть подсказку") { hideShortcut = true }
                        }
                        tool("note.text", "К заметке и параметрам") { board.focusNote() }
                    }.foregroundStyle(Palette.muted)
                }
            }
        }
        .frame(height: 32)
        .padding(8).background(Palette.sidebar.opacity(0.76), in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .topLeading) {
            TipMarker(.create).offset(x: -5, y: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
        .padding(.bottom, board.section == .unassigned ? 20 : 8)
    }
}

struct ParameterLabel: View {
    let symbol: String
    var title = ""
    var active = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(active ? Palette.accent : Palette.muted)
            if !title.isEmpty { Text(title).lineLimit(1).foregroundStyle(active ? .white : Palette.muted) }
        }.font(.system(size: 14)).padding(.horizontal, 8).frame(height: 28)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
    }
}

struct DayButton: View {
    let board: Board
    @Binding var entry: Entry
    var compact = false
    var deadline = false

    private var day: Day? { deadline ? entry.deadline : entry.day }
    private var caption: String {
        if let day {
            let value = day == board.today ? "Сегодня" : day.shortText
            return deadline ? value : value + (entry.time.map { " " + $0.text } ?? "")
        }
        if deadline { return "Крайний срок" }
        return entry.deferred ? "Когда-нибудь" : "Дата старта"
    }

    var body: some View {
        TaskPopupButton {
            if compact {
                Image(systemName: "calendar").font(.system(size: 15)).foregroundStyle(Palette.muted).frame(width: 28, height: 28)
            } else {
                ParameterLabel(symbol: deadline ? "flag" : "calendar", title: caption, active: day != nil)
            }
        } popup: { shown in
            SchedulePanel(entry: $entry, option: deadline ? .deadline : .start, today: board.today) {
                shown.wrappedValue = false
            }
        }
        .help(deadline ? "Крайний срок" : "Дата старта")
        .accessibilityLabel(deadline ? "Крайний срок" : "Дата старта")
    }
}

// Buttons keep their intrinsic width and wrap when the inspector is narrowed.
struct ParameterRows: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(proposal.width ?? 558, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(bounds.width, subviews)
        for (view, point) in zip(subviews, result.positions) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                       proposal: .unspecified)
        }
    }

    private func layout(_ width: CGFloat, _ views: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        var x = 0.0, y = 0.0
        var positions = [CGPoint]()
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += 32 }
            positions.append(CGPoint(x: x, y: y))
            x += size.width + 4
        }
        return (CGSize(width: width, height: y + 28), positions)
    }
}

struct TaskInspector: View {
    @Bindable var board: Board
    @Binding var entry: Entry
    @State private var popup = TaskPopupState()
    @FocusState private var titleFocused: Bool
    @State private var title = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let parent = board.data.parent(of: entry) {
                    Button { board.open(parent) } label: {
                        Label(parent.title, systemImage: "arrow.turn.up.left").lineLimit(1)
                            .font(.system(size: 12)).foregroundStyle(Palette.accent)
                    }.buttonStyle(.plain).help("К родительской задаче")
                    Text("  /  ").foregroundStyle(Palette.muted)
                }
                Text(board.location(entry)).font(.system(size: 12)).lineLimit(1).foregroundStyle(Palette.muted)
                Spacer()
                tool(board.expanded ? "arrow.down.right.and.arrow.up.left" : "viewfinder",
                     board.expanded ? "Вернуться к списку" : "Развернуть задачу") {
                    board.expanded.toggle()
                }
                tool("xmark", "Свернуть панель задачи") {
                    if board.expanded { board.expanded = false }
                    else { board.finishInline(); board.showDetail = false }
                }
            }.padding(.leading, 15).padding(.trailing, 8).frame(height: 44)
            Color.white.opacity(0.05).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    if entry.isNote { Image(systemName: "note.text").frame(width: 20, height: 24) }
                    else {
                        TaskCheck(done: entry.done, priority: entry.priority) { entry.done.toggle() }
                            .disabled(entry.trimmedTitle.isEmpty)
                    }
                    TextField(entry.kindTitle, text: $title,
                              prompt: Text(entry.kindTitle).foregroundColor(Palette.muted))
                        .font(.system(size: 18, weight: .medium)).textFieldStyle(.plain)
                        .frame(minHeight: 24).focused($titleFocused)
                        .onChange(of: title) { _, value in
                            if titleFocused && entry.title != value { entry.title = value }
                        }
                        .onChange(of: titleFocused) { _, focused in
                            if !focused { title = entry.title }
                        }
                        .onChange(of: entry.title, initial: true) { _, value in
                            if !titleFocused { title = value }
                        }
                        .onSubmit { board.finishInline(); board.focusNote() }
                }.padding(.horizontal, 14).padding(.top, 11)
                TaskContent(entry: $entry, noteRequest: board.noteRequest, board: board)
                    .padding(.leading, 43).padding(.trailing, 22).padding(.top, 12).padding(.bottom, 8)
                parameters.padding(.horizontal, 11)
                metadata.frame(height: 44).padding(.horizontal, 11)
            }.disabled(entry.deleted)
        }
        .frame(maxWidth: board.expanded ? 850 : .infinity)
        .frame(maxWidth: .infinity)
        .background {
            Button("К заметке") { board.focusNote() }.keyboardShortcut(.return, modifiers: .shift).hidden()
        }
        .environment(popup)
        .popover(item: $board.options) { option in
            SchedulePanel(entry: $entry, option: option, today: board.today) { board.options = nil }
        }
        .onExitCommand {
            if popup.consumeEscape() { return }
            if board.expanded { board.expanded = false }
            else { board.clearSelection() }
        }
    }

    private var parameters: some View {
        ParameterRows {
            Menu {
                Button("К названию") { titleFocused = true }
                Button("К заметке") { board.focusNote() }
                if board.inline == nil {
                    TaskActions(board: board, item: entry)
                } else {
                    Button("Добавить пункт") { entry.addCheck() }
                }
                if board.inline != nil {
                    Button("Сохранить") { board.finishInline() }.disabled(entry.trimmedTitle.isEmpty)
                }
            } label: { ParameterLabel(symbol: "ellipsis") }
            .menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden).help("Действия")
            TaskParameters(board: board, entry: $entry)
        }
    }

    private var metadata: some View {
        HStack(spacing: 6) {
            if let created = entry.createdAt { Text("Создано " + stamp(created)) }
            if let modified = entry.modifiedAt { Text("Изменено " + stamp(modified)) }
            Spacer(minLength: 0)
        }.font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(2)
    }

    private func stamp(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.twoDigits).year().hour().minute().locale(Locale(identifier: "ru_RU")))
    }
}
#endif
