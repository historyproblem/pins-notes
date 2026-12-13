import SwiftUI

struct PanelView: View {
    @Bindable var board: Board
    let panel: Panel
    @State private var name = ""
    @State private var color = 0
    @State private var selectedDay = Date()
    @FocusState private var focus: Bool
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if panel == .menu {
                Sidebar(board: board)
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text(title).font(.title2.bold())
                        Spacer()
                        icon("xmark", "Закрыть") { board.modal = nil }
                    }
                    switch panel {
                    case .task:
                        if board.dictation {
                            Text("В поле названия включите системную диктовку через «Правка» → «Начать диктовку» или клавишу микрофона.")
                                .foregroundStyle(Palette.muted)
                        }
                        ScrollView {
                            Editor(entry: $board.draft, projects: board.data.projects)
                                .disabled(board.draft.deleted)
                        }
                        if !board.draft.deleted {
                            action("Сохранить", enabled: !board.draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                board.commit()
                            }
                        }
                    case .project, .habit:
                        TextField("Название", text: $name).textFieldStyle(.roundedBorder)
                            .focused($focus).onAppear { focus = true }
                            .onSubmit { create() }
                        if panel == .project {
                            HStack(spacing: 14) {
                                ForEach(Palette.projects.indices, id: \.self) { index in
                                    Button { color = index } label: {
                                        Circle().fill(Palette.projects[index]).frame(width: 27, height: 27)
                                            .overlay { if index == color { Image(systemName: "checkmark") } }
                                    }.buttonStyle(.plain).accessibilityLabel("Цвет \(index + 1)")
                                }
                            }
                        }
                        action("Создать", enabled: !trimmed.isEmpty) { create() }
                    case .calendar:
                        DatePicker("Выберите день", selection: $selectedDay, displayedComponents: .date)
                            .datePickerStyle(.graphical).labelsHidden().onAppear { selectedDay = board.date }
                        action("Открыть день") { board.date = selectedDay; board.go(.calendar) }
                    case .timer:
                        TimelineView(.periodic(from: .now, by: 1)) { clock in
                            let left = max(0, Int(ceil(board.timerEnd?.timeIntervalSince(clock.date) ?? 1500)))
                            Text(left == 0 ? "Перерыв" : String(format: "%02d:%02d", left / 60, left % 60))
                                .font(.system(size: 48, weight: .medium, design: .rounded))
                                .monospacedDigit().frame(maxWidth: .infinity)
                        }
                        Text("25 минут на одно дело. Таймер продолжит отсчёт, если закрыть панель.")
                            .foregroundStyle(Palette.muted)
                        action(board.timerEnd == nil ? "Начать" : "Сбросить") {
                            board.timerEnd = board.timerEnd == nil ? Date().addingTimeInterval(1500) : nil
                        }
                    case .notifications:
                        #if os(macOS)
                        Text("Задачи сохраняются только на этом Mac. Синхронизация с iPhone пока не подключена.")
                            .foregroundStyle(Palette.muted)
                        #endif
                        Text("На сегодня • \(board.items(.today).count)")
                        Text("Просрочено • \(board.overdue.count)")
                        let reminders = LocalReminder.upcoming(board.data.entries)
                        if !reminders.isEmpty {
                            Text("Ближайшие напоминания").font(.headline)
                            ForEach(reminders.prefix(4), id: \.id) { reminder in
                                HStack {
                                    Text(reminder.title).lineLimit(1)
                                    Spacer()
                                    Text(reminder.date, format: .dateTime.day().month().hour().minute())
                                        .foregroundStyle(Palette.muted)
                                }
                            }
                        }
                        if !board.overdue.isEmpty {
                            ScrollView {
                                ForEach(board.overdue) { item in
                                    Button(item.title) {
                                        board.go(.plans)
                                        board.open(item)
                                    }.buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .leading).padding(6)
                                }
                            }.frame(maxHeight: 180)
                        }
                        action("Открыть план на сегодня") { board.go(.today) }
                    case .settings:
                        Toggle("Показывать выполненные", isOn: $board.showDone)
                        Toggle("По алфавиту", isOn: $board.byTitle)
                        Text("Данные хранятся на этом устройстве. Сервер пока не подключён.")
                            .foregroundStyle(Palette.muted)
                    case .menu: EmptyView()
                    }
                }.padding(24)
            }
        }
        #if os(macOS)
        .frame(width: 410, height: panel == .task ? 495 : nil)
        #endif
        .foregroundStyle(.white)
    }

    private var title: String {
        switch panel {
        case .task: board.data.entries.contains(where: { $0.id == board.draft.id }) ? "Задача" : "Новая задача"
        case .project: "Новый проект"
        case .habit: "Новая привычка"
        case .timer: "Помодоро"
        case .settings: "Настройки списка"
        case .notifications: "Сводка"
        case .menu: "Разделы"
        case .calendar: "Календарь"
        }
    }

    private func action(_ title: String, enabled: Bool = true, perform: @escaping () -> Void) -> some View {
        HStack {
            Spacer()
            Button(title, action: perform).buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction).disabled(!enabled)
        }
    }

    private func create() {
        guard !trimmed.isEmpty, board.modal == panel else { return }
        if panel == .project {
            let project = Project(title: trimmed, color: color)
            board.data.projects.append(project)
            board.go(.project(project.id))
        } else {
            board.data.habits.append(Habit(title: trimmed))
            board.go(.habits)
        }
    }
}
