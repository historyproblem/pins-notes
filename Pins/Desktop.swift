#if os(macOS)
import SwiftUI

struct Desktop: View {
    @Bindable var board: Board
    @AppStorage("inspectorWidth") private var preferredWidth = 558.0
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) {
            if board.showSidebar && !board.expanded { Sidebar(board: board).frame(width: 250) }
            VStack(spacing: 0) {
                if !board.expanded {
                    DesktopToolbar(board: board)
                    FocusStrip(board: board)
                }
                Color.white.opacity(0.05).frame(height: 1)
                GeometryReader { area in
                    let tagsWidth = board.tagsVisible && !board.expanded ? min(320, area.size.width - 320) : 0
                    let overlayTags = area.size.width - tagsWidth < 620
                    let calendar = (board.section == .calendar && !board.isSearching) || board.section == .filters
                    let planning = board.planning && !board.expanded && !calendar
                    let extra = planning && board.current != nil && board.showDetail && area.size.width - tagsWidth >= 1020
                    let detail = board.showDetail && (board.section != .habits || board.isSearching)
                    let split = board.creatingProject == nil && (planning || (detail && ((!calendar && !board.projectBoard) || board.current != nil)))
                    let side = extra ? min(520, area.size.width * 0.36) : 0
                    let width = area.size.width - side - (overlayTags ? 0 : tagsWidth)
                    // Resizing the window changes the task list first. Never overwrite
                    // the user's preferred detail width when the window gets narrower.
                    let resting = DesktopLayout.inspector(preferredWidth, available: width)
                    let right = DesktopLayout.inspector(resting - drag, available: width)
                    HStack(spacing: 0) {
                        if !board.expanded { Workspace(board: board) }
                        if split {
                            Palette.divider.frame(width: 1)
                            if !planning || extra {
                                Inspector(board: board).frame(width: board.expanded ? width - 1 : right - 1)
                            }
                            if planning {
                                if extra { Palette.divider.frame(width: 1) }
                                CalendarWorkspace(board: board, compact: true).frame(width: (extra ? side : right) - 1)
                            }
                        }
                    }
                    .frame(width: width + side)
                    .onChange(of: area.size.width - tagsWidth, initial: true) { _, value in board.roomForPlanning = value >= 1020 }
                    .overlay(alignment: .trailing) {
                        if split && !board.expanded {
                            Color.clear.frame(width: 8).contentShape(Rectangle())
                                .onHover { inside in
                                    if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                                }
                                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                                    .updating($drag) { value, delta, _ in delta = value.translation.width }
                                    .onEnded { move in
                                        preferredWidth = DesktopLayout.inspector(resting - move.translation.width, available: width)
                                    })
                                .offset(x: 4 - right - side)
                        }
                    }
                    .frame(width: area.size.width, alignment: .leading)
                    .overlay(alignment: .trailing) {
                        if tagsWidth > 0 { TagsPanel(board: board).frame(width: tagsWidth).shadow(radius: 6) }
                    }
                }
            }
        }
    }
}

struct FlatButton: ButtonStyle {
    var selected = false
    var radius: CGFloat = 4
    func makeBody(configuration: Configuration) -> some View {
        Effect(label: configuration.label, selected: selected, pressed: configuration.isPressed, radius: radius)
    }
    private struct Effect: View {
        let label: ButtonStyleConfiguration.Label
        let selected: Bool
        let pressed: Bool
        let radius: CGFloat
        @State private var hovering = false
        var body: some View {
            label.contentShape(Rectangle())
                .background(selected || pressed ? Palette.selected : hovering ? Palette.field : .clear,
                            in: RoundedRectangle(cornerRadius: radius))
                .onHover { hovering = $0 }
        }
    }
}

func tool(_ symbol: String, _ title: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol).font(.system(size: 15))
            .foregroundStyle(selected ? Palette.accent : Palette.muted)
            .frame(width: 28, height: 28)
    }.buttonStyle(FlatButton()).help(title).accessibilityLabel(title)
}

