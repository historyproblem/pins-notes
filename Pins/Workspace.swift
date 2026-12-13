import SwiftUI

struct Workspace: View {
    @Bindable var board: Board

    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    private var habits: Bool { board.section == .habits && !board.isSearching }
    private var previewTask: Bool {
        #if os(macOS)
        guard board.modal == .task, !board.isSearching else { return false }
        switch board.section {
        case .today, .inbox, .project: return true
        default: return false
        }
        #else
        return false
        #endif
    }
    private var calendar: Bool { board.section == .calendar && !board.isSearching }

    private var allPlans: Bool { board.section == .plans && !board.isSearching && board.planDay == nil }
    var body: some View {
        #if os(macOS)
        if calendar { CalendarWorkspace(board: board) } else { standard }
        #else
        standard
        #endif
    }

    private var standard: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            desktopTitle
            if board.section == .plans && !board.isSearching { PlanStrip(board: board) }
            #else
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
            #endif
            if habits {
                HabitList(board: board)
            } else if board.kanban && board.section == .today && !board.isSearching {
                kanban
            } else {
                ScrollViewReader { scroll in
                    GeometryReader { area in
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                #if os(macOS)
                                if previewTask {
                                    DesktopRow(board: board, item: board.draft, creating: false, preview: true)
                                }
                                if let item = board.inline {
                                    DesktopRow(board: board, item: item, creating: true)
                                        .id("draft-" + item.id.uuidString)
                                }
                                #endif
                                if calendar {
                                    DatePicker("День", selection: $board.date, displayedComponents: .date)
                                        .datePickerStyle(.graphical).labelsHidden()
                                        .onChange(of: board.date) { _, _ in board.selected = nil }
                                    Text(Day(board.date).text).foregroundStyle(Palette.muted).padding(.vertical, 8)
                                }
                                if allPlans {
                                    let groups = Dictionary(grouping: board.visible) { $0.day! }
                                    let dates = Set(groups.keys).union((0..<14).map(board.today.adding))
                                    ForEach(dates.sorted(), id: \.self) { day in
                                        #if os(macOS)
                                        PlanHeading(board: board, day: day)
                                        #else
                                        Text(day.text).font(.headline).foregroundStyle(day < board.today ? .orange : Palette.accent)
                                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 14).padding(.leading, 10)
                                        #endif
                                        rows(groups[day] ?? [])
                                    }
                                } else {
                                    rows(board.visible)
                                }
                                if calendar && board.visible.isEmpty {
                                    Text("На этот день задач нет").foregroundStyle(Palette.muted).padding()
                                }
                            }
                            #if os(macOS)
                            .padding(.top, 6)
                            .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .top)
                            .background {
                                Color.clear.contentShape(Rectangle()).onTapGesture { board.clearSelection() }
                            }
                            #else
                            .padding(.horizontal, 10)
                            #endif
                        }
                    }
                    .id(board.planDay)
                    .onChange(of: board.inline?.id) { _, id in
                        if let id { scroll.scrollTo("draft-" + id.uuidString, anchor: .top) }
                    }
                    .overlay {
                        if !previewTask && board.inline == nil && board.visible.isEmpty && !calendar && !allPlans {
                            #if os(macOS)
                            GeometryReader { geometry in
                                VStack(spacing: 10) {
                                    Text(board.isSearching ? "Ничего не найдено" : "Тут пока ничего нет")
                                        .font(.system(size: 16, weight: .light)).tracking(0.08)
                                    if board.isSearching {
                                        Text("Попробуйте другое название или слово из заметки")
                                    } else if board.section != .trash && board.section != .archive {
                                        Text("Нажмите CMD+N или SPACE для создания новой задачи").tracking(-0.35)
                                    }
                                }
                                .font(.system(size: 12, weight: .light)).foregroundStyle(Palette.muted)
                                .multilineTextAlignment(.center).frame(width: geometry.size.width - 24)
                                .position(x: geometry.size.width / 2,
                                          y: DesktopLayout.emptyListCenter(height: geometry.size.height, today: board.section == .today))
                            }.allowsHitTesting(false)
                            #else
                            VStack(spacing: 10) {
                                Text(emptyTitle).font(.system(size: 17, weight: .medium))
                                if board.isSearching {
                                    Text("Попробуйте другое название или слово из заметки")
                                } else if board.section != .archive && board.section != .trash {
                                    Text("Нажмите «Новая задача» внизу")
                                }
                            }.multilineTextAlignment(.center).padding().foregroundStyle(Palette.muted)
                            #endif
                        }
                    }
                }
            }
            if board.isSearching || (board.section != .trash && board.section != .archive) {
                #if os(macOS)
                TaskBar(board: board, habits: habits)
                #else
                HStack {
                    Button {
                        if habits { board.modal = .habit } else { board.compose() }
                    } label: {
                        Label(habits ? "Новая привычка" : "Новая задача", systemImage: "plus")
                            .font(.system(size: 15, weight: .medium)).padding(.horizontal, 15).frame(height: 41)
                            .foregroundStyle(Palette.accent)
                            .background(Palette.field, in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain)
                }
                .padding(16)
                #endif
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: board.kanban) { _, _ in board.clearSelection() }
    }

    #if os(macOS)
    private var desktopTitle: some View {
        HStack(spacing: 0) {
            Button { board.showSidebar.toggle() } label: {
                Image(systemName: board.isSearching ? "magnifyingglass" : board.section.icon)
                    .font(.system(size: 15)).frame(width: 28, height: 28)
            }.buttonStyle(FlatButton()).help("Боковое меню")
            Text(board.title).font(.system(size: 20, weight: .medium)).tracking(0.76).lineLimit(1).padding(.leading, 8)
            if board.section == .today && !board.isSearching {
                Menu {
                    Picker("Режим", selection: $board.kanban) {
                        Text("Список").tag(false)
                        Text("Канбан").tag(true)
                    }.pickerStyle(.inline)
                    Divider()
                    Button("Открыть в новом окне") { openWindow(id: "planner") }
                    Button("Новая задача") { board.createInList() }
                    Button("Новый проект") { board.modal = .project }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28)
                }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden)
                    .foregroundStyle(Palette.muted).padding(.leading, 8).help("Меню раздела")
            }
            Spacer(minLength: 0)
            if !habits {
                Menu {
                    Toggle("По алфавиту", isOn: $board.byTitle)
                    if !board.isSearching && board.section != .archive && board.section != .trash {
                        Toggle("Показывать выполненные", isOn: $board.showDone)
                    }
                } label: {
                    Image(systemName: "line.3.horizontal.decrease").font(.system(size: 16))
                        .frame(width: 28, height: 28)
                }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden)
                    .foregroundStyle(Palette.muted).help("Сортировка и вид списка")
            }
        }.padding(.leading, 12).padding(.trailing, 18).frame(height: 44)
        .overlay(alignment: .topLeading) {
            if board.section == .today && !board.isSearching { TipMarker(.today).offset(x: 11, y: 4) }
        }
    }
    #endif

    private var kanban: some View {
        let entries = board.data.list(.today, today: board.today, selected: board.today, showDone: true)
        return ScrollView([.horizontal, .vertical]) {
            HStack(alignment: .top, spacing: 14) {
                ForEach([false, true], id: \.self) { done in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(done ? "Выполнено" : "К выполнению").font(.headline).padding(.leading, 10)
                        rows(entries.filter { $0.done == done })
                    }.frame(width: 240)
                }
            }.padding()
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            #if os(macOS)
            DesktopRow(board: board, item: entry, creating: false)
            #else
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
            }
            .padding(10)
            .background(board.selected == entry.id ? Palette.selected : .clear)
            Divider()
            #endif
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
                    }.padding(12)
                    Divider()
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
        VStack(spacing: 0) {
            if let item = board.current {
                TaskInspector(board: board, entry: board.binding(for: item))
                    .id(item.id)
            } else {
                HStack {
                    Spacer()
                    tool("xmark", "Свернуть панель задачи") {
                        board.showDetail = false
                    }
                }.padding(.trailing, 8).frame(height: 44)
                GeometryReader { geometry in
                    VStack(spacing: 10) {
                        Text("Выберите задачу").font(.system(size: 16, weight: .light)).tracking(0.06)
                        Text("Кликните по задаче: заметка и другие параметры появятся в этом блоке.")
                            .font(.system(size: 12, weight: .light)).tracking(-0.33).multilineTextAlignment(.center).lineSpacing(2)
                    }
                    .foregroundStyle(Palette.muted)
                    .frame(width: geometry.size.width - 64)
                    .position(x: geometry.size.width / 2, y: geometry.size.height * 0.25 - 10)
                }
            }
        }
    }
}
#endif

