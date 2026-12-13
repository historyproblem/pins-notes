import Foundation

enum SectionID: Hashable {
    case inbox, today, plans, calendar, habits, project(UUID), unassigned, someday, archive, trash, notes, search, filters, tag(String)

    static let primary: [SectionID] = [.inbox, .today, .plans, .calendar, .habits]

    var label: String {
        switch self {
        case .inbox: "Входящие"
        case .today: "Сегодня"
        case .plans: "Планы"
        case .calendar: "Календарь"
        case .habits: "Привычки"
        case .project: "Проект"
        case .unassigned: "Без проекта"
        case .someday: "Когда-нибудь"
        case .search: "Поиск"
        case .filters: "Фильтр"
        case .tag(let name): name
        case .notes: "Заметки"
        case .archive: "Архив"
        case .trash: "Корзина"
        }
    }

    var icon: String {
        switch self {
        case .inbox: "tray"
        case .today: "star"
        case .plans: "calendar"
        case .calendar: "calendar.day.timeline.left"
        case .habits: "target"
        case .project: "circle"
        case .unassigned: "shuffle"
        case .someday: "rainbow"
        case .search: "magnifyingglass"
        case .filters: "line.3.horizontal.decrease"
        case .tag: "tag"
        case .notes: "book"
        case .archive: "clock.arrow.circlepath"
        case .trash: "trash"
        }
    }
}

// Floating calendar dates stay on the chosen day when the device changes time zone.
struct Day: Codable, Hashable, Comparable {
    let year: Int
    let month: Int
    let day: Int
    static var calendar: Calendar { Calendar(identifier: .gregorian) }

    init(_ date: Date) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }

    var date: Date {
        Self.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    var text: String {
        date.formatted(.dateTime.weekday().day().month(.abbreviated).year().locale(Locale(identifier: "ru_RU")))
    }
}

struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var note = ""
    var project: UUID?
    var day: Day?
    var done = false
    var deleted = false
    // Older files only have a date. A missing flag means normal scheduling.
    var someday: Bool?
    var createdAt: Date?
    var modifiedAt: Date?
    var priority: Int?
    var deadline: Day?
    var pinned: Bool?
    var noteBlocks: [NoteBlock]?
    var checklist: [CheckItem]?
    var parent: UUID?
    var time: TaskTime?
    var recurrence: Recurrence?
    var successor: UUID?
    var standalone: Bool?
    var lane: UUID?
    var labels: Set<String>?
    var isNote: Bool { standalone == true }
    var kindTitle: String { isNote ? "Новая заметка" : "Новая задача" }

    mutating func cyclePriority() {
        switch priority {
        case 3: priority = 2
        case 2: priority = 1
        case 1: priority = nil
        default: priority = 3
        }
    }

    mutating func moveToInbox() {
        project = nil
        schedule(nil)
    }

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    mutating func schedule(_ date: Day?, deferred: Bool = false) {
        if date == nil {
            time = nil
            recurrence = nil
        } else if let date, var rule = recurrence, day != date {
            rule.anchor = date
            if rule.frequency == .weekly && rule.weekdays.count <= 1 { rule.weekdays = [date.weekday] }
            recurrence = rule
        }
        day = date
        someday = date == nil && deferred ? true : nil
    }

    var deferred: Bool { day == nil && someday == true }
}

struct Project: Identifiable, Codable {
    var id = UUID()
    var title: String
    var color: Int
    var details: String?
    var emoji: String?
    var notebook: Bool?
    var lanes: [ProjectLane]?
    var boardMode: Bool?
    var sort: ListOrder?
    var reverse: Bool?
    var reviewed: Day?
    var parent: UUID?
    var isBook: Bool { notebook == true }
}

struct Habit: Identifiable, Codable {
    var id = UUID()
    var title: String
    var checks = Set<Day>()
    var details: String?
    var color: Int?

    mutating func toggle(_ day: Day) {
        if !checks.insert(day).inserted { checks.remove(day) }
    }
}

struct Planner: Codable {
    var entries: [Entry] = []
    var projects: [Project] = []
    var habits: [Habit] = []
    var knownTags: Set<String>?
    var completionDates: [UUID: Day]?
    var clock: WorkClock?
    var sessions: [WorkSession]?
    var preferences: Preferences?
    var settings: Preferences {
        get { preferences ?? Preferences() }
        set { preferences = newValue }
    }

    func list(_ section: SectionID, today: Day, selected: Day, search: String = "", showDone: Bool = false) -> [Entry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.filter { item in
            if !query.isEmpty || section == .search {
                let project = projects.first { $0.id == item.project }?.title ?? ""
                let names = [item.title, item.allText, project] + Array(item.labels ?? [])
                return !item.deleted && (query.isEmpty || names.contains { $0.localizedStandardContains(query) })
            }
            if section == .trash { return item.deleted }
            if item.deleted { return false }
            if case .tag(let name) = section { return item.tags.contains(name) }
            if section == .filters { return true }
            if item.isNote {
                switch section {
                case .notes: return true
                case .someday: return item.deferred
                case .project(let id): return item.project == id
                case .calendar: return item.day == selected
                default: return false
                }
            }
            if section == .archive { return item.done }
            if item.done && !showDone { return false }
            switch section {
            case .inbox: return item.project == nil && item.day == nil && !item.deferred
            case .unassigned: return item.project == nil && (item.day != nil || item.deferred)
            case .someday: return item.deferred
            case .notes: return item.hasNote
            case .today: return item.day == today
            case .plans: return item.day != nil
            case .calendar: return item.day == selected
            case .project(let id): return item.project == id
            default: return false
            }
        }
    }

    mutating func save(_ value: Entry, now: Date = .now) {
        var item = value
        if item.isNote {
            item.done = false
            item.recurrence = nil
            item.deadline = nil
            item.parent = nil
        }
        if let lane = item.lane, !projects.contains(where: { $0.id == item.project && $0.columns.contains { $0.id == lane } }) {
            item.lane = nil
        }
        if item.done && completionDates?[item.id] == nil {
            if completionDates == nil { completionDates = [:] }
            completionDates?[item.id] = Day(now)
        } else if !item.done { completionDates?[item.id] = nil }
        if item.day == nil { item.time = nil; item.recurrence = nil }
        item.modifiedAt = now
        if let index = entries.firstIndex(where: { $0.id == item.id }) {
            item.createdAt = entries[index].createdAt
            if let next = entries[index].successor {
                item.successor = next
                item.recurrence = nil
            }
            entries[index] = item
        } else {
            item.createdAt = now
            entries.insert(item, at: 0)
        }
        if item.recurrence != nil { advanceSeries(now: now) }
    }

    static func load(from url: URL) throws -> Planner {
        guard FileManager.default.fileExists(atPath: url.path) else { return Planner() }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }

    func write(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
