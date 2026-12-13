import SwiftUI

#if os(iOS)
struct FlatButton: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).background(selected || configuration.isPressed ? Palette.selected : .clear)
    }
}

func tool(_ symbol: String, _ title: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol).frame(width: 32, height: 38)
            .foregroundStyle(selected ? Palette.accent : Palette.muted)
    }.buttonStyle(.plain).accessibilityLabel(title)
}
#endif

private extension View {
    @ViewBuilder func calendarMenu() -> some View {
        #if os(macOS)
        menuStyle(.button)
        #else
        self
        #endif
    }
}

struct CalendarWorkspace: View {
    @Bindable var board: Board
    var compact = false
    @State private var sideMode = CalendarMode.day
    @State private var weekdaysOnly = false
    @State private var filter = CalendarFilter()
    @State private var filtersVisible = false
    @State private var pickerVisible = false

    private var mode: CalendarMode { compact ? sideMode : board.calendarMode }
    private var date: Day { Day(board.date) }
    private var days: [Day] { mode.days(at: date, weekdaysOnly: weekdaysOnly) }
    private var period: String {
        switch mode {
        case .month: return date.monthTitle
        case .day: return days[0].text
        default:
            let last = days[days.count - 1]
            let firstYear = days[0].year == last.year ? "" : " \(days[0].year)"
            return days[0].shortText + firstYear + " – " + last.shortText + " \(last.year) г."
        }
    }
    private func select(_ day: Day, mode newMode: CalendarMode? = nil) {
        if !compact { board.clearSelection() }
        if let newMode {
            if compact { sideMode = newMode } else { board.calendarMode = newMode }
        }
        if day.weekday > 5 && (mode == .day || mode == .four) { weekdaysOnly = false }
        board.date = day.date
    }
    private func shift(_ step: Int) {
        let start = mode == .month || mode == .week ? date : days[0]
        select(mode.shifted(start, by: step, weekdaysOnly: weekdaysOnly))
    }