struct Sidebar: View {
    @Bindable var board: Board
    @State private var overProjects = false
    @State private var projectsVisible = true
    @State private var storage = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                tool("cloud", "Состояние синхронизации") { storage.toggle() }
                    .popover(isPresented: $storage) {
                        Text("Данные хранятся на этом Mac. Синхронизация пока не подключена.")
                            .frame(width: 220).padding()
                    }
            }.padding(.trailing, 6).frame(height: 40)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(SectionID.primary, id: \.self) { section in
                        row(section, section.label, Palette.accent)
                    }
                    HStack(spacing: 2) {
                        Text("Мои проекты").font(.system(size: 12)).tracking(-0.18)
                        Spacer()
                        if overProjects {
                            tool("plus", "Новый проект", selected: true) { board.newProject() }
                                .background { Circle().fill(Palette.action).frame(width: 24, height: 24) }
                        }
                        if overProjects || !projectsVisible {
                            tool(projectsVisible ? "chevron.down" : "chevron.right", "Свернуть или раскрыть проекты") {
                                projectsVisible.toggle()
                            }
                        }
                    }
                    .foregroundStyle(Palette.muted).padding(.leading, 16).padding(.trailing, 6)
                    .frame(height: 32).contentShape(Rectangle())
                    .padding(.top, 8)
                    .overlay(alignment: .top) { TipMarker(.sidebar).offset(y: -8) }
                    if projectsVisible {
                        ForEach(board.data.projects) { project in
                            if board.focusProject == nil || board.focusProject == project.id {
                                let color = Palette.projects[project.color]
                                row(.project(project.id), project.title, color)
                                    .padding(.leading, project.parent == nil ? 0 : 16)
                                    .contextMenu { ProjectActions(board: board, project: project) }
                                    .overlay(alignment: .leading) { color.frame(width: 2) }
                            }
                        }
                        Button { board.newProject() } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "plus").frame(width: 20)
                                Text("Новый проект").font(.system(size: 12)).tracking(-0.18)
                                Spacer()
                            }.padding(.horizontal, 8).frame(height: 32).foregroundStyle(Palette.muted)
                        }
                        .buttonStyle(FlatButton()).padding(.horizontal, 8).padding(.top, 6)
                        .contextMenu { Button("Новый блокнот") { board.newProject(book: true) } }
                    }
                }.padding(.top, 8)
            }
            .onHover { overProjects = $0 }
            HStack(spacing: 4) {
                ForEach([SectionID.unassigned, .someday, .archive, .trash], id: \.self) { section in
                    footer(section.icon, section.label, board.section == section && !board.isSearching) { board.go(section) }
                }
                footer("note.text", "Заметки", board.section == .notes) { board.go(.notes) }
                footer("gearshape", "Настройки", false) { board.modal = .settings }
            }.padding(8)
        }.background(Palette.sidebar)
    }

    private func footer(_ symbol: String, _ title: String, _ active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity).frame(height: 32)
        }.buttonStyle(FlatButton(selected: active, radius: 8)).help(title).accessibilityLabel(title)
    }

    private func row(_ section: SectionID, _ title: String, _ color: Color) -> some View {
        let count = board.items(section).filter { !$0.isNote }.count
        return Button { board.go(section) } label: {
            HStack(spacing: 10) {
                if case .project(let id) = section, let project = board.project(id) {
                    ProjectMark(project: project).font(.system(size: 15)).frame(width: 20)
                } else { Image(systemName: section.icon).font(.system(size: 15)).foregroundStyle(color).frame(width: 20) }
                Text(title).font(.system(size: 14, weight: .regular)).tracking(0.09).lineLimit(1)
                Spacer(minLength: 0)
                if count > 0 && section != .calendar && section != .plans {
                    Text("\(count)").font(.system(size: 12)).tracking(-0.18).foregroundStyle(Palette.muted.opacity(0.65))
                }
            }
            .padding(.horizontal, 8).frame(height: 32)
        }
        .buttonStyle(FlatButton(selected: board.section == section && !board.isSearching, radius: 8))
        .padding(.horizontal, 8)
    }
}

