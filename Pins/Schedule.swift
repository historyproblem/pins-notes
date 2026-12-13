import Foundation

extension Day {
    func adding(_ offset: Int) -> Day {
        Day(Self.calendar.date(byAdding: .day, value: offset, to: date)!)
    }
    func distance(to other: Day) -> Int {
        Self.calendar.dateComponents([.day], from: date, to: other.date).day ?? 0
    }
    // Monday = 1 in every locale.
    var weekday: Int { (Self.calendar.component(.weekday, from: date) + 5) % 7 + 1 }
    var monday: Day { adding(1 - weekday) }
    var monthStart: Day { adding(1 - day) }
    var daysInMonth: Int { Self.calendar.range(of: .day, in: .month, for: date)!.count }
    func shiftedMonths(_ count: Int, preferredDay: Int? = nil) -> Day {
        let first = Day(Self.calendar.date(byAdding: .month, value: count, to: monthStart.date)!)
        return first.adding(min(preferredDay ?? day, first.daysInMonth) - 1)
    }
    func at(minutes: Int) -> Date {
        Self.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date) ?? date
    }
    var shortText: String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "ru_RU")))
    }
}

struct TaskTime: Codable, Equatable {
    var start: Int
    var end: Int?
    var reminder: Int?

    static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
    static func minutes(_ date: Date) -> Int {
        Day.calendar.component(.hour, from: date) * 60 + Day.calendar.component(.minute, from: date)
    }
    var text: String { Self.clock(start) + (end.map { "–" + Self.clock($0) } ?? "") }
}

struct Recurrence: Codable, Equatable {
    enum Frequency: String, CaseIterable, Identifiable, Codable {
        case after = "После выполнения"
        case daily = "Ежедневно"
        case weekly = "Еженедельно"
        case monthly = "Ежемесячно"
        case yearly = "Ежегодно"
        var id: Self { self }
        var unit: String {
            switch self {
            case .after, .daily: "дн."
            case .weekly: "нед."
            case .monthly: "мес."
            case .yearly: "г."
            }
        }
    }
    var frequency: Frequency = .weekly
    var interval = 1
    var weekdays: Set<Int> = []
    var anchor: Day
    var waitForCompletion = false
    var paused = false
    var until: Day?
    // Includes the current occurrence.
    var count: Int?

    var dependsOnCompletion: Bool { frequency == .after || waitForCompletion }

    func following(_ day: Day, completed: Day? = nil) -> Day? {
        guard !paused, (count ?? 2) > 1, (1...999).contains(interval) else { return nil }
        let next: Day
        switch frequency {
        case .after: next = (completed ?? day).adding(interval)
        case .daily: next = day.adding(interval)
        case .weekly:
            let days = weekdays.isEmpty ? [anchor.weekday] : weekdays.sorted()
            if let later = days.first(where: { $0 > day.weekday }) {
                next = day.monday.adding(later - 1)
            } else {
                next = day.monday.adding(7 * interval + (days.first ?? day.weekday) - 1)
            }
        case .monthly: next = day.shiftedMonths(interval, preferredDay: anchor.day)
        case .yearly: next = day.shiftedMonths(12 * interval, preferredDay: anchor.day)
        }
        guard next > (frequency == .after ? completed ?? day : day), until.map({ next <= $0 }) ?? true else { return nil }
        return next
    }

    func preview(from start: Day, limit: Int = 3) -> [Day] {
        guard !paused, until.map({ start <= $0 }) ?? true else { return [] }
        var dates: [Day] = []
        var day = start
        while dates.count < min(limit, count ?? limit) {
            dates.append(day)
            guard let next = following(day) else { break }
            day = next
        }
        return dates
    }
}

extension Entry {
    var reminderDate: Date? {
        guard !deleted, !done, let day, let time, let offset = time.reminder else { return nil }
        return day.at(minutes: time.start).addingTimeInterval(-Double(offset) * 60)
    }

    func nextOccurrence(now: Date, completed: Bool) -> Entry? {
        guard successor == nil, !deleted, let day, var rule = recurrence,
              completed || !rule.dependsOnCompletion,
              let next = rule.following(day, completed: completed ? Day(now) : nil),
              completed || next <= Day(now) else { return nil }
        var result = copyForNewTask()
        result.day = next
        result.deadline = deadline.map { next.adding(day.distance(to: $0)) }
        rule.count = rule.count.map { $0 - 1 }
        result.recurrence = rule
        result.createdAt = now
        result.modifiedAt = now
        return result
    }
}

extension Planner {
    // Keep the successor link on the old record even after reopening it.
    // Only the latest occurrence owns an active rule.
    mutating func advanceSeries(now: Date) {
        var additions: [Entry] = []
        for index in entries.indices where entries[index].recurrence != nil {
            var item = entries[index]
            var generated: [Entry] = []
            // Bound catch-up work for very old or imported planners.
            while generated.count < 366, let next = item.nextOccurrence(now: now, completed: item.done) {
                item.successor = next.id
                item.recurrence = nil
                if generated.isEmpty { entries[index] = item }
                else { generated[generated.count - 1] = item }
                generated.append(next)
                item = next
            }
            additions.append(contentsOf: generated.reversed())
        }
        if !additions.isEmpty { entries.insert(contentsOf: additions, at: 0) }
    }
}