    var body: some View {
        let grouped = filter.grouped(board.data.entries)
        VStack(spacing: 0) {
            header
            GeometryReader { area in
                let separate = filtersVisible && area.size.width >= 620
                HStack(spacing: 0) {
                    if mode == .month {
                        month(days, grouped)
                    } else {
                        timeline(days, grouped)
                    }
                    if separate { Divider(); filters }
                }
                .overlay(alignment: .trailing) {
                    if filtersVisible && !separate {
                        filters.background(Palette.sidebar).shadow(radius: 8)
                    }
                }
            }
        }.font(.system(size: 13))
            .onChange(of: weekdaysOnly) { _, enabled in
                if enabled && date.weekday > 5 && (mode == .day || mode == .four) { select(days[0]) }
            }
            .onChange(of: board.calendarMode) { _, newMode in
                if !compact && newMode == .day && date.weekday > 5 { weekdaysOnly = false }
            }
            .onChange(of: board.date) { _, _ in
                if date.weekday > 5 && mode == .day { weekdaysOnly = false }
            }
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                if !compact {
                    Button {
                        #if os(iOS)
                        board.modal = .menu
                        #else
                        board.showSidebar.toggle()
                        #endif
                    } label: {
                        Image(systemName: "calendar").font(.system(size: 15)).frame(width: 28, height: 28)
                    }.buttonStyle(FlatButton()).help("Боковое меню")
                }
                periodMenu.fixedSize()
                Spacer(minLength: 6)
                controls(wide: !compact)
            }.frame(height: 44)
            VStack(spacing: 0) {
                HStack { periodMenu; Spacer() }
                HStack(spacing: 2) { controls(wide: false); Spacer(minLength: 0) }
            }.frame(height: 72)
        }.padding(.horizontal, 8)
    }

    private var periodMenu: some View {
        Menu {
            Toggle("Скрыть выходные", isOn: $weekdaysOnly)
            Button("Новая заметка") { board.composeNote(); board.draft.schedule(date) }
            Button("Новая задача") { board.compose(on: mode == .day ? days[0] : date) }
            if compact { Button("Открыть день") { board.jump(to: date) } }
        } label: {
            HStack {
                Text(period).font(.system(size: compact ? 15 : 20, weight: .medium)).lineLimit(1)
                Image(systemName: "ellipsis").foregroundStyle(Palette.muted)
            }.padding(.horizontal, 8).frame(height: 32)
        }.calendarMenu().buttonStyle(FlatButton()).menuIndicator(.hidden)
    }

    @ViewBuilder private func controls(wide: Bool) -> some View {
        Menu {
            ForEach(CalendarMode.allCases) { option in
                Button {
                    select(date, mode: option)
                } label: {
                    if option == mode { Label(option.rawValue, systemImage: "checkmark") }
                    else { Text(option.rawValue) }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(mode.rawValue).font(.system(size: wide ? 14 : 13))
                Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(Palette.muted)
            }.padding(.horizontal, wide ? 10 : 4).frame(height: 28)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
        }.calendarMenu().menuIndicator(.hidden).buttonStyle(FlatButton()).fixedSize()
        tool("calendar", "Дата в календаре") { pickerVisible.toggle() }
            .popover(isPresented: $pickerVisible) {
                DatePicker("Дата", selection: dateSelection, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().padding()
            }
        tool("chevron.left", "Предыдущий период") { shift(-1) }
        Button { select(board.today) } label: { Text("Сегодня").font(.system(size: wide ? 14 : 13)).padding(.horizontal, wide ? 12 : 3).frame(height: 28) }
            .buttonStyle(FlatButton()).fixedSize().foregroundStyle(date == board.today ? Palette.muted.opacity(0.65) : Palette.muted)
        tool("chevron.right", "Следующий период") { shift(1) }
        if compact {
            tool("xmark", "Закрыть планирование") { board.planning = false }
        } else {
            Button { filtersVisible.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal.decrease")
                    if wide { Text("Фильтр") }
                }.font(.system(size: 14)).frame(height: 28).padding(.horizontal, wide ? 14 : 6)
                    .foregroundStyle(filtersVisible || filter != CalendarFilter() ? Palette.accent : Palette.muted)
            }.buttonStyle(FlatButton()).accessibilityLabel("Фильтр календаря")
        }
    }

    private var dateSelection: Binding<Date> {
        Binding(get: { board.date }, set: { select(Day($0)); pickerVisible = false })
    }

    private var filters: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Text("Фильтр").font(.headline)
                    Spacer()
                    Button("Сбросить") { filter = CalendarFilter() }.buttonStyle(.plain).foregroundStyle(Palette.accent)
                    tool("xmark", "Закрыть фильтр") { filtersVisible = false }
                }
                DatePicker("Дата", selection: dateSelection, displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden().frame(maxWidth: .infinity)
                Divider()
                Picker("Проект", selection: $filter.project) {
                    Text("Все").tag(nil as UUID?)
                    ForEach(board.data.projects) { Text($0.title).tag(Optional($0.id)) }
                }
                let tags = Set(board.data.entries.filter { !$0.deleted }.flatMap(\.tags))
                Picker("Тег", selection: $filter.tag) {
                    Text("Все").tag(nil as String?)
                    ForEach(tags.sorted(), id: \.self) { Text($0).tag(Optional($0)) }
                }
                Picker("Приоритет", selection: $filter.priority) {
                    Text("Любой").tag(nil as Int?)
                    ForEach(0..<4, id: \.self) { level in
                        Text(["Без приоритета", "Низкий", "Средний", "Высокий"][level]).tag(Optional(level))
                    }
                }
                Picker("Статус", selection: $filter.done) {
                    Text("Все").tag(nil as Bool?)
                    Text("В работе").tag(Optional(false))
                    Text("Выполнены").tag(Optional(true))
                }
                Toggle("Только с заметками", isOn: $filter.withNote)
            }.padding(14)
        }.frame(width: 254)
    }

    private func month(_ days: [Day], _ grouped: [Day: [Entry]]) -> some View {
        let columns = weekdaysOnly ? 5 : 7
        let weeks = days.count / columns
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(columns), id: \.self) { day in
                    Text(day.weekdayName).font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 7)
                }
            }.frame(height: 26)
            GeometryReader { area in
                let height = area.size.height / CGFloat(weeks)
                let limit = max(1, Int((height - 28) / 21))
                VStack(spacing: 0) {
                    ForEach(0..<weeks, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(0..<columns, id: \.self) { column in
                                let day = days[week * columns + column]
                                monthCell(day, items: grouped[day] ?? [], limit: limit)
                                    .frame(width: area.size.width / CGFloat(columns), height: height)
                            }
                        }
                    }
                }
            }
        }
    }

    private func monthCell(_ day: Day, items: [Entry], limit: Int) -> some View {
        let shown = items.count > limit ? limit - 1 : items.count
        let current = day == board.today
        return VStack(alignment: .leading, spacing: 1) {
            Button { select(day, mode: .day) } label: {
                Text(day.day == 1 && !current && !compact ? day.shortText.replacingOccurrences(of: ".", with: "") : String(day.day))
                    .font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 5).frame(minWidth: 24, minHeight: 24)
                    .background(current ? Palette.accent : .clear, in: Circle())
                    .foregroundStyle(current || (day.month == date.month && day > board.today) ? .white : .white.opacity(0.3))
            }.buttonStyle(.plain).accessibilityLabel(day.text).frame(maxWidth: .infinity, alignment: .trailing)
            ForEach(items.prefix(shown)) { item in event(item) }
            if items.count > shown {
                Button("Ещё \(items.count - shown)") { select(day, mode: .day) }
                    .buttonStyle(.plain).font(.caption).foregroundStyle(Palette.accent)
            }
        }.padding(2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                Rectangle().fill(current ? Palette.action.opacity(0.65) : day == date ? Palette.selected.opacity(0.55) : day.weekday > 5 ? Palette.field : .clear)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { board.compose(on: day) }
                    .onTapGesture { select(day) }
                    .contextMenu { Button("Новая задача") { board.compose(on: day) } }
            }
            .overlay { Rectangle().strokeBorder(Palette.divider, lineWidth: 0.5).allowsHitTesting(false) }
    }

    private func event(_ entry: Entry, height: CGFloat = 20) -> some View {
        let color = board.project(entry.project).map { Palette.projects[$0.color] } ?? Color(rgb: 0x708995)
        let fullTitle = (entry.time.map { $0.text + " " } ?? "") + entry.title
        #if os(iOS)
        let narrow = mode == .month || mode == .week || mode == .four
        #else
        let narrow = false
        #endif
        let title = narrow && height <= 32 ? entry.time.map { TaskTime.clock($0.start) } ?? entry.title : fullTitle
        return Button { board.open(entry) } label: {
            Text(title)
                .font(.system(size: narrow ? 11 : 12)).strikethrough(entry.done).lineLimit(height > 32 ? 3 : 1)
                .minimumScaleFactor(narrow && entry.time != nil && height <= 32 ? 0.75 : 1)
                .padding(.leading, narrow ? 5 : 8).padding(.trailing, narrow ? 2 : 8).padding(.top, 2)
                .frame(maxWidth: .infinity, alignment: .leading).frame(height: height, alignment: .topLeading)
                .background(color.opacity(board.selected == entry.id ? 0.68 : 0.46))
                .overlay(alignment: .leading) { color.frame(width: 3) }.clipShape(RoundedRectangle(cornerRadius: 4))
        }.buttonStyle(.plain).accessibilityLabel(fullTitle).help(entry.title).contextMenu {
            #if os(macOS)
            TaskActions(board: board, item: entry)
            #else
            Button("Открыть") { board.open(entry) }
            Button("Создать копию") { board.copyTask(entry) }
            #endif
        }
    }

    private func timeline(_ days: [Day], _ grouped: [Day: [Entry]]) -> some View {
        let allDay = grouped.mapValues { $0.filter { $0.time == nil } }
        let first = days.flatMap { grouped[$0] ?? [] }.compactMap { $0.time?.start }.min()
        let startHour = first.map { $0 / 60 - 1 } ?? (TaskTime.minutes(.now) / 60 - 4)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.clear.frame(width: 48)
                ForEach(days, id: \.self) { day in
                    Button { select(day, mode: .day) } label: {
                        Text("\(day.weekdayName) \(day.day)").font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.65)
                            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 26)
                            .foregroundStyle(day == board.today ? Palette.accent : day < board.today ? .white.opacity(0.3) : .white)
                    }.buttonStyle(FlatButton())
                }
            }
            HStack(spacing: 0) {
                Text("Весь\nдень").font(.system(size: 12)).foregroundStyle(Palette.muted).frame(width: 48)
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(days, id: \.self) { day in
                            VStack(spacing: 1) {
                                ForEach(allDay[day] ?? []) { item in event(item) }
                            }.padding(2).frame(maxWidth: .infinity, minHeight: 106, alignment: .topLeading)
                                .background {
                                    Rectangle().fill(day.weekday > 5 ? Palette.field.opacity(0.45) : .clear)
                                        .contentShape(Rectangle())
                                        .onTapGesture(count: 2) { board.compose(on: day) }
                                        .contextMenu {
                                            Button("Новая задача на весь день") { board.compose(on: day) }
                                        }
                                }
                                .overlay(alignment: .leading) { Divider() }
                        }
                    }
                }.overlay(alignment: .top) { Divider() }
            }.frame(height: 106)
            Divider()
            ScrollViewReader { reader in
                ScrollView {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(TaskTime.clock(hour * 60)).font(.system(size: 12)).foregroundStyle(Palette.muted)
                                    .frame(width: 48, height: 60, alignment: .top).offset(y: hour == 0 ? 0 : -7).id(hour)
                            }
                        }
                        ForEach(days, id: \.self) { day in
                            column(day, items: grouped[day] ?? [])
                        }
                    }
                }.onChange(of: days, initial: true) { _, _ in
                    reader.scrollTo(max(0, startHour), anchor: .top)
                }
            }
        }.padding(.trailing, compact ? 2 : 12)
    }

    private func column(_ day: Day, items: [Entry]) -> some View {
        GeometryReader { area in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { hour in
                        Rectangle().fill(day.weekday > 5 ? Palette.field.opacity(0.45) : .clear)
                            .frame(height: 60).overlay(alignment: .top) { Divider() }
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2, coordinateSpace: .local) { point in
                                board.compose(on: day, minutes: hour * 60 + (point.y >= 30 ? 30 : 0))
                            }
                            .onTapGesture { if !compact { board.clearSelection() } }
                            .contextMenu {
                                Button("Новая задача на " + TaskTime.clock(hour * 60)) {
                                    board.compose(on: day, minutes: hour * 60)
                                }
                            }
                    }
                }.overlay(alignment: .leading) { Divider() }
                ForEach(Appointment.layout(items)) { appointment in
                    let width = area.size.width / CGFloat(appointment.columns)
                    event(appointment.entry, height: CGFloat(appointment.end - appointment.start))
                        .frame(width: max(1, width - 2))
                        .offset(x: CGFloat(appointment.lane) * width + 1, y: CGFloat(appointment.start))
                }
                if day == board.today {
                    TimelineView(.everyMinute) { context in
                        Color.red.frame(height: 1).offset(y: CGFloat(TaskTime.minutes(context.date)))
                    }.allowsHitTesting(false)
                }
            }
        }.frame(height: 1440)
    }
}
