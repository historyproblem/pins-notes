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
        project(item.project)?.title ?? (item.day == nil && !item.deferred ? "Входящие" : "Без проекта")
    }
}

private struct TaskCheck: View {
    var done: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 3).strokeBorder(done ? Palette.accent : Palette.muted, lineWidth: 1.5)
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
    @FocusState private var editing: Bool
    @State private var hover = false
    private var selected: Bool { item.id == board.selected }
    private var metadata: Bool { item.day != nil || item.project != nil || item.deferred }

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
                TaskCheck(done: item.done) {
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
                        Text(item.title).strikethrough(item.done).lineLimit(1)
                        if !item.note.isEmpty { Image(systemName: "note.text").foregroundStyle(Palette.muted).font(.caption) }
                        Spacer(minLength: 0)
                    }
                }.font(.system(size: 14)).frame(height: 24)
                if metadata {
                    HStack(spacing: 6) {
                        if item.day != nil || item.deferred {
                            Text(item.day == board.today ? "Сегодня" : item.day?.text ?? "Когда-нибудь")
                            Text("/")
                        }
                        Circle().fill(board.project(item.project).map { Palette.projects[$0.color] } ?? Palette.accent)
                            .frame(width: 6, height: 6)
                        Text(board.location(item))
                    }.font(.system(size: 12)).lineLimit(1).foregroundStyle(Palette.muted).frame(height: 16)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8).padding(.horizontal, 8)
        .background(selected ? Palette.selected : hover ? Palette.field : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { if !creating { board.open(item) } }
        .onHover { hover = $0 }
        .padding(.horizontal, board.kanban && board.section == .today ? 4 : 42)
    }
}

struct TaskBar: View {
    @Bindable var board: Board
    let habits: Bool
    @AppStorage("hideNoteShortcut") private var hideShortcut = false