struct Editor: View {
    @Binding var entry: Entry
    let projects: [Project]
    @FocusState private var editingTitle: Bool
    @State private var option: TaskOption?
    @State private var focusNote = 0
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
            Toggle("Указать дату", isOn: Binding(get: { entry.day != nil }, set: { entry.schedule($0 ? Day(.now) : nil) }))
            if entry.day == nil {
                Toggle("Когда-нибудь", isOn: Binding(get: { entry.deferred }, set: { entry.someday = $0 }))
            }
            if let day = entry.day {
                DatePicker("Дата", selection: Binding(get: { day.date }, set: { entry.schedule(Day($0)) }), displayedComponents: .date)
            }
            Divider()
            Text("Заметка").font(.headline).foregroundStyle(Palette.muted)
            HStack {
                Button("Чек-лист") { entry.addCheck() }
                Button("Время") { option = .start }
                Button("Срок") { option = .deadline }
                if entry.successor == nil { Button("Повтор") { option = .series } }
            }.buttonStyle(.plain).foregroundStyle(Palette.accent)
            .popover(item: $option) { selected in
                SchedulePanel(entry: $entry, option: selected, today: Day(.now)) { option = nil }
            }
            TaskContent(entry: $entry, noteRequest: focusNote).frame(minHeight: 240)
        }.toggleStyle(.switch)
    }
}
