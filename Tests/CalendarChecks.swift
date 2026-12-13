import Foundation

@main
struct CalendarChecks {
    static func main() {
        let sunday = Day(Day.calendar.date(from: DateComponents(year: 2026, month: 12, day: 13))!)
        let friday = sunday.adding(-2)
        let workdays = CalendarMode.four.days(at: friday, weekdaysOnly: true)
        precondition(workdays.map(\.day) == [11, 14, 15, 16])
        precondition(CalendarMode.day.days(at: sunday, weekdaysOnly: true) == [sunday.adding(1)])
        precondition(CalendarMode.four.shifted(friday, by: 1, weekdaysOnly: true).day == 17)
        precondition(CalendarMode.four.shifted(friday.adding(6), by: -1, weekdaysOnly: true) == friday)
        for month in -12...36 {
            let date = sunday.shiftedMonths(month)
            let days = CalendarMode.month.days(at: date, weekdaysOnly: false)
            precondition(days.first?.weekday == 1 && days.last?.weekday == 7)
            precondition(days.count == 42)
            precondition(days.filter { $0.month == date.month }.count == date.daysInMonth)
            let work = CalendarMode.month.days(at: date, weekdaysOnly: true)
            precondition(days.filter { $0.weekday < 6 } == work)
            for mode in CalendarMode.allCases {
                precondition(mode.days(at: date, weekdaysOnly: false).contains(date))
            }
        }
        let project = UUID()
        let task = Entry(title: "Письмо", project: project, day: sunday, priority: 3, time: TaskTime(start: 540, end: 600))
        var second = Entry(title: "Урок", day: sunday, time: TaskTime(start: 550, end: 555))
        second.blocks = [NoteBlock(.bullet)]
        second.blocks[0].text = "#дом"
        let third = Entry(title: "Чай", day: sunday, time: TaskTime(start: 570, end: 595))
        let last = Entry(title: "Ужин", day: sunday, time: TaskTime(start: 1438))
        let all = Entry(title: "Покупки", day: sunday)
        let entries = [third, second, task, all, last, Entry(title: "Готово", day: sunday, done: true),
                       Entry(title: "Без даты"), Entry(title: "Скрытая", day: sunday, deleted: true)]
        let values = CalendarFilter().grouped(entries)[sunday]!
        precondition(values == [all, task, second, third, last])
        let slots = Appointment.layout(values)
        precondition(slots.map(\.lane) == [0, 1, 1, 0] && slots.map(\.columns) == [2, 2, 2, 1])
        precondition(slots.last?.end == 1440)
        precondition(CalendarFilter(tag: "#дом", withNote: true).grouped(entries)[sunday] == [second])
        precondition(CalendarFilter(project: project, priority: 3).grouped(entries)[sunday] == [task])
        precondition(CalendarFilter(done: nil).grouped(entries)[sunday]?.count == 6)
        print("Calendar checks passed")
    }
}
