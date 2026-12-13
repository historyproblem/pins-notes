import SwiftUI

struct Workspace: View {
    @Bindable var board: Board

    private var habits: Bool { board.section == .habits && !board.isSearching }
    private var calendar: Bool { board.section == .calendar && !board.isSearching }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: board.isSearching ? "magnifyingglass" : board.section.icon)
                    .foregroundStyle(Palette.accent)
                Text(board.title).font(.system(size: 23, weight: .semibold)).lineLimit(1)
                Spacer()
                if !habits {
                    Menu {
                        Toggle("По алфавиту", isOn: $board.byTitle)
                        if !board.isSearching && board.section != .archive && board.section != .trash {
                            Toggle("Показывать выполненные", isOn: $board.showDone)
                        }
                    } label: { Image(systemName: "line.3.horizontal.decrease") }
                    .menuStyle(.borderlessButton).fixedSize().help("Порядок и вид списка")
                }
            }
            .font(.title3).padding(.horizontal, 20).padding(.vertical, 17)
            if habits {
                HabitList(board: board)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        if calendar {
                            DatePicker("День", selection: $board.date, displayedComponents: .date)
                                .datePickerStyle(.graphical).labelsHidden()
                                .onChange(of: board.date) { _, _ in board.selected = nil }
                            Text(Day(board.date).text).foregroundStyle(Palette.muted).padding(.vertical, 8)
                        }
                        if board.section == .plans && !board.isSearching {
                            let groups = Dictionary(grouping: board.visible) { $0.day! }
                            ForEach(groups.keys.sorted(), id: \.self) { day in
                                Text(day.text).font(.headline).foregroundStyle(day < board.today ? .orange : Palette.accent)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14).padding(.leading, 10)
                                rows(groups[day] ?? [])
                            }
                        } else {
                            rows(board.visible)
                        }
                        if calendar && board.visible.isEmpty {
                            Text("На этот день задач нет").foregroundStyle(Palette.muted).padding()
                        }
                    }.padding(.horizontal, 10)
                }
                .overlay {
                    if board.visible.isEmpty && !calendar {
                        VStack(spacing: 10) {
                            Text(emptyTitle).font(.system(size: 17, weight: .medium))
                            if board.isSearching {
                                Text("Попробуйте другое название или слово из заметки")
                            } else if board.section != .archive && board.section != .trash {
                                #if os(macOS)
                                Text("Создайте задачу через ⌘N или пробел")
                                #else
                                Text("Нажмите «Новая задача» внизу")
                                #endif
                            }
                        }.multilineTextAlignment(.center).padding().foregroundStyle(Palette.muted)
                    }
                }
            }
            if board.isSearching || (board.section != .trash && board.section != .archive) {
                HStack {
                    Button {
                        if habits { board.modal = .habit } else { board.compose() }
                    } label: {
                        Label(habits ? "Новая привычка" : "Новая задача", systemImage: "plus")
                            .font(.system(size: 15, weight: .medium)).padding(.horizontal, 15).frame(height: 41)
                            .foregroundStyle(Palette.accent)
                            .background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                    #if os(macOS)
                    .keyboardShortcut(.space, modifiers: [])
                    #endif
                    #if os(macOS)
                    Spacer()
                    #endif
                }.padding(16)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyTitle: String {
        if board.isSearching { return "Ничего не найдено" }
        switch board.section {
        case .trash: return "Корзина пуста"
        case .archive: return "Завершённых задач пока нет"
        case .today: return "На сегодня задач нет"
        case .inbox: return "Все входящие разобраны"
        default: return "Здесь пока нет задач"
        }
    }

    private func rows(_ entries: [Entry]) -> some View {
        ForEach(entries) { entry in
            HStack(spacing: 10) {
                icon(entry.deleted ? "arrow.uturn.backward" : entry.done ? "checkmark.circle.fill" : "circle",
                     entry.deleted ? "Восстановить" : entry.done ? "Вернуть в работу" : "Завершить") {
                    var updated = entry
                    if updated.deleted { updated.deleted = false } else { updated.done.toggle() }
                    board.data.save(updated)
                    if board.selected == entry.id { board.selected = nil }
                }.foregroundStyle(entry.done ? Palette.accent : Palette.muted).font(.title3)
                Button { board.open(entry) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.title).font(.system(size: 16)).strikethrough(entry.done).lineLimit(2)
                        HStack {
                            if let project = board.project(entry.project) {
                                Text(project.title).foregroundStyle(Palette.projects[project.color])
                            }
                            if let day = entry.day { Text(day == board.today ? "Сегодня" : day.text) }
                            if !entry.note.isEmpty { Image(systemName: "note.text") }
                        }.font(.caption).foregroundStyle(Palette.muted).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if !entry.deleted {
                    icon("trash", "В корзину") {
                        var updated = entry
                        updated.deleted = true
                        board.data.save(updated)
                        if board.selected == entry.id { board.selected = nil }
                    }.foregroundStyle(Palette.muted)
                }
            }
            .padding(10)
            .background(board.selected == entry.id ? Palette.field : .clear, in: RoundedRectangle(cornerRadius: 8))
            Divider()
        }
    }
}

struct HabitList: View {
    @Bindable var board: Board
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach($board.data.habits) { $habit in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(habit.title).font(.headline)
                        HStack {
                            ForEach(-6...0, id: \.self) { offset in
                                let day = Day(Day.calendar.date(byAdding: .day, value: offset, to: board.today.date)!)
                                let checked = habit.checks.contains(day)
                                Button { habit.toggle(day) } label: {
                                    VStack {
                                        Text(offset == 0 ? "Сег." : String(day.day)).font(.caption)
                                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(checked ? Palette.accent : Palette.muted).font(.title3)
                                    }.frame(maxWidth: .infinity)
                                }.buttonStyle(.plain).accessibilityLabel(day.text)
                                    .accessibilityValue(checked ? "Выполнено" : "Нет отметки")
                            }
                        }
                    }.padding(16).background(Palette.field, in: RoundedRectangle(cornerRadius: 12))
                }
            }.padding(.horizontal, 16)
        }.overlay {
            if board.data.habits.isEmpty {
                Text("Добавьте привычку, чтобы отмечать её каждый день")
                    .multilineTextAlignment(.center).foregroundStyle(Palette.muted).padding()
            }
        }
    }
}

