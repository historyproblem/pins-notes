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
        if let draft = board.creatingProject {
            ProjectEditor(board: board, project: draft).id(draft.id)
        } else if habits {
            HabitTracker(board: board)
        } else if board.section == .search || board.section == .filters {
            Discovery(board: board)
        } else if let project = board.activeProject {
            ProjectWorkspace(board: board, project: project).id(project.id)
        } else {
            if calendar { CalendarWorkspace(board: board) } else { standard }
        }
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
                OrderMenu(board: board)
            }
            .font(.title3).padding(.horizontal, 20).padding(.vertical, 12)
            if board.section == .plans && !board.isSearching { PlanStrip(board: board) }
            #endif
            if board.kanban && board.section == .today && !board.isSearching {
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
                                if allPlans {
                                    let groups = Dictionary(grouping: board.visible) { $0.day! }
                                    let dates = Set(groups.keys).union((0..<14).map(board.today.adding))
                                    ForEach(dates.sorted(), id: \.self) { day in
                                        PlanHeading(board: board, day: day)
                                        rows(groups[day] ?? [])
                                    }
                                } else if board.grouping != .none && board.section == .today && !board.isSearching {
                                    let grouped = Dictionary(grouping: board.visible) { entry in
                                        board.grouping == .project ? (board.project(entry.project)?.title ?? "Без проекта") :
                                            ((entry.deadline ?? board.today) < board.today ? "Просрочено" : "Остальные")
                                    }
                                    ForEach(grouped.keys.sorted(), id: \.self) { key in
                                        Text(key).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 44).padding(.vertical, 8)
                                        rows(grouped[key] ?? [])
                                    }
                                } else {
                                    rows(board.visible)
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
                TaskBar(board: board)
                #else
                HStack {
                    Button {
                        board.compose()
                    } label: {
                        Label(board.notebook ? "Новая заметка" : "Новая задача", systemImage: "plus")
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
                    Button("Новый проект") { board.newProject() }
                    Button("Новый блокнот") { board.newProject(book: true) }
                    Button("Новая заметка") { board.composeNote() }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28)
                }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden)
                    .foregroundStyle(Palette.muted).padding(.leading, 8).help("Меню раздела")
            }
            Spacer(minLength: 0)
            if board.section == .notes {
                Button("Новый блокнот") { board.newProject(book: true) }.buttonStyle(.plain).foregroundStyle(Palette.accent)
            }
            if !habits { OrderMenu(board: board) }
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
            if entry.isNote {
                ProjectRecord(board: board, entry: entry, card: false)
            } else {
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
    let board: Board
    @FocusState private var editingTitle: Bool
    @State private var option: TaskOption?
    @State private var focusNote = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField(entry.kindTitle, text: $entry.title, axis: .vertical)
                .font(.title3.weight(.semibold)).lineLimit(1...3).textFieldStyle(.plain)
                .focused($editingTitle).onAppear { editingTitle = entry.title.isEmpty }
            Divider()
            if !entry.isNote { Toggle("Выполнено", isOn: $entry.done) }
            LabeledContent("Проект") {
                Picker("", selection: $entry.project) {
                    Text("Без проекта").tag(UUID?.none)
                    ForEach(projects.filter { entry.isNote || !$0.isBook }) { Text($0.title).tag(Optional($0.id)) }
                }.labelsHidden()
            }
            if let project = board.project(entry.project), project.lanes != nil {
                LabeledContent("Секция") {
                    Picker("", selection: Binding(get: { project.column(for: entry) }, set: { entry.lane = $0 })) {
                        ForEach(project.columns) { Text($0.title).tag($0.id) }
                    }.labelsHidden()
                }
            }
            DisclosureGroup("Теги") { TagChooser(board: board, entry: $entry) }
            if !entry.isNote {
                LabeledContent("Приоритет") {
                    Picker("", selection: $entry.priority) {
                        Text("Нет").tag(nil as Int?)
                        ForEach(1...3, id: \.self) { Text(String(repeating: "!", count: $0)).tag(Optional($0)) }
                    }.labelsHidden()
                }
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
                if !entry.isNote {
                    Button("Срок") { option = .deadline }
                    if entry.successor == nil { Button("Повтор") { option = .series } }
                }
            }.buttonStyle(.plain).foregroundStyle(Palette.accent)
            .popover(item: $option) { selected in
                SchedulePanel(entry: $entry, option: selected, today: Day(.now)) { option = nil }
            }
            if let time = entry.time { Text(time.text).foregroundStyle(Palette.accent) }
            if let deadline = entry.deadline { Text("Срок · " + deadline.text) }
            if let recurrence = entry.recurrence { Text(recurrence.frequency.rawValue) }
            TaskContent(entry: $entry, noteRequest: focusNote).frame(height: 340)
            #if os(iOS)
            if !entry.isNote && board.data.entries.contains(where: { $0.id == entry.id }) {
                if let parent = board.data.parent(of: entry) {
                    Button("К родителю · " + parent.title) { board.commit(); board.open(parent) }
                        .disabled(entry.trimmedTitle.isEmpty)
                }
                ForEach(board.data.children(of: entry.id)) { child in
                    Button(child.title) { board.commit(); board.open(child) }.disabled(entry.trimmedTitle.isEmpty)
                }
                Button("Сохранить и добавить подзадачу") {
                    let parent = entry
                    board.commit()
                    board.composeChild(of: parent)
                }.disabled(entry.trimmedTitle.isEmpty)
            }
            #endif
        }.toggleStyle(.switch)
    }
}
