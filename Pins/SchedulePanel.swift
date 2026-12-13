import SwiftUI
import UserNotifications

#if os(macOS)
struct RepeatButton: View {
    let board: Board
    @Binding var entry: Entry

    var body: some View {
        TaskPopupButton {
            ParameterLabel(symbol: entry.recurrence?.paused == true ? "pause.circle" : "repeat",
                           title: entry.recurrence?.frequency.rawValue ?? "Повторять", active: entry.recurrence != nil)
        } popup: { shown in
            SchedulePanel(entry: $entry, option: .series, today: board.today) { shown.wrappedValue = false }
        }.help("Повторять")
    }
}
#endif

struct SchedulePanel: View {
    @Binding var entry: Entry
    let today: Day
    let dismiss: () -> Void
    @State private var mode: TaskOption
    @State private var selected: Date
    @State private var clock: TaskTime?
    @State private var rule: Recurrence
    @State private var repeating: Bool
    @State private var permission: UNAuthorizationStatus?
    @State private var error: String?
    @State private var addingCustomReminder = false

    init(entry: Binding<Entry>, option: TaskOption, today: Day, dismiss: @escaping () -> Void) {
        self._entry = entry
        self.today = today
        self.dismiss = dismiss
        let source = entry.wrappedValue
        let day = (option == .deadline ? source.deadline : source.day) ?? today
        _selected = State(initialValue: day.date)
        _clock = State(initialValue: source.time)
        _mode = State(initialValue: option)
        _rule = State(initialValue: source.recurrence ?? Recurrence(weekdays: [day.weekday], anchor: day))
        _repeating = State(initialValue: option == .series || source.recurrence != nil)
    }