#if os(macOS)
struct Inspector: View {
    @Bindable var board: Board
    var body: some View {
        VStack {
            HStack {
                Spacer()
                icon("xmark", "Скрыть панель") { board.showDetail = false }
            }.foregroundStyle(Palette.muted).padding(16)
            if let id = board.selected, let item = board.data.entries.first(where: { $0.id == id }) {
                Editor(entry: Binding(get: {
                    board.data.entries.first { $0.id == id } ?? item
                }, set: {
                    if !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { board.data.save($0) }
                }), projects: board.data.projects)
                .id(id).disabled(item.deleted).padding(.horizontal, 18)
            } else {
                Spacer()
                VStack(spacing: 10) {
                    Text("Выберите задачу").font(.system(size: 17, weight: .medium))
                    Text("Здесь появятся заметка, дата и проект выбранной задачи.")
                        .frame(maxWidth: 245).multilineTextAlignment(.center)
                }.foregroundStyle(Palette.muted).padding(.horizontal, 16)
                Spacer()
                Spacer()
            }
            Spacer()
        }
    }
}
#endif

struct Editor: View {
    @Binding var entry: Entry
    let projects: [Project]
    @FocusState private var editingTitle: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Название задачи", text: $entry.title, axis: .vertical)
                .font(.title3.weight(.semibold)).lineLimit(1...3).textFieldStyle(.plain)
                .focused($editingTitle).onAppear { editingTitle = entry.title.isEmpty }
            Divider()
            Toggle("Выполнено", isOn: $entry.done)
            Picker("Проект", selection: $entry.project) {
                Text("Без проекта").tag(UUID?.none)
                ForEach(projects) { Text($0.title).tag(Optional($0.id)) }
            }
            Toggle("Указать дату", isOn: Binding(get: { entry.day != nil }, set: { entry.day = $0 ? Day(.now) : nil }))
            if let day = entry.day {
                DatePicker("Дата", selection: Binding(get: { day.date }, set: { entry.day = Day($0) }), displayedComponents: .date)
            }
            Divider()
            Text("Заметка").font(.headline).foregroundStyle(Palette.muted)
            TextEditor(text: $entry.note).font(.body).scrollContentBackground(.hidden).frame(minHeight: 110)
        }.toggleStyle(.switch)
    }
}
