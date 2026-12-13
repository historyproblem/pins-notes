import SwiftUI

@main
struct PinsApp: App {
    @State private var library = Library()
    @AppStorage("trayVisible") private var tray = false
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
            PlannerCommands(board: activeBoard)
        }
        #endif
        #if os(macOS)
        MenuBarExtra("Pins", systemImage: "checkmark.square", isInserted: $tray) {
            TrayMenu(library: library)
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
    static var canvas: Color { [Color(rgb: 0x080D20), Color(rgb: 0x1C1D20), .black][Appearance.shared.theme] }
    static var sidebar: Color { [Color(rgb: 0x0C1326), Color(rgb: 0x25262A), Color(rgb: 0x0F1012)][Appearance.shared.theme] }
    static var field: Color { [Color(rgb: 0x141C33), Color(rgb: 0x323338), Color(rgb: 0x191A1C)][Appearance.shared.theme] }
    static let selected = Color(rgb: 0x132748)
    static let action = Color(rgb: 0x111D35)
    static var accent: Color { Appearance.colors[Appearance.shared.accent] }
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

struct Home: View {
    @Bindable var board: Board
    @Environment(\.scenePhase) private var phase
    @FocusState private var searching: Bool
    @AppStorage("readNotices") private var readNotices = ""
    @AppStorage("muteReminders") private var muted = false
    @State private var reminderRefresh = 0

    private struct ReminderSync: Equatable {
        let reminders: [LocalReminder]
        let revision: Int
    }

    private var sheetPanel: Binding<Panel?> {
        #if os(macOS)
        // The task composer stays inside its parent window even when expanded.
        Binding(get: { board.modal == .task ? nil : board.modal },
                set: { if board.modal != .task { board.modal = $0 } })
        #else
        $board.modal
        #endif
    }

    var body: some View {
        Group {
            #if os(macOS)
            Desktop(board: board)
                .disabled(board.modal == .task)
                .accessibilityHidden(board.modal == .task)
                .overlay {
                    if board.modal == .task { TaskComposer(board: board) }
                }
                .ignoresSafeArea(.container, edges: .top)
            #else
            VStack(spacing: 0) {
                toolbar
                FocusStrip(board: board)
                Divider()
                Workspace(board: board)
            }
            #endif
        }
        .foregroundStyle(.white)
        .background(Palette.canvas.ignoresSafeArea())
        .disabled(board.library.blocked)
        .sheet(item: sheetPanel) { panel in
            PanelView(board: board, panel: panel)
                .presentationBackground(Palette.sidebar)
        }
        .alert("Хранилище Pins", isPresented: Binding(get: { board.library.issue != nil }, set: { if !$0 { board.library.issue = nil } })) {
            Button("Закрыть") { board.library.issue = nil }
        } message: { Text(board.library.issue ?? "") }
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .active {
                board.refreshDay()
                if board.timerRunning { board.data.advanceClock(at: .now) }
                reminderRefresh += 1
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            board.refreshDay()
            reminderRefresh += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            board.refreshDay()
            reminderRefresh += 1
        }
        .task(id: ReminderSync(reminders: muted ? [] : LocalReminder.upcoming(board.data.entries), revision: reminderRefresh)) {
            guard !board.library.blocked else { return }
            do {
                try await Task.sleep(for: .milliseconds(350))
                try await LocalReminders.shared.synchronize(muted ? [] : LocalReminder.upcoming(board.data.entries))
            } catch is CancellationError {
                return
            } catch {
                board.library.issue = "Не удалось обновить напоминания. " + error.localizedDescription
            }
        }
        .task(id: board.data.clock?.started) {
            guard board.timerRunning else { return }
            while !Task.isCancelled {
                let now = Date()
                let value = board.data.activeClock
                if value.mode == .stopwatch || value.started == nil { return }
                let left = value.length(board.data.settings) - value.elapsed(at: now)
                if left <= 0 {
                    board.data.advanceClock(at: now)
                    #if os(macOS)
                    if board.data.settings.clockSound { NSSound.beep() }
                    #endif
                    return
                }
                do { try await Task.sleep(for: .seconds(min(left, 15))) } catch { return }
            }
        }
        #if os(macOS)
        .onChange(of: board.data.settings.dockCount ? board.items(.today).count : 0, initial: true) { _, count in
            NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil
        }
        #endif
        .onDisappear { board.finishInline() }
        #if os(macOS)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            board.finishInline()
        }
        #endif
    }

    #if os(iOS)
    private var toolbar: some View {
        HStack(spacing: 2) {
            icon("sidebar.left", "Разделы") { board.modal = .menu }
            if board.section != .search {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                    TextField("Поиск", text: $board.query)
                        .textFieldStyle(.plain).focused($searching).onSubmit { searching = false; board.searchEverywhere() }
                        .foregroundStyle(.white)
                    if !board.query.isEmpty {
                        icon("xmark.circle.fill", "Очистить") { board.query = "" }
                    }
                }
                .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 34)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: 7))
            } else {
                Text("Поиск").lineLimit(1).foregroundStyle(.white)
                Spacer()
            }
            icon("plus", "Добавить") { board.quickAdd() }
            icon("calendar", "Выбрать день") { board.modal = .calendar }
            icon("timer", "Помодоро") { board.showTimer() }
                .overlay(alignment: .topTrailing) { if board.timerRunning { dot } }
            icon(muted ? "bell.slash" : "bell", "Уведомления") { board.modal = .notifications }
                .overlay(alignment: .topTrailing) { if !board.overdue.isEmpty && readNotices != board.noticeKey { dot } }
        }
        .font(.system(size: 16))
        .foregroundStyle(Palette.muted)
        .padding(.horizontal, 6)
        .frame(height: 52)
    }
    private var dot: some View { Circle().fill(.orange).frame(width: 6, height: 6) }
    #endif
}

func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: name)
            #if os(iOS)
            .frame(minWidth: 40, minHeight: 44)
            #else
            .frame(minWidth: 22, minHeight: 25)
            #endif
            .contentShape(Rectangle())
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
                    ForEach([SectionID.notes, .unassigned, .someday, .filters], id: \.self) { section in
                        row(section, section.label, Palette.muted)
                    }
                    Button { board.modal = .tags } label: { Label("Теги", systemImage: "tag") }.padding(8)
                    Button("Искать везде") { board.searchEverywhere() }.padding(8)
                    if board.data.projects.contains(where: { !$0.isBook }) {
                        Button("Проверка проектов") { board.startReview() }.padding(8)
                    }
                    Text("Мои проекты").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.top, 26).padding(.bottom, 9)
                    ForEach(board.data.projects.filter { board.focusProject == nil || board.focusProject == $0.id }) { project in
                        row(.project(project.id), project.title, Palette.projects[project.color])
                            .contextMenu { ProjectActions(board: board, project: project) }
                    }
                    Button { board.newProject(book: true) } label: {
                        Label("Новый блокнот", systemImage: "book.closed").frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }.buttonStyle(.plain).foregroundStyle(Palette.muted)
                    Button { board.newProject() } label: {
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
        let count = section == .habits ? board.data.habits.filter { !$0.checks.contains(board.today) }.count : board.items(section).filter { !$0.isNote }.count
        return Button { board.go(section) } label: {
            HStack(spacing: 12) {
                if case .project(let id) = section, let project = board.project(id) {
                    ProjectMark(project: project).frame(width: 20)
                } else { Image(systemName: section.icon).foregroundStyle(color).frame(width: 20) }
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
