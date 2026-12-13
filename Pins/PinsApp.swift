import SwiftUI

@main
struct PinsApp: App {
    @State private var library = Library()
    @FocusedValue(\.currentBoard) private var activeBoard

    var body: some Scene {
        WindowGroup(id: "planner") {
            PlannerWindow(library: library)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .preferredColorScheme(.dark)
                .tint(Palette.accent)
                #if os(macOS)
                .frame(minWidth: 910, minHeight: 560)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1366, height: 768)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Новая задача") { activeBoard?.compose() }.keyboardShortcut("n")
                    .disabled(activeBoard == nil || activeBoard?.modal != nil || library.blocked)
                Button("Новый проект") { activeBoard?.modal = .project }.keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(activeBoard == nil || activeBoard?.modal != nil || library.blocked)
            }
        }
        #endif
    }
}

private struct BoardFocus: FocusedValueKey {
    typealias Value = Board
}

private extension FocusedValues {
    var currentBoard: Board? {
        get { self[BoardFocus.self] }
        set { self[BoardFocus.self] = newValue }
    }
}

private struct PlannerWindow: View {
    @State private var board: Board

    init(library: Library) {
        _board = State(initialValue: Board(library: library))
    }

    var body: some View {
        Home(board: board).focusedSceneValue(\.currentBoard, board)
    }
}

enum Palette {
    static let canvas = Color(rgb: 0x080D20)
    static let sidebar = Color(rgb: 0x0C1326)
    static let field = Color(rgb: 0x141C33)
    static let selected = Color(rgb: 0x132748)
    static let action = Color(rgb: 0x111D35)
    static let accent = Color(rgb: 0x4999E3)
    static let muted = Color(rgb: 0x989EB0)
    static let divider = Color(rgb: 0x252B40)
    static let projects: [Color] = [.indigo, .pink, .orange, .teal, .purple, .blue]
}

extension Color {
    init(rgb: Int) {
        self.init(.displayP3, red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
}

enum Panel: String, Identifiable {
    case task, project, habit, timer, settings, notifications, menu, calendar
    var id: Self { self }
}

@Observable
final class Library {
    private let url: URL
    private(set) var blocked = false
    var issue: String?
    var data: Planner {
        didSet {
            guard !blocked else { return }
            do { try data.write(to: url) }
            catch { issue = "Не удалось сохранить изменения. " + error.localizedDescription }
        }
    }
    init() {
        url = URL.applicationSupportDirectory.appending(path: "com.historyproblem.pinsnotes/planner.json")
        do { data = try Planner.load(from: url) }
        catch {
            data = Planner()
            blocked = true
            issue = "Не удалось открыть данные. Запись заблокирована для защиты файла. " + error.localizedDescription
        }
    }

}

@Observable
final class Board {
    let library: Library
    var data: Planner {
        get { library.data }
        set { library.data = newValue }
    }
    init(library: Library) { self.library = library }

    var section = SectionID.today
    var selected: UUID?
    var query = ""
    var showDetail = true
    var showSidebar = true
    var showDone = false
    var byTitle = false
    var date = Date()
    var today = Day(.now)
    var modal: Panel?
    var draft = Entry(title: "")
    var timerEnd: Date?

    var focusProject: UUID?
    var extended = true
    var kanban = false
    var planning = false
    var dictation = false

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var title: String {
        if isSearching { return "Поиск" }
        if case let .project(id) = section { return project(id)?.title ?? section.label }
        return section.label
    }
    func project(_ id: UUID?) -> Project? { data.projects.first { $0.id == id } }
    func items(_ section: SectionID) -> [Entry] {
        data.list(section, today: today, selected: Day(date))
    }
    var visible: [Entry] {
        let rows = data.list(section, today: today, selected: Day(date), search: query, showDone: showDone)
        return byTitle ? rows.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : rows
    }
    var overdue: [Entry] {
        items(.plans).filter { ($0.day ?? today) < today }
    }
    func go(_ destination: SectionID) {
        query = ""
        selected = nil
        section = destination
        if case .project(let id) = destination, focusProject != nil { focusProject = id }
        modal = nil
    }
    func compose() {
        dictation = false
        draft = Entry(title: "")
        if !isSearching {
            switch section {
            case .today, .unassigned: draft.day = today
            case .someday: draft.someday = true
            case .calendar: draft.day = Day(date)
            case .plans: draft.day = today
            case .project(let id): draft.project = id
            default: break
            }
        }
        modal = .task
    }
    func open(_ entry: Entry) {
        selected = entry.id
        #if os(iOS)
        draft = entry
        modal = .task
        #else
        showDetail = true
        planning = false
        #endif
    }
    func commit() {
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.title.isEmpty else { return }
        data.save(draft)
        modal = nil
        if !visible.contains(where: { $0.id == draft.id }) {
            if draft.done { go(.archive) }
            else if draft.deferred { go(.someday) }
            else if let project = draft.project { go(.project(project)) }
            else if let day = draft.day { date = day.date; go(day == today ? .today : .calendar) }
            else { go(.inbox) }
        }
        selected = draft.id
    }
}

struct Home: View {
    @Bindable var board: Board
    @Environment(\.scenePhase) private var phase
    @FocusState private var searching: Bool

    var body: some View {
        Group {
            #if os(macOS)
            Desktop(board: board).ignoresSafeArea(.container, edges: .top)
            #else
            VStack(spacing: 0) {
                toolbar
                Divider()
                Workspace(board: board)
            }
            #endif
        }
        .foregroundStyle(.white)
        .background(Palette.canvas.ignoresSafeArea())
        .disabled(board.library.blocked)
        .sheet(item: $board.modal) { panel in
            PanelView(board: board, panel: panel)
                .presentationBackground(Palette.sidebar)
        }
        .alert("Хранилище Pins", isPresented: Binding(get: { board.library.issue != nil }, set: { if !$0 { board.library.issue = nil } })) {
            Button("Закрыть") { board.library.issue = nil }
        } message: { Text(board.library.issue ?? "") }
        .onChange(of: phase) { _, _ in board.today = Day(.now) }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in board.today = Day(.now) }
        .onChange(of: board.query) { _, _ in board.selected = nil }
    }

    #if os(iOS)
    private var toolbar: some View {
        HStack(spacing: 14) {
            icon("sidebar.left", "Разделы") { board.modal = .menu }
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                TextField("Поиск", text: $board.query)
                    .textFieldStyle(.plain).focused($searching)
                    .foregroundStyle(.white)
                if !board.query.isEmpty {
                    icon("xmark.circle.fill", "Очистить") { board.query = "" }
                }
            }
            .padding(.horizontal, 9).frame(maxWidth: 260, minHeight: 31)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 7))
            icon("calendar", "Выбрать день") { board.modal = .calendar }
            icon("timer", "Помодоро") { board.modal = .timer }
                .overlay(alignment: .topTrailing) { if board.timerEnd != nil { dot } }
            icon("bell", "Сводка") { board.modal = .notifications }
                .overlay(alignment: .topTrailing) { if !board.overdue.isEmpty { dot } }
        }
        .font(.system(size: 16))
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, 16)
        .frame(height: 52)
    }
    private var dot: some View { Circle().fill(.orange).frame(width: 6, height: 6) }
    #endif
}