    private var start: Day { Day(selected) }
    private var invalid: Bool {
        if mode == .deadline { return false }
        if let clock, let end = clock.end, end <= clock.start { return true }
        if repeating && rule.frequency == .weekly && rule.weekdays.isEmpty { return true }
        return repeating && (rule.until.map { $0 < firstDay } ?? false)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(mode == .series ? "Повторять задачу" : mode == .deadline ? "Крайний срок" : "Дата старта")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if mode == .series {
                    Button(rule.paused ? "Продолжить" : "Пауза") { rule.paused.toggle() }
                        .foregroundStyle(Palette.accent)
                }
            }.padding(.bottom, 10)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    if mode == .series { series } else { calendar }
                    if mode != .deadline {
                        times
                        if entry.successor == nil && !entry.isNote {
                            Button {
                                mode = mode == .series ? .start : .series
                                if mode == .series { repeating = true }
                            } label: {
                                Label(mode == .series ? "К календарю" : "Повторять", systemImage: mode == .series ? "calendar" : "repeat")
                            }.foregroundStyle(Palette.accent)
                        }
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(.orange) }
                }.padding(.vertical, 12).padding(.horizontal, 2)
            }
            #if os(macOS)
            .frame(maxHeight: mode == .deadline ? 305 : 388)
            #endif
            Divider()
            HStack(spacing: 8) {
                if mode == .series {
                    Button("Без повтора") { repeating = false; mode = .start }
                } else {
                    Button(mode == .deadline ? "Без срока" : "Без даты") {
                        if mode == .deadline { entry.deadline = nil }
                        else { entry.schedule(nil) }
                        dismiss()
                    }
                }
                Spacer()
                Button("Отмена", action: dismiss).padding(.horizontal, 9).frame(height: 28)
                    .background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
                Button("ОК", action: apply).frame(width: 48, height: 28)
                    .background(Palette.accent, in: RoundedRectangle(cornerRadius: 4))
                    .disabled(invalid).opacity(invalid ? 0.45 : 1)
            }.padding(.top, 10)
        }
        .font(.system(size: 13)).foregroundStyle(.white).buttonStyle(.plain)
        .padding(15)
        #if os(macOS)
        .frame(width: 334)
        #else
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents([.large])
        #endif
        .background(Palette.sidebar)
        .environment(\.locale, Locale(identifier: "ru_RU"))
        .onChange(of: selected) { old, new in
            if mode == .start && rule.weekdays == [Day(old).weekday] { rule.weekdays = [Day(new).weekday] }
        }
        .task { permission = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
        #if os(macOS)
        .onExitCommand(perform: dismiss)
        #endif
    }

    private var calendar: some View {
        VStack(spacing: 6) {
            DatePicker("Выберите день", selection: $selected, displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden()
            HStack(spacing: 12) {
                Button("Сегодня") { selected = today.date }
                Button("Завтра") { selected = today.adding(1).date }
                if mode == .start {
                    Button("Когда-нибудь") { entry.schedule(nil, deferred: true); dismiss() }
                }
            }.foregroundStyle(Palette.accent).padding(.vertical, 4)
            Divider()
        }.frame(maxWidth: .infinity)
    }

    private func bindingForTime(end: Bool) -> Binding<Date> {
        Binding(get: {
            start.at(minutes: end ? clock?.end ?? 600 : clock?.start ?? 540)
        }, set: { value in
            if end { clock?.end = TaskTime.minutes(value) }
            else { clock?.start = TaskTime.minutes(value) }
        })
    }

    @ViewBuilder private var times: some View {
        if let clock {
            HStack(spacing: 6) {
                DatePicker("Начало", selection: bindingForTime(end: false), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                if clock.end != nil {
                    Text("—")
                    DatePicker("Конец", selection: bindingForTime(end: true), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Button("Без конца") { self.clock?.end = nil }.foregroundStyle(Palette.muted)
                } else {
                    Button("+ Конец") { self.clock?.end = min(1439, clock.start + 60) }.foregroundStyle(Palette.accent)
                }
                Spacer()
                Button { self.clock = nil } label: { Image(systemName: "xmark").frame(width: 22, height: 22) }
                    .accessibilityLabel("Без времени")
            }
            if let end = clock.end, end <= clock.start {
                Text("Окончание должно быть позже начала в этот же день.").font(.caption).foregroundStyle(.orange)
            }
            HStack {
                Image(systemName: "bell").foregroundStyle(Palette.muted)
                Menu(reminderTitle(clock.reminder)) {
                    Button("Не напоминать") { self.clock?.reminder = nil; addingCustomReminder = false }
                    ForEach([0, 5, 10, 15, 30, 60, 120, 1440], id: \.self) { value in
                        Button(reminderTitle(value)) { self.clock?.reminder = value; addingCustomReminder = false }
                    }
                    Button("Свой интервал…") { self.clock?.reminder = 20; addingCustomReminder = true }
                }
            }
            if addingCustomReminder && clock.reminder != nil {
                Stepper("За \(clock.reminder ?? 0) мин.", value: Binding(
                    get: { self.clock?.reminder ?? 20 }, set: { self.clock?.reminder = $0 }), in: 1...10080)
            }
            if let offset = clock.reminder {
                if (repeating ? firstDay : start).at(minutes: clock.start).addingTimeInterval(-Double(offset) * 60) <= Date.now {
                    Text("Время напоминания уже прошло.").font(.caption).foregroundStyle(.orange)
                }
                if permission == .notDetermined {
                    Button("Разрешить локальные уведомления…") {
                        Task {
                            let center = UNUserNotificationCenter.current()
                            do {
                                _ = try await center.requestAuthorization(options: [.alert, .sound])
                                permission = await center.notificationSettings().authorizationStatus
                            } catch { self.error = error.localizedDescription }
                        }
                    }.foregroundStyle(Palette.accent)
                } else if permission == .denied {
                    Text("Уведомления для Pins отключены в настройках устройства.")
                        .foregroundStyle(.orange).font(.caption)
                }
            }
        } else {
            Button { clock = TaskTime(start: 9 * 60) } label: {
                Label("Добавить время", systemImage: "clock")
            }.foregroundStyle(Palette.accent)
        }
    }

    private func reminderTitle(_ minutes: Int?) -> String {
        guard let minutes else { return "Не напоминать" }
        if minutes == 0 { return "Во время" }
        if minutes == 1440 { return "За день" }
        return minutes % 60 == 0 ? "За \(minutes / 60) ч." : "За \(minutes) мин."
    }

    private var series: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Частота", selection: $rule.frequency) {
                ForEach(Recurrence.Frequency.allCases) { Text($0.rawValue).tag($0) }
            }
            Stepper("Интервал     \(rule.interval) \(rule.frequency.unit)", value: $rule.interval, in: 1...999)
            if rule.frequency == .weekly {
                HStack(spacing: 5) {
                    ForEach(1...7, id: \.self) { index in
                        let active = rule.weekdays.contains(index)
                        Button(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"][index - 1]) {
                            if active { rule.weekdays.remove(index) } else { rule.weekdays.insert(index) }
                        }.frame(maxWidth: .infinity, minHeight: 28)
                            .background(active ? Palette.selected : Palette.field, in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(active ? Palette.accent : Palette.muted)
                    }
                }
            }
            if rule.frequency != .after {
                Toggle("Создавать новую только после выполнения предыдущей", isOn: $rule.waitForCompletion)
                    .fixedSize(horizontal: false, vertical: true)
            }
            DatePicker("Начало повтора", selection: $selected, displayedComponents: .date)
            Picker("Окончание", selection: Binding(get: { rule.count != nil ? 1 : rule.until != nil ? 2 : 0 }, set: {
                rule.count = $0 == 1 ? 5 : nil
                rule.until = $0 == 2 ? start.adding(30) : nil
            })) {
                Text("Никогда").tag(0)
                Text("По количеству").tag(1)
                Text("В дату").tag(2)
            }
            if let count = rule.count {
                Stepper("Всего задач     \(count)", value: Binding(get: { rule.count ?? 1 }, set: { rule.count = $0 }), in: 1...999)
            }
            if rule.until != nil {
                DatePicker("Последний день", selection: Binding(get: { rule.until?.date ?? selected }, set: {
                    rule.until = Day($0)
                }), in: start.date..., displayedComponents: .date)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Что получилось").foregroundStyle(Palette.muted)
                if rule.weekdays.isEmpty && rule.frequency == .weekly {
                    Text("Выберите хотя бы один день недели.").foregroundStyle(.orange)
                } else if let until = rule.until, until < firstDay {
                    Text("Последний день раньше первого повтора.").foregroundStyle(.orange)
                }
                let preview = activeRule.preview(from: firstDay).map(\.shortText).joined(separator: "  ·  ")
                Text(rule.paused ? "Повтор на паузе" : preview.isEmpty ? "Нет дат в интервале" : preview)
                    .foregroundStyle(Palette.accent)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
            Divider()
        }
    }

    private var firstDay: Day {
        guard rule.frequency == .weekly, !rule.weekdays.isEmpty else { return start }
        return (0...6).map { start.adding($0) }.first { rule.weekdays.contains($0.weekday) } ?? start
    }

    private var activeRule: Recurrence {
        var result = rule
        if entry.day != start || entry.recurrence?.frequency != rule.frequency { result.anchor = firstDay }
        return result
    }

    private func apply() {
        if mode == .deadline { entry.deadline = start }
        else {
            var result = entry
            result.schedule(repeating ? firstDay : start)
            result.time = clock
            result.recurrence = repeating ? activeRule : nil
            entry = result
        }
        dismiss()
    }
}
