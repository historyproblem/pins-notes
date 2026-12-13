import SwiftUI

struct HabitTracker: View {
    @Bindable var board: Board
    @State private var offset = 0
    private var month: Day { board.today.monthStart.shiftedMonths(offset) }
    private var days: [Day] { (0..<month.daysInMonth).map(month.adding) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "target").foregroundStyle(Palette.accent)
                    Text(month.monthTitle).font(.system(size: 20, weight: .medium)).lineLimit(1).minimumScaleFactor(0.65)
                    Spacer(minLength: 0)
                    icon("chevron.left", "Предыдущий месяц") { offset -= 1 }
                    Button("Сегодня") { offset = 0 }.foregroundStyle(Palette.muted)
                    icon("chevron.right", "Следующий месяц") { offset += 1 }
                }.padding(.horizontal, 16).frame(height: 48)
                GeometryReader { area in
                    let labelWidth = min(200, max(108, area.size.width * 0.31))
                    let cell = max(31, (area.size.width - labelWidth) / CGFloat(days.count))
                    ScrollView(.vertical) {
                        HStack(alignment: .top, spacing: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Привычки").fontWeight(.medium).foregroundStyle(Palette.muted)
                                    .padding(.leading, 16).frame(height: 58)
                                ForEach(board.data.habits) { habit in
                                    Button { board.editingHabit = habit } label: {
                                        HStack(spacing: 6) {
                                            Circle().fill(Palette.projects[habit.color ?? 0]).frame(width: 8, height: 8)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(habit.title).lineLimit(1)
                                                let count = days.filter { habit.checks.contains($0) }.count
                                                Text("\(count) из \(days.count)").font(.caption).foregroundStyle(Palette.muted)
                                            }
                                            Spacer(minLength: 0)
                                        }.padding(.horizontal, 12).frame(height: 50).contentShape(Rectangle())
                                    }.help(habit.details ?? habit.title).overlay(alignment: .top) { Divider() }
                                }
                            }.frame(width: labelWidth, alignment: .leading)
                            ScrollViewReader { scroll in
                                ScrollView(.horizontal) {
                                    HStack(spacing: 0) {
                                        ForEach(days, id: \.self) { day in
                                            VStack(spacing: 0) {
                                                VStack(spacing: 4) {
                                                    Text(String(day.day)).fontWeight(.medium)
                                                    Text(day.weekdayName).font(.caption)
                                                }.foregroundStyle(day == board.today ? Palette.accent : Palette.muted)
                                                    .frame(height: 58)
                                                ForEach(board.data.habits) { habit in
                                                    let checked = habit.checks.contains(day)
                                                    Button {
                                                        if let index = board.data.habits.firstIndex(where: { $0.id == habit.id }) {
                                                            board.data.habits[index].toggle(day)
                                                        }
                                                    } label: {
                                                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                                            .font(.system(size: 17))
                                                            .foregroundStyle(checked ? Palette.projects[habit.color ?? 0] : Palette.muted.opacity(0.52))
                                                            .frame(width: cell, height: 50).contentShape(Rectangle())
                                                    }.accessibilityLabel(habit.title + ", " + day.text)
                                                        .accessibilityValue(checked ? "Выполнено" : "Нет отметки")
                                                        .overlay(alignment: .top) { Divider() }
                                                }
                                            }.frame(width: cell)
                                                .background(day == board.today ? Palette.selected : day.weekday > 5 ? Palette.field : .clear)
                                                .id(day)
                                        }
                                    }
                                }.onChange(of: month, initial: true) { _, _ in
                                    scroll.scrollTo(offset == 0 ? board.today : month, anchor: .center)
                                }
                            }
                        }
                    }
                }
                Button { board.editingHabit = Habit(title: "") } label: {
                    Label("Добавить привычку", systemImage: "plus").foregroundStyle(Palette.accent)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
            }
            #if os(macOS)
            if let habit = board.editingHabit {
                Divider()
                HabitEditor(board: board, habit: habit).frame(width: 300).id(habit.id)
            }
            #endif
        }.buttonStyle(.plain)
        #if os(iOS)
        .sheet(item: $board.editingHabit) { habit in
            HabitEditor(board: board, habit: habit).presentationDetents([.medium, .large])
        }
        #endif
    }
}

private struct HabitEditor: View {
    @Bindable var board: Board
    @State var habit: Habit
    @FocusState private var focused: Bool
    private var title: String { habit.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var existing: Int? { board.data.habits.firstIndex { $0.id == habit.id } }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(existing == nil ? "Новая привычка" : "Привычка").font(.headline)
            TextField("Название привычки", text: $habit.title).font(.title3).focused($focused)
            TextField("Описание", text: Binding(get: { habit.details ?? "" }, set: { habit.details = $0 }), axis: .vertical)
                .lineLimit(2...6)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6)) {
                ForEach(Palette.projects.indices, id: \.self) { index in
                    Button { habit.color = index } label: {
                        Circle().fill(Palette.projects[index]).frame(width: 24, height: 24)
                            .overlay { if (habit.color ?? 0) == index { Image(systemName: "checkmark") } }
                    }.accessibilityLabel("Цвет \(index + 1)")
                }
            }
            Spacer()
            HStack {
                Button("Отмена") { board.editingHabit = nil }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Сохранить") {
                    habit.title = title
                    if let index = existing {
                        habit.checks = board.data.habits[index].checks
                        board.data.habits[index] = habit
                    } else { board.data.habits.append(habit) }
                    board.editingHabit = nil
                }.keyboardShortcut(.defaultAction).disabled(title.isEmpty).foregroundStyle(Palette.accent)
            }
        }.textFieldStyle(.plain).buttonStyle(.plain).padding(18).background(Palette.sidebar)
            .task { await Task.yield(); focused = true }
    }
}
