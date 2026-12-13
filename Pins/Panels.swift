import SwiftUI

struct PanelView: View {
    @Bindable var board: Board
    let panel: Panel
    @State private var selectedDay = Date()
    var body: some View {
        Group {
            if panel == .timer { ClockPanel(board: board) }
            else if panel == .notifications { NoticePanel(board: board) { board.modal = nil } }
            else if panel == .settings { PreferencesView(board: board) }
            else if panel == .tags { TagsPanel(board: board) }
            else if panel == .menu {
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
                            Editor(entry: $board.draft, projects: board.data.projects, board: board).id(board.draft.id)
                                .disabled(board.draft.deleted)
                        }.scrollDismissesKeyboard(.interactively)
                        if !board.draft.deleted {
                            action("Сохранить", enabled: !board.draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                                board.commit()
                            }
                        }
                    case .calendar:
                        DatePicker("Выберите день", selection: $selectedDay, displayedComponents: .date)
                            .datePickerStyle(.graphical).labelsHidden().onAppear { selectedDay = board.date }
                        action("Открыть день") { board.jump(to: Day(selectedDay)) }
                    case .settings, .tags, .menu, .timer, .notifications: EmptyView()
                    }
                }.padding(24)
            }
        }
        #if os(macOS)
        .frame(width: panel == .timer || panel == .settings ? nil : 410, height: panel == .task ? 495 : nil)
        #endif
        .foregroundStyle(.white)
    }

    private var title: String {
        switch panel {
        case .task: board.draft.isNote ? "Заметка" : "Задача"
        case .timer: "Помодоро"
        case .settings: "Настройки списка"
        case .notifications: "Сводка"
        case .tags: "Теги"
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

}
private struct NoticeSummary: View {
    let board: Board
    let close: () -> Void

    var body: some View {
        let reminders = LocalReminder.upcoming(board.data.entries)
        VStack(alignment: .leading, spacing: 12) {
            if !board.overdue.isEmpty {
                Text("Просрочено · \(board.overdue.count)").foregroundStyle(Palette.muted)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(board.overdue) { item in
                            Button {
                                close()
                                board.go(.plans)
                                board.open(item)
                            } label: {
                                HStack {
                                    Text(item.title).lineLimit(1)
                                    Spacer()
                                    Text(item.day?.shortText ?? "").foregroundStyle(.red)
                                }.frame(minHeight: 32).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(height: min(CGFloat(board.overdue.count) * 32, 160))
            }
            if !reminders.isEmpty {
                Text("Ближайшие напоминания").foregroundStyle(Palette.muted)
                ForEach(reminders.prefix(4), id: \.id) { reminder in
                    HStack {
                        Text(reminder.title).lineLimit(1)
                        Spacer()
                        Text(reminder.date, format: .dateTime.day().month().hour().minute())
                            .foregroundStyle(Palette.muted)
                    }
                }
            } else if board.overdue.isEmpty {
                Text("Нет просроченных задач и ближайших напоминаний.")
                    .foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct NoticePanel: View {
    let board: Board
    let close: () -> Void
    @AppStorage("readNotices") private var readNotices = ""
    @AppStorage("muteReminders") private var muted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Уведомления").font(.headline)
                Spacer()
                icon(muted ? "bell.slash" : "bell", muted ? "Включить напоминания" : "Приостановить напоминания") {
                    muted.toggle()
                }
                icon("xmark", "Закрыть", action: close)
            }
            if muted {
                Text("Напоминания Pins на этом устройстве приостановлены.")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            NoticeSummary(board: board, close: close)
            if !board.overdue.isEmpty {
                Button(readNotices == board.noticeKey ? "Все прочитаны" : "Отметить все как прочитанные") {
                    readNotices = board.noticeKey
                }.disabled(readNotices == board.noticeKey)
            }
            Divider()
            Button {
                close()
                board.go(.today)
            } label: {
                Label("Сегодня · \(board.items(.today).count)", systemImage: "star")
            }.buttonStyle(.plain).foregroundStyle(Palette.accent)
        }.padding(18).foregroundStyle(.white)
    }
}
