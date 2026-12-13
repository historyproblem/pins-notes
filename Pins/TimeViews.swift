import SwiftUI

struct ClockPanel: View {
    @Bindable var board: Board
    @State private var statistics = false
    @State private var setup = false
    private var clock: WorkClock { board.data.activeClock }
    private var stopwatch: Bool { clock.mode == .stopwatch }
    private var color: Color { stopwatch ? Palette.accent : clock.mode == .work ? Color(rgb: 0xE1646B) : .teal }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                if statistics || setup {
                    icon("chevron.left", "К таймеру") { statistics = false; setup = false }
                    Text(statistics ? "Статистика времени" : "Настройки Помодоро").font(.headline)
                } else {
                    Picker("Режим", selection: Binding(get: { stopwatch }, set: { value in
                        var next = clock
                        next.mode = value ? .stopwatch : .work
                        next.duration = nil
                        board.data.activeClock = next
                    })) {
                        Text("Помодоро").tag(false)
                        Text("Секундомер").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 250)
                        .disabled(board.timerRunning || clock.accumulated > 0)
                }
                Spacer()
                icon("xmark", "Закрыть таймер") { board.modal = nil }
            }
            if statistics { TimeReport(board: board) }
            else if setup { ScrollView { ClockSettings(board: board) } }
            else {
                Spacer()
                if let title = board.data.entries.first(where: { $0.id == clock.task })?.title {
                    Text(title).lineLimit(2).font(.headline)
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    dial(context.date)
                }
                if !stopwatch {
                    HStack {
                        ForEach(0..<board.data.settings.rounds, id: \.self) { index in
                            Circle().fill(index < clock.round ? color : Palette.divider).frame(width: 9, height: 9)
                        }
                    }
                    Text("\(board.data.settings.work) мин работы · \(board.data.settings.shortBreak) мин отдыха")
                        .font(.caption).foregroundStyle(Palette.muted)
                }
                Spacer()
                HStack(spacing: 16) {
                    icon("gearshape", "Параметры Помодоро") { setup = true }
                    icon("chart.bar", "Статистика времени") { statistics = true }
                    Spacer()
                    Button(board.timerRunning ? "Пауза" : clock.accumulated > 0 ? "Продолжить" : "Старт") {
                        let now = Date()
                        board.data.advanceClock(at: now)
                        var value = board.data.activeClock
                        value.toggle(at: now, settings: board.data.settings)
                        board.data.activeClock = value
                    }.padding(.horizontal, 14).frame(height: 32).background(color, in: RoundedRectangle(cornerRadius: 4))
                    icon("stop.fill", "Завершить и записать") { board.data.advanceClock(at: .now, finish: true) }
                        .disabled(!board.timerRunning && clock.accumulated == 0)
                    icon("arrow.counterclockwise", "Сбросить отсчёт") {
                        var next = clock
                        next.started = nil
                        next.accumulated = 0
                        next.duration = nil
                        board.data.activeClock = next
                    }
                }
            }
        }.buttonStyle(.plain).padding(20).background(Palette.canvas)
        #if os(macOS)
        .frame(width: statistics ? 720 : 402, height: statistics ? 600 : 490)
        #endif
    }

    private func dial(_ now: Date) -> some View {
        let elapsed = clock.elapsed(at: now)
        let length = clock.length(board.data.settings)
        let progress = stopwatch ? Double(elapsed % 60) / 60 : Double(elapsed) / Double(max(1, length))
        return ZStack {
            Circle().stroke(Palette.field, lineWidth: 9)
            Circle().trim(from: 0, to: min(1, stopwatch ? progress : 1 - min(1, progress)))
                .stroke(color, lineWidth: 9).rotationEffect(.degrees(-90))
            VStack(spacing: 7) {
                Text(clock.mode.rawValue).foregroundStyle(Palette.muted)
                Text(WorkClock.text(stopwatch ? elapsed : length - elapsed))
                    .font(.system(size: 44, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, 12)
            }
        }.frame(maxWidth: 225, maxHeight: 225).aspectRatio(1, contentMode: .fit)
    }
}

