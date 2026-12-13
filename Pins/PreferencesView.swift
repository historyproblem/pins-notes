import SwiftUI

@Observable
final class Appearance {
    static let shared = Appearance()
    var accent = UserDefaults.standard.integer(forKey: "appearanceAccent") {
        didSet { UserDefaults.standard.set(accent, forKey: "appearanceAccent") }
    }
    var theme = UserDefaults.standard.integer(forKey: "appearanceTheme") {
        didSet { UserDefaults.standard.set(theme, forKey: "appearanceTheme") }
    }
    static let colors: [Color] = [Color(rgb: 0x4999E3), .teal, .indigo, .purple, .pink, .orange]
}

struct PreferencesView: View {
    @Bindable var board: Board
    @Bindable private var appearance = Appearance.shared
    @State private var page = 0
    @AppStorage("showTips") private var tips = true
    @AppStorage("trayVisible") private var tray = false
    @AppStorage("hideNoteShortcut") private var hideShortcut = false
    private var pages: [String] {
        #if os(macOS)
        ["Общие", "Темы и оформление", "Интерфейс", "Помодоро", "Быстрое добавление", "Строка меню", "Горячие клавиши"]
        #else
        ["Общие", "Темы и оформление", "Помодоро"]
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Настройки").font(.headline)
                Spacer()
                icon("xmark", "Закрыть настройки") { board.modal = nil }
            }.frame(height: 44).padding(.horizontal, 18)
            Divider()
            #if os(macOS)
            HStack(spacing: 0) {
                VStack(spacing: 2) {
                    ForEach(pages.indices, id: \.self) { index in
                        Button { page = index } label: {
                            Text(pages[index]).padding(.horizontal, 10)
                                .frame(maxWidth: .infinity, alignment: .leading).frame(height: 32)
                        }.buttonStyle(FlatButton(selected: index == page))
                    }
                    Spacer()
                }.padding(10).frame(width: 200).background(Palette.sidebar)
                Divider()
                contents
            }
            #else
            Picker("Раздел настроек", selection: $page) {
                ForEach(pages.indices, id: \.self) { Text(pages[$0]).tag($0) }
            }
            contents
            #endif
        }.background(Palette.canvas)
        #if os(macOS)
        .frame(width: 760, height: 506)
        #endif
    }
    private var contents: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(pages[page]).font(.title2)
                Divider()
                if page == 0 {
                    Toggle("Показывать выполненные задачи", isOn: $board.data.settings.completed)
                        .onChange(of: board.data.settings.completed) { _, value in board.showDone = value }
                    #if os(macOS)
                    Toggle("Открывать панель задачи", isOn: $board.data.settings.openDetail)
                        .onChange(of: board.data.settings.openDetail) { _, value in board.showDetail = value }
                    Toggle("Короткая панель инструментов", isOn: $board.data.settings.compactTools)
                        .onChange(of: board.data.settings.compactTools) { _, value in board.extended = !value }
                    Toggle("Счётчик сегодняшних дел в Dock", isOn: $board.data.settings.dockCount)
                    Toggle("Показывать подсказки", isOn: $tips)
                    Toggle("Скрыть подсказку ⇧Enter", isOn: $hideShortcut)
                    Stepper("Проверять проекты каждые \(board.data.settings.reviewDays) дн.",
                            value: $board.data.settings.reviewDays, in: 1...90)
                    #endif
                    Text("Данные хранятся локально на этом устройстве. Синхронизация пока не подключена.")
                        .font(.callout).foregroundStyle(Palette.muted)
                } else if page == 1 {
                    Picker("Тема", selection: $appearance.theme) {
                        Text("Ночная").tag(0)
                        Text("Графит").tag(1)
                        Text("Чёрная").tag(2)
                    }.pickerStyle(.segmented)
                    Text("Цвет акцента")
                    HStack {
                        ForEach(Appearance.colors.indices, id: \.self) { index in
                            Button { appearance.accent = index } label: {
                                Circle().fill(Appearance.colors[index]).frame(width: 28, height: 28)
                                    .overlay { if index == appearance.accent { Image(systemName: "checkmark") } }
                            }.buttonStyle(.plain).accessibilityLabel("Акцент \(index + 1)")
                        }
                    }
                    Label("Сегодня", systemImage: "star.fill").foregroundStyle(Palette.accent)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Palette.selected)
                } else if pages[page] == "Помодоро" { ClockSettings(board: board) }
                #if os(macOS)
                if page == 2 { ParameterSettings() }
                else if page == 4 {
                    Toggle("Верхний плюс всегда добавляет во «Входящие»", isOn: $board.data.settings.quickInbox)
                    Text("⌘N и кнопки внутри проекта сохраняют текущий раздел.").foregroundStyle(Palette.muted)
                } else if page == 5 {
                    Toggle("Показывать Pins в строке меню", isOn: $tray)
                    Text("В меню доступны сегодняшние задачи и переход к окну Pins.").foregroundStyle(Palette.muted)
                } else if page == 6 {
                    ForEach(["⌘N    Новая задача", "⇧⌘N    Новый проект", "⌘G    Новая заметка",
                             "⇧⌘G    Новый блокнот", "⌘F    Быстрый поиск", "⇧⌘F    Искать везде",
                             "⇧⌘T    Теги", "⌘,    Настройки", "⇧Enter    К заметке", "⌘Enter    Сохранить карточку"], id: \.self) {
                        Text($0)
                    }
                }
                #endif
            }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
    }
}

