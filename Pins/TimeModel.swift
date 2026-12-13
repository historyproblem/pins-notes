import Foundation

struct Preferences: Codable, Equatable {
    var work = 25
    var shortBreak = 5
    var longBreak = 15
    var rounds = 4
    var autoContinue = false
    var reviewDays = 7
    var quickInbox = false
    var dockCount = false
    var compactTools = false
    var openDetail = true
    var completed = false
    var clockSound = false
}

enum WorkMode: String, CaseIterable, Codable {
    case work = "Помодоро", rest = "Перерыв", longRest = "Большой перерыв", stopwatch = "Секундомер"
}

struct WorkSession: Codable, Identifiable, Equatable {
    var id = UUID()
    var end: Date
    var seconds: Int
    var mode: WorkMode
    var project: UUID?
    var task: UUID?
}

struct WorkClock: Codable, Equatable {
    var mode: WorkMode = .work
    var round = 0
    var started: Date?
    var accumulated = 0
    var duration: Int?
    var task: UUID?
    var project: UUID?

    func elapsed(at now: Date) -> Int {
        accumulated + max(0, Int(now.timeIntervalSince(started ?? now)))
    }
    func length(_ settings: Preferences) -> Int {
        if let duration { return duration }
        switch mode {
        case .work: return settings.work * 60
        case .rest: return settings.shortBreak * 60
        case .longRest: return settings.longBreak * 60
        case .stopwatch: return 0
        }
    }
    mutating func toggle(at now: Date, settings: Preferences) {
        if started == nil {
            started = now
            duration = length(settings)
        } else {
            accumulated = elapsed(at: now)
            started = nil
        }
    }
    static func text(_ seconds: Int) -> String {
        let value = max(0, seconds)
        let hours = value >= 3600 ? String(format: "%02d:", value / 3600) : ""
        return hours + String(format: "%02d:%02d", value / 60 % 60, value % 60)
    }
}

extension Planner {
    var activeClock: WorkClock {
        get { clock ?? WorkClock() }
        set { clock = newValue }
    }
    // Advance from absolute boundaries so sleeping or a closed window does not stretch a session.
    mutating func advanceClock(at now: Date, finish: Bool = false) {
        var current = activeClock
        var history: [WorkSession] = []
        repeat {
            let elapsed = current.elapsed(at: now)
            let target = current.length(settings)
            let due = current.mode != .stopwatch && current.started != nil && elapsed >= target
            guard (finish || due), elapsed > 0 else { break }
            let end = due ? now.addingTimeInterval(Double(target - elapsed)) : now
            history.append(WorkSession(end: end, seconds: due ? target : elapsed, mode: current.mode,
                                       project: current.project, task: current.task))
            if current.mode == .work {
                current.round = (current.round + 1) % max(1, settings.rounds)
                current.mode = current.round == 0 ? .longRest : .rest
            } else if current.mode != .stopwatch { current.mode = .work }
            current.accumulated = 0
            current.duration = nil
            current.started = due && settings.autoContinue && !finish ? end : nil
            if current.started != nil { current.duration = current.length(settings) }
        } while current.started != nil && history.count < 500
        if !history.isEmpty {
            sessions = (sessions ?? []) + history
            activeClock = current
        }
    }
}