func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: name).frame(minWidth: 22, minHeight: 25).contentShape(Rectangle())
    }.buttonStyle(.plain).help(label).accessibilityLabel(label)
}

#if os(iOS)
struct Sidebar: View {
    @Bindable var board: Board

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pins").font(.title2.bold())
                Spacer()
                icon("xmark", "Закрыть") { board.modal = nil }
            }.padding(.horizontal, 17).frame(height: 52)
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(SectionID.primary, id: \.self) { section in
                        row(section, section.label, Palette.accent)
                    }
                    Text("Мои проекты").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.top, 26).padding(.bottom, 9)
                    ForEach(board.data.projects) { project in
                        row(.project(project.id), project.title, Palette.projects[project.color])
                    }
                    Button { board.modal = .project } label: {
                        Label("Новый проект", systemImage: "plus")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }.buttonStyle(.plain).foregroundStyle(Palette.muted)
                }.padding(9)
            }
            HStack {
                icon("clock.arrow.circlepath", "Выполненные") { board.go(.archive) }
                Spacer()
                icon("trash", "Корзина") { board.go(.trash) }
                Spacer()
                icon("gearshape", "Настройки") { board.modal = .settings }
            }.foregroundStyle(Palette.muted).padding(22)
        }
        .font(.system(size: 16)).background(Palette.sidebar.ignoresSafeArea())
    }

    private func row(_ section: SectionID, _ title: String, _ color: Color) -> some View {
        let count = section == .habits ? board.data.habits.filter { !$0.checks.contains(board.today) }.count : board.items(section).count
        return Button { board.go(section) } label: {
            HStack(spacing: 12) {
                Image(systemName: section.icon).foregroundStyle(color).frame(width: 20)
                Text(title).lineLimit(1)
                Spacer()
                if count > 0 { Text("\(count)").font(.callout).foregroundStyle(Palette.muted) }
            }
            .padding(.horizontal, 11).frame(minHeight: 39)
            .background(board.section == section && !board.isSearching ? Palette.accent.opacity(0.16) : .clear,
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
#endif
