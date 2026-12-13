import Foundation

@main
struct ScheduleChecks {
    static func main() throws {
        func day(_ year: Int, _ month: Int, _ date: Int) -> Day {
            Day(Day.calendar.date(from: DateComponents(year: year, month: month, day: date, hour: 12))!)
        }
        let jan = day(2028, 1, 31), feb = day(2028, 2, 29), march = day(2028, 3, 31)
        precondition(jan.weekday == 1 && jan.monday == jan)
        var monthly = Recurrence(frequency: .monthly, anchor: jan)
        precondition(monthly.preview(from: jan) == [jan, feb, march])
        monthly.count = 2
        precondition(monthly.preview(from: jan) == [jan, feb])
        let yearly = Recurrence(frequency: .yearly, anchor: feb)
        precondition(yearly.preview(from: feb, limit: 5).last == day(2032, 2, 29))
        var weekly = Recurrence(interval: 2, weekdays: [1, 3, 5], anchor: jan)
        precondition(weekly.preview(from: jan, limit: 4) == [jan, jan.adding(2), jan.adding(4), jan.adding(14)])
        weekly.until = jan.adding(2)
        precondition(weekly.preview(from: jan) == [jan, jan.adding(2)])
        weekly.paused = true
        precondition(weekly.preview(from: jan).isEmpty)

        var item = Entry(title: "Звонок", day: jan, deadline: jan.adding(2))
        item.time = TaskTime(start: 15, end: 45, reminder: 30)
        precondition(item.reminderDate == jan.adding(-1).at(minutes: 1425))
        var early = Entry(title: "Сборы", day: jan, time: TaskTime(start: 0, reminder: 45))
        let evening = jan.adding(-1).at(minutes: 1380)
        let pending = LocalReminder.upcoming([item, early], now: evening)
        precondition(pending.map(\.title) == ["Сборы", "Звонок"])
        early.done = true
        precondition(LocalReminder.upcoming([early], now: evening).isEmpty)
        precondition(LocalReminder.upcoming([item], now: jan.date).isEmpty)
        item.schedule(jan.adding(1))
        precondition(item.deadline == jan.adding(2))
        item.schedule(jan)
        item.recurrence = monthly
        item.blocks = [NoteBlock(.heading), NoteBlock(.table)]
        item.blocks[0].text = "Логистика"
        item.blocks[1].cells?[0][1] = "Терминал"
        let first = item.addCheck()
        item.checks[0].title = "Паспорт"
        let second = item.addCheck(after: first)
        item.checks[1].title = "Посадочный"
        item.checks[1].done = true
        item.moveCheck(second, to: first)
        precondition(item.checks.map(\.id) == [second, first] && item.completedChecks == 1)
        var planner = Planner()
        planner.save(item, now: jan.date)
        let child = Entry(title: "Время вылета", parent: item.id)
        planner.save(child, now: jan.date)
        precondition(planner.children(of: item.id).map(\.id) == [child.id])
        precondition(planner.parent(of: child)?.id == item.id)
        for query in ["ПАСПОРТ", "логистика", "терминал"] {
            precondition(planner.list(.today, today: jan, selected: jan, search: query).map(\.id) == [item.id])
        }
        item.done = true
        planner.save(item, now: jan.date)
        let next = planner.entries[0]
        precondition(next.id != item.id && next.day == feb && next.deadline == feb.adding(2))
        precondition(next.completedChecks == 0 && next.checks.count == 2 && next.time == item.time)
        precondition(next.recurrence?.count == 1 && next.blocks[0].text == "Логистика")
        item.done = false
        planner.save(item, now: jan.date)
        item.done = true
        planner.save(item, now: jan.date)
        precondition(planner.entries.count == 3)
        var last = next
        last.done = true
        planner.save(last, now: feb.date)
        precondition(planner.entries.count == 3 && last.reminderDate == nil)

        var scheduled = Planner()
        var task = Entry(title: "Неделя", day: jan)
        task.recurrence = Recurrence(frequency: .daily, anchor: jan, until: jan.adding(3))
        scheduled.save(task, now: jan.date)
        scheduled.advanceSeries(now: jan.adding(5).date)
        scheduled.advanceSeries(now: jan.adding(5).date)
        precondition(scheduled.entries.count == 4 && Set(scheduled.entries.map(\.day)).count == 4)
        precondition(scheduled.entries.allSatisfy { !$0.done })

        var delayed = Planner()
        task.recurrence = Recurrence(frequency: .after, interval: 2, anchor: jan)
        delayed.save(task, now: jan.date)
        delayed.advanceSeries(now: march.date)
        precondition(delayed.entries.count == 1)
        task.done = true
        delayed.save(task, now: march.date)
        precondition(delayed.entries.count == 2 && delayed.entries.first?.day == march.adding(2))
        var moved = next
        moved.moveToInbox()
        precondition(moved.day == nil && moved.time == nil && moved.recurrence == nil && moved.deadline == next.deadline)
        let data = try JSONEncoder().encode(planner)
        let reopened = try JSONDecoder().decode(Planner.self, from: data)
        precondition(reopened.entries == planner.entries && reopened.children(of: item.id).count == 1)
        print("Schedule and content checks passed")
    }
}