struct DesktopToolbar: View {
    @Bindable var board: Board
    @FocusState private var searching: Bool
    @Environment(\.openWindow) private var openWindow
    @AppStorage("readNotices") private var readNotices = ""
    @AppStorage("muteReminders") private var muted = false
    @State private var notices = false
    @State private var focus = false
    @State private var jumpDate = Date()
    @State private var showJump = false

    var body: some View {
        HStack(spacing: 4) {
            if !board.showSidebar {
                tool("sidebar.left", "Показать меню") { board.showSidebar = true }.padding(.leading, 80)
            }
            if !searching || board.section == .search {
            Spacer(minLength: 0)
            tool("plus", "Новая задача в отдельном окне") { board.quickAdd() }
            Button {
                board.compose()
                board.dictation = true
            } label: {
                Image(systemName: "waveform").font(.system(size: 16))
                    .foregroundStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 28, height: 28)
            }.buttonStyle(FlatButton()).help("Голосовой ввод").accessibilityLabel("Голосовой ввод")
            }
            if board.section == .search {
                Button { board.searchRequest += 1 } label: {
                    Label("Поиск", systemImage: "magnifyingglass").frame(width: 160, height: 28)
                }.buttonStyle(FlatButton()).keyboardShortcut("f")
            } else { search }
            if searching && board.section != .search {
                Button("Искать везде") { searching = false; board.searchEverywhere() }
                    .buttonStyle(.plain).foregroundStyle(Palette.accent)
                tool("xmark", "Выйти из поиска") { board.query = ""; searching = false }
            } else {
            tool("rectangle.split.2x1", "Режим отображения") {
                board.finishInline()
                board.planning = false
                board.showDetail.toggle()
            }
            tool("calendar", "Перейти к дате") {
                jumpDate = board.section == .calendar ? board.date : (board.planDay ?? board.today).date
                showJump = true
            }
            .popover(isPresented: $showJump) {
                VStack {
                    DatePicker("Дата", selection: $jumpDate, displayedComponents: .date)
                    DatePicker("Выберите день", selection: $jumpDate, displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden()
                    HStack {
                        Button("Сегодня") { jumpDate = board.today.date }
                        Spacer()
                        Button("Открыть день") { showJump = false; board.jump(to: Day(jumpDate)) }
                            .keyboardShortcut(.defaultAction)
                    }
                }.padding()
            }
            tool("timer", "Помодоро", selected: board.timerRunning) { board.showTimer() }
            tool(muted ? "bell.slash" : "bell", "Уведомления") { notices.toggle() }
                .overlay(alignment: .topTrailing) {
                    if !board.overdue.isEmpty && readNotices != board.noticeKey {
                        Circle().fill(Color(rgb: 0xED6A5E)).frame(width: 4, height: 4).padding(4)
                            .allowsHitTesting(false)
                    }
                }
                .popover(isPresented: $notices, arrowEdge: .bottom) {
                    NoticePanel(board: board) { notices = false }
                        .frame(width: 355).background(Palette.sidebar)
                }
            if board.extended { extras }
            Palette.divider.frame(width: 1, height: 22)
            tool(board.extended ? "chevron.right.2" : "chevron.left.2",
                 board.extended ? "Свернуть инструменты" : "Развернуть инструменты") { board.extended.toggle() }
            }
        }.padding(.trailing, 18).frame(height: 40)
        .onChange(of: board.section) { _, _ in searching = false }
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
            TextField("", text: $board.query)
                .background(alignment: .leading) {
                    if board.query.isEmpty { Text("Поиск").foregroundStyle(Palette.muted).allowsHitTesting(false) }
                }
                .textFieldStyle(.plain).focused($searching).accessibilityLabel("Поиск")
                .onSubmit { searching = false; board.searchEverywhere() }
                .onExitCommand { board.query = ""; searching = false }
            if !board.query.isEmpty {
                icon("xmark.circle.fill", "Очистить") { board.query = "" }
            }
        }
        .font(.system(size: 14)).padding(.horizontal, 9)
        .frame(minWidth: 105, idealWidth: 160, maxWidth: searching ? .infinity : 160, minHeight: 28, maxHeight: 28)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
        .overlay(alignment: .topLeading) { TipMarker(.search).offset(x: -5, y: -2) }
        .background { Button("") { searching = true }.keyboardShortcut("f").hidden() }
    }

    @ViewBuilder private var extras: some View {
        tool("target", "Привычки") { board.go(.habits) }
        tool("line.3.horizontal.decrease", "Фильтр задач") { board.go(.filters) }
        tool("book", "Календарь планирования", selected: board.planning) {
            board.finishInline()
            if board.section == .calendar && !board.isSearching { board.go(.today) }
            board.planning.toggle()
        }
        tool("tag", "Теги", selected: board.tagsVisible) { board.tagsVisible.toggle() }
        tool("cup.and.saucer", "Проверка проектов", selected: board.reviewing) {
            if board.reviewing { board.reviewing = false }
            else if board.data.projects.contains(where: { !$0.isBook }) { board.startReview() }
            else { focus = true }
        }
        tool("viewfinder", "Фокус", selected: board.focusProject != nil) { focus.toggle() }
            .popover(isPresented: $focus) { projects(focusing: true) }
        tool("plus.rectangle.on.rectangle", "Открыть в новом окне") { openWindow(id: "planner") }
            .keyboardShortcut("n", modifiers: [.control, .command])
    }

    private func projects(focusing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(focusing ? "Фокус на проекте" : "Проверка проектов").font(.headline)
            if board.data.projects.isEmpty { Text("Пока нет проектов") }
            if focusing && board.focusProject != nil {
                Button("Показать все проекты") { board.focusProject = nil; focus = false }
            }
            ForEach(board.data.projects) { project in
                Button("\(project.title) · \(board.items(.project(project.id)).count)") {
                    if focusing { board.focusProject = project.id }
                    board.go(.project(project.id))
                    focus = false
                }.buttonStyle(.plain)
            }
        }.padding()
    }
}

