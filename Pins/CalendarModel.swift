import Foundation

enum CalendarMode: String, CaseIterable, Identifiable {
    case day = "День", four = "4 дня", week = "Неделя", month = "Месяц"
    var id: Self { self }

    func shifted(_ date: Day, by step: Int, weekdaysOnly: Bool) -> Day {
        switch self {
        case .month: return date.shiftedMonths(step)
        case .week: return date.adding(7 * step)
        case .four, .day:
            var next = date
            for _ in 0..<(abs(step) * (self == .four ? 4 : 1)) {
                repeat { next = next.adding(step.signum()) } while weekdaysOnly && next.weekday > 5
            }
            return next
        }
    }

    func days(at date: Day, weekdaysOnly: Bool) -> [Day] {
        let start: Day
        let count: Int
        switch self {
        case .month:
            start = date.monthStart.monday
            count = 42
        case .week: start = date.monday; count = 7
        case .four: start = date; count = weekdaysOnly ? 6 : 4
        case .day: start = date; count = weekdaysOnly ? 3 : 1
        }
        let days = (0..<count).map { start.adding($0) }.filter { !weekdaysOnly || $0.weekday <= 5 }
        return Array(days.prefix(self == .four ? 4 : self == .day ? 1 : count))
    }
}

extension Day {
    var weekdayName: String {
        ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"][weekday - 1]
    }
    var monthTitle: String {
        let title = date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "ru_RU")))
        return title.prefix(1).uppercased() + title.dropFirst()
    }
}

extension Entry {
    var tags: Set<String> {
        Set((title + " " + allText).split(whereSeparator: \.isWhitespace)
            .filter { $0.hasPrefix("#") && $0.count > 1 }.map(String.init)).union(labels ?? [])
    }
}

struct CalendarFilter: Equatable {
    var project: UUID?
    var tag: String?
    var priority: Int?
    var done: Bool? = false
    var withNote = false

    func grouped(_ entries: [Entry]) -> [Day: [Entry]] {
        var groups: [Day: [Entry]] = [:]
        for item in entries {
            guard let day = item.day, !item.deleted,
                  project == nil || item.project == project,
                  tag == nil || tag.map(item.tags.contains) == true,
                  priority == nil || (item.priority ?? 0) == priority,
                  done == nil || done == item.done,
                  !withNote || item.hasNote else { continue }
            groups[day, default: []].append(item)
        }
        return groups.mapValues { $0.sorted { ($0.time?.start ?? -1) < ($1.time?.start ?? -1) } }
    }
}

// Allocate a lane for each overlapping appointment. Reset widths between groups.
struct Appointment: Identifiable {
    let entry: Entry
    let start: Int
    let end: Int
    let lane: Int
    var columns: Int
    var id: UUID { entry.id }

    static func layout(_ entries: [Entry]) -> [Appointment] {
        var result: [Appointment] = []
        var ends: [Int] = []
        var first = 0
        let timed = entries.compactMap { item in item.time.map { (item, $0) } }
        for (item, time) in timed.sorted(by: { $0.1.start < $1.1.start }) {
            let start = min(1420, time.start)
            if ends.allSatisfy({ $0 <= start }) {
                for index in first..<result.count { result[index].columns = ends.count }
                first = result.count
                ends = []
            }
            let lane = ends.firstIndex { $0 <= start } ?? ends.count
            let end = min(1440, max(start + 20, time.end ?? time.start + 60))
            if lane == ends.count { ends.append(end) } else { ends[lane] = end }
            result.append(Appointment(entry: item, start: start, end: end, lane: lane, columns: 1))
        }
        for index in first..<result.count { result[index].columns = ends.count }
        return result
    }
}
