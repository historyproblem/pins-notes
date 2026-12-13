import Foundation

@main
struct PlannerChecks {
    static func main() throws {
        let today = Day(Date())
        let tomorrow = Day(Day.calendar.date(byAdding: .day, value: 1, to: today.date)!)
        let project = Project(title: "Поездка", color: 0)
        var model = Planner(projects: [project])
        var task = Entry(title: "Купить билеты", note: "С багажом")
        func rows(_ section: SectionID, query: String = "") -> [Entry] {
            model.list(section, today: today, selected: tomorrow, search: query)
        }
        model.save(task)
        precondition(rows(.inbox) == [task] && rows(.today).isEmpty)
        precondition(rows(.unassigned).isEmpty && rows(.someday).isEmpty)
        task.someday = true
        model.save(task)
        precondition(rows(.someday) == [task] && rows(.unassigned) == [task] && rows(.inbox).isEmpty)
        task.day = today
        model.save(task)
        precondition(rows(.someday).isEmpty && rows(.unassigned) == [task] && rows(.notes) == [task])
        task.project = project.id
        model.save(task)
        precondition(rows(.unassigned).isEmpty)
        precondition(model.entries.count == 1 && rows(.inbox).isEmpty)
        precondition(rows(.today) == [task] && rows(.project(project.id)) == [task])
        precondition(rows(.plans) == [task] && rows(.calendar).isEmpty)
        task.day = tomorrow
        model.save(task)
        precondition(rows(.calendar) == [task] && rows(.today).isEmpty)
        precondition(model.list(.today, today: tomorrow, selected: today) == [task])
        for query in ["БИЛЕТЫ", "багаж", "поездка"] {
            precondition(rows(.inbox, query: query) == [task])
        }
        task.done = true
        model.save(task)
        precondition(rows(.archive) == [task] && rows(.calendar).isEmpty)
        task.deleted = true
        model.save(task)
        precondition(rows(.archive).isEmpty && rows(.trash) == [task])
        precondition(rows(.inbox, query: "билеты").isEmpty)
        task.deleted = false
        model.save(task)
        precondition(rows(.archive) == [task] && rows(.trash).isEmpty)
        var habit = Habit(title: "Читать")
        habit.toggle(today)
        habit.toggle(tomorrow)
        habit.toggle(today)
        precondition(habit.checks == [tomorrow])
        model.habits.append(habit)
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try model.write(to: file)
        let restored = try Planner.load(from: file)
        precondition(restored.entries == [task] && restored.projects.first?.id == project.id)
        precondition(restored.habits.first?.checks == [tomorrow])
        try Data("broken".utf8).write(to: file)
        do {
            _ = try Planner.load(from: file)
            preconditionFailure("An unreadable planner must not silently become empty")
        } catch is DecodingError {}
        print("Planner checks passed")
    }
}