#if os(macOS)
private struct ParameterSettings: View {
    @AppStorage("alwaysVisibleTaskParameters") private var tasks = Parameter.defaults
    @AppStorage("noteParameters") private var notes = Parameter.noteDefaults
    @AppStorage("parameterOrder") private var order = ""
    @AppStorage("hasContentParameters") private var migrated = false
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Параметры").frame(maxWidth: .infinity, alignment: .leading)
                Text("Задача").frame(width: 66)
                Text("Заметка").frame(width: 66)
            }.foregroundStyle(Palette.muted)
            ForEach(Array(Parameter.ordered(order).enumerated()), id: \.element.id) { index, item in
                HStack {
                    Button { move(index, -1) } label: { Image(systemName: "chevron.up") }.disabled(index == 0)
                    Button { move(index, 1) } label: { Image(systemName: "chevron.down") }.disabled(index + 1 == Parameter.allCases.count)
                    Label(item.label, systemImage: item.symbol)
                    Spacer()
                    toggle(item, $tasks)
                    toggle(item, $notes).disabled(!item.supportsNote)
                }
            }
            Divider()
            Button("Вернуть исходный набор") { order = ""; tasks = Parameter.defaults; notes = Parameter.noteDefaults }
                .foregroundStyle(Palette.accent)
        }.buttonStyle(.plain).onAppear { migrated = true }
    }
    private func toggle(_ parameter: Parameter, _ bits: Binding<Int>) -> some View {
        Toggle(parameter.label, isOn: Binding(get: { bits.wrappedValue & parameter.rawValue != 0 },
                                              set: { enabled in
            if enabled { bits.wrappedValue |= parameter.rawValue }
            else { bits.wrappedValue &= ~parameter.rawValue }
        })).labelsHidden().frame(width: 66)
    }
    private func move(_ index: Int, _ step: Int) {
        var list = Parameter.ordered(order)
        list.swapAt(index, index + step)
        order = list.map { String($0.rawValue) }.joined(separator: ",")
    }
}

struct TrayMenu: View {
    var library: Library
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        let items = library.data.list(.today, today: Day(.now), selected: Day(.now))
        Text("Сегодня · \(items.count)")
        ForEach(items.prefix(10)) { item in Text(item.title) }
        Divider()
        Button("Открыть Pins") {
            if let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) {
                window.makeKeyAndOrderFront(nil)
            } else { openWindow(id: "planner") }
            NSApp.activate()
        }
    }
}
#endif
