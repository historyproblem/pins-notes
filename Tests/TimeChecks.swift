import Foundation

@main
struct TimeChecks {
    static func main() throws {
        var data = Planner()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func at(_ seconds: Int) -> Date { start.addingTimeInterval(TimeInterval(seconds)) }
        let task = UUID()
        var clock = WorkClock(mode: .stopwatch, task: task)
        clock.toggle(at: start, settings: data.settings)
        clock.toggle(at: at(65), settings: data.settings)
        precondition(clock.started == nil && clock.elapsed(at: at(120)) == 65)
        clock.toggle(at: at(180), settings: data.settings)
        data.activeClock = clock
        let encoded = try JSONEncoder().encode(data)
        data = try JSONDecoder().decode(Planner.self, from: encoded)
        precondition(data.activeClock.elapsed(at: at(190)) == 75)
        data.advanceClock(at: at(190), finish: true)
        data.advanceClock(at: at(191), finish: true)
        precondition(data.sessions?.count == 1 && data.sessions?.first?.seconds == 75)
        precondition(data.sessions?.first?.task == task && data.activeClock.started == nil)
        precondition(WorkClock.text(3665) == "01:01:05")
        data = Planner()
        data.settings = Preferences(work: 2, shortBreak: 1, longBreak: 3, rounds: 2, autoContinue: true)
        clock = WorkClock()
        clock.toggle(at: start, settings: data.settings)
        data.activeClock = clock
        data.advanceClock(at: at(119))
        precondition(data.sessions == nil)
        data.advanceClock(at: at(120))
        precondition(data.sessions?.count == 1 && data.activeClock.mode == .rest)
        data.advanceClock(at: at(305))
        precondition(data.sessions?.map(\.seconds) == [120, 60, 120])
        precondition(data.activeClock.mode == .longRest && data.activeClock.elapsed(at: at(305)) == 5)
        data.advanceClock(at: at(305))
        precondition(data.sessions?.count == 3)
        data.settings.autoContinue = false
        data.advanceClock(at: at(600))
        precondition(data.activeClock.mode == .work && data.activeClock.started == nil)
        precondition(data.sessions?.last?.end == at(480))
        var habit = Habit(title: "Чтение", details: "20 минут", color: 1)
        habit.toggle(Day(start))
        habit.toggle(Day(start).shiftedMonths(1))
        data.habits.append(habit)
        let restored = try JSONDecoder().decode(Planner.self, from: JSONEncoder().encode(data))
        precondition(restored.habits.first?.checks == habit.checks && restored.habits.first?.details == habit.details)
        precondition(restored.sessions == data.sessions && restored.settings == data.settings)
        print("Habits, stopwatch, cycles and statistics checks passed")
    }
}