struct ClockSettings: View {
    @Bindable var board: Board
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Stepper("Работа · \(board.data.settings.work) мин", value: $board.data.settings.work, in: 1...120)
            Stepper("Перерыв · \(board.data.settings.shortBreak) мин", value: $board.data.settings.shortBreak, in: 1...60)
            Stepper("Большой перерыв · \(board.data.settings.longBreak) мин", value: $board.data.settings.longBreak, in: 1...90)
            Stepper("Циклов · \(board.data.settings.rounds)", value: $board.data.settings.rounds, in: 1...12)
            Toggle("Автоматически начинать следующий период", isOn: $board.data.settings.autoContinue)
            #if os(macOS)
            Toggle("Звук при смене периода", isOn: $board.data.settings.clockSound)
            #endif
            Text("Изменение длительности действует со следующего периода. Стоп записывает прошедшее время, сброс начинает отсчёт заново.")
                .foregroundStyle(Palette.muted).font(.caption).fixedSize(horizontal: false, vertical: true)
        }.padding(6)
    }
}

private struct TimeReport: View {
    let board: Board
    @State private var period = 2
    @State private var mode: WorkMode?
    @State private var project: UUID?
    @State private var from = Day(.now).adding(-6).date
    @State private var through = Date()
    private var range: ClosedRange<Day> {
        let day = board.today
        switch period {
        case 0: return day...day
        case 1: return day.adding(-1)...day.adding(-1)
        case 2: return day.adding(-6)...day
        case 3: return day.monday...day
        case 4: return day.monthStart...day
        case 5: return day.adding(-29)...day
        default: return Day(from)...max(Day(from), Day(through))
        }
    }
    private var rows: [WorkSession] {
        (board.data.sessions ?? []).filter {
            range.contains(Day($0.end)) && (mode == nil || mode == $0.mode) && (project == nil || project == $0.project)
        }
    }
    var body: some View {
        let history = rows
        let daily = Dictionary(grouping: history) { Day($0.end) }.mapValues { $0.map(\.seconds).reduce(0,+) }
        let peak = daily.values.max() ?? 1
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Период", selection: $period) {
                    ForEach(Array(["Сегодня","Вчера","7 дней","Неделя","Месяц","30 дней","Интервал"].enumerated()), id: \.offset) { i, name in
                        Text(name).tag(i)
                    }
                }
                if period == 6 {
                    DatePicker("С", selection: $from, displayedComponents: .date)
                    DatePicker("По", selection: $through, in: from..., displayedComponents: .date)
                }
                Picker("Режим", selection: $mode) {
                    Text("Все").tag(nil as WorkMode?)
                    ForEach(WorkMode.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }
                Picker("Проект", selection: $project) {
                    Text("Все").tag(nil as UUID?)
                    ForEach(board.data.projects) { Text($0.title).tag(Optional($0.id)) }
                }
                Divider()
                Text("Всего · " + WorkClock.text(history.map(\.seconds).reduce(0,+))).font(.title2)
                if history.isEmpty { Text("В этом периоде пока нет завершённых интервалов.").foregroundStyle(Palette.muted) }
                ForEach(daily.keys.sorted(), id: \.self) { day in
                    HStack {
                        Text(day.shortText).frame(width: 68, alignment: .leading)
                        ProgressView(value: Double(daily[day] ?? 0), total: Double(peak))
                        Text(WorkClock.text(daily[day] ?? 0)).monospacedDigit()
                    }
                }
                Divider()
                ForEach(history.reversed()) { session in
                    HStack {
                        Text(session.end, format: .dateTime.day().month().hour().minute())
                        Text(session.mode.rawValue)
                        if let name = board.project(session.project)?.title { Text(name).foregroundStyle(Palette.muted) }
                        Spacer()
                        Text(WorkClock.text(session.seconds)).monospacedDigit()
                    }.font(.caption)
                }
            }
        }
    }
}