enum WorkspaceTip: String {
    case sidebar, today, search, create

    var text: String {
        switch self {
        case .sidebar: "Во «Входящих» можно быстро записать дело. Добавьте дату, и задача появится в «Планах»."
        case .today: "Здесь собраны задачи на сегодня из всех проектов. Нажмите на звезду, чтобы скрыть или открыть боковое меню."
        case .search: "Нажмите ⌘F, чтобы искать задачи по названию, тексту заметки или названию проекта."
        case .create: "Создайте задачу кнопкой, пробелом или сочетанием ⌘N. В разделе «Сегодня» дата уже выбрана."
        }
    }
}

struct TipMarker: View {
    let tip: WorkspaceTip
    @AppStorage private var seen: Bool
    @AppStorage("showTips") private var enabled = true
    @State private var presented = false

    init(_ tip: WorkspaceTip) {
        self.tip = tip
        _seen = AppStorage(wrappedValue: false, "tipSeen." + tip.rawValue)
    }

    var body: some View {
        if enabled && !seen {
            Button { presented.toggle() } label: {
                Circle().fill(Color(rgb: 0xF4BE52))
                    .frame(width: 8, height: 8)
                    .background { Circle().fill(Color(rgb: 0xF4BE52).opacity(0.19)).frame(width: 20, height: 20) }
                    .frame(width: 12, height: 12).contentShape(Circle())
            }
            .buttonStyle(.plain).accessibilityLabel("Подсказка").help(tip.text)
            .popover(isPresented: $presented) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(tip.text).fixedSize(horizontal: false, vertical: true)
                    Button("Скрыть подсказки") { enabled = false; presented = false }.buttonStyle(.plain)
                    Button("Понятно") { presented = false; seen = true }.buttonStyle(.plain)
                        .foregroundStyle(Palette.accent)
                }.frame(width: 235, alignment: .leading).padding()
            }
        }
    }
}
#endif