    var body: some View {
        HStack(spacing: 12) {
            if board.inline == nil {
                Button {
                    if habits { board.modal = .habit } else { board.createInList() }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus").font(.system(size: 13))
                        Text(habits ? "Новая привычка" : "Новая задача")
                    }
                    .font(.system(size: 12)).tracking(-0.1).padding(.horizontal, 10).frame(height: 32)
                    .foregroundStyle(Palette.accent)
                    .background(Palette.action, in: RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain).fixedSize().keyboardShortcut(.space, modifiers: [])
            }
            if let item = board.current, !item.deleted && !habits {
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
            if !habits { TipMarker(.create).offset(x: -5, y: 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
        .padding(.bottom, board.section == .unassigned ? 20 : 8)
    }
}

private struct ParameterLabel: View {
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

private struct ProjectButton: View {
    let board: Board
    @Binding var entry: Entry
    var compact = false

    var body: some View {
        Menu {
            Picker("Проект", selection: $entry.project) {
                Text("Без проекта").tag(UUID?.none)
                ForEach(board.data.projects) { Text($0.title).tag(Optional($0.id)) }
            }.pickerStyle(.inline)
        } label: {
            if compact {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").frame(width: 28, height: 28)
                    .foregroundStyle(Palette.muted)
            } else {
                let inbox = entry.project == nil && entry.day == nil && !entry.deferred
                ParameterLabel(symbol: inbox ? "tray" : "shuffle", title: board.location(entry),
                               active: inbox || entry.project != nil).frame(maxWidth: 200)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden).help("Перенести в проект")
            .accessibilityLabel("Перенести в проект")
    }
}

private struct DayButton: View {
    let board: Board
    @Binding var entry: Entry
    var compact = false
    var deadline = false
    @State private var shown = false

    private var day: Day? { deadline ? entry.deadline : entry.day }
    private var caption: String {
        if let day { return day == board.today ? "Сегодня" : day.text }
        if deadline { return "Крайний срок" }
        return entry.deferred ? "Когда-нибудь" : "Дата старта"
    }

    var body: some View {
        Button { shown = true } label: {
            if compact {
                Image(systemName: "calendar").font(.system(size: 15)).foregroundStyle(Palette.muted).frame(width: 28, height: 28)
            } else {
                ParameterLabel(symbol: deadline ? "flag" : "calendar", title: caption, active: day != nil)
            }
        }
        .buttonStyle(FlatButton()).help(deadline ? "Крайний срок" : "Дата старта")
        .accessibilityLabel(deadline ? "Крайний срок" : "Дата старта")
        .popover(isPresented: $shown) {
            VStack {
                DatePicker(caption, selection: Binding(get: { (day ?? board.today).date },
                                                        set: { choose(Day($0)) }), displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                HStack {
                    Button("Сегодня") { choose(board.today) }
                    if !deadline {
                        Button("Когда-нибудь") { entry.schedule(nil, deferred: true); shown = false }
                    }
                    Button("Без даты") { choose(nil) }
                }.buttonStyle(.plain).foregroundStyle(Palette.accent)
            }.padding(12)
        }
    }

    private func choose(_ value: Day?) {
        if deadline { entry.deadline = value } else { entry.schedule(value) }
        shown = false
    }
}

// Buttons keep their intrinsic width and wrap when the inspector is narrowed.
private struct ParameterRows: Layout {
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
    @FocusState private var noteFocused: Bool
    @FocusState private var titleFocused: Bool
    @State private var title = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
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
                    TaskCheck(done: entry.done) { entry.done.toggle() }
                        .disabled(entry.trimmedTitle.isEmpty)
                    TextField("Новая задача", text: $title,
                              prompt: Text("Новая задача").foregroundColor(Palette.muted))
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
                        .onSubmit { board.finishInline(); noteFocused = true }
                }.padding(.horizontal, 14).padding(.top, 11)
                TextEditor(text: $entry.note)
                    .scrollContentBackground(.hidden).font(.system(size: 14))
                    .focused($noteFocused)
                    .overlay(alignment: .topLeading) {
                        if entry.note.isEmpty {
                            Text("Напишите что-нибудь…").font(.system(size: 14)).foregroundStyle(Palette.muted)
                                .padding(.horizontal, 5).allowsHitTesting(false)
                        }
                    }
                    .padding(.leading, 38).padding(.trailing, 14).padding(.top, 12).padding(.bottom, 8)
                    .onChange(of: board.noteRequest) { _, _ in noteFocused = true }
                parameters.padding(.horizontal, 11)
                metadata.frame(height: 44).padding(.horizontal, 11)
            }.disabled(entry.deleted)
        }
        .frame(maxWidth: board.expanded ? 850 : .infinity)
        .frame(maxWidth: .infinity)
        .background {
            Button("К заметке") { board.focusNote() }.keyboardShortcut(.return, modifiers: .shift).hidden()
        }
        .onExitCommand {
            if board.expanded { board.expanded = false }
            else { board.clearSelection() }
        }
    }

    private var parameters: some View {
        ParameterRows {
            Menu {
                Button("К названию") { titleFocused = true }
                Button("К заметке") { board.focusNote() }
                Button(entry.done ? "Вернуть в работу" : "Завершить") { entry.done.toggle() }
                    .disabled(entry.trimmedTitle.isEmpty)
                if board.inline != nil {
                    Button("Сохранить") { board.finishInline() }.disabled(entry.trimmedTitle.isEmpty)
                }
            } label: { ParameterLabel(symbol: "ellipsis") }
            .menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden).help("Действия")
            Menu {
                Picker("Важность", selection: $entry.priority) {
                    Text("Без приоритета").tag(Int?.none)
                    Text("!  Низкая").tag(Optional(1))
                    Text("!!  Средняя").tag(Optional(2))
                    Text("!!!  Высокая").tag(Optional(3))
                }.pickerStyle(.inline)
            } label: {
                ParameterLabel(symbol: "exclamationmark.circle", active: entry.priority != nil)
            }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden).help("Важность")
            ProjectButton(board: board, entry: $entry)
            DayButton(board: board, entry: $entry)
            DayButton(board: board, entry: $entry, deadline: true)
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
