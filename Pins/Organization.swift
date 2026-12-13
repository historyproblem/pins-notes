import Foundation

struct ProjectLane: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var folded = false
}

enum ListOrder: String, Codable, CaseIterable {
    case manual = "Вручную", smart = "Умная сортировка", priority = "По приоритету"
    case start = "По времени", deadline = "По сроку", title = "По алфавиту"

    func arranged(_ items: [Entry], reverse: Bool = false) -> [Entry] {
        func compare(_ a: Entry, _ b: Entry) -> Bool {
            if self == .title { return a.title.localizedStandardCompare(b.title) == .orderedAscending }
            if self == .priority { return (a.priority ?? 0) > (b.priority ?? 0) }
            if self == .smart {
                if a.done != b.done { return !a.done }
                if a.priority != b.priority { return (a.priority ?? 0) > (b.priority ?? 0) }
            }
            if self == .start || self == .deadline || self == .smart {
                let left = self == .deadline ? a.deadline : a.day
                let right = self == .deadline ? b.deadline : b.day
                if left != right {
                    guard let left else { return false }
                    guard let right else { return true }
                    return left < right
                }
                if self != .deadline { return (a.time?.start ?? -1) < (b.time?.start ?? -1) }
            }
            return false
        }
        return items.sorted {
            if ($0.pinned == true) != ($1.pinned == true) { return $0.pinned == true }
            return reverse ? compare($1, $0) : compare($0, $1)
        }
    }
}

extension Project {
    var columns: [ProjectLane] {
        get { lanes?.isEmpty == false ? lanes! : [ProjectLane(id: id, title: "Новые")] }
        set { lanes = newValue }
    }
    mutating func setBoard(_ enabled: Bool) {
        if enabled && lanes == nil { columns += [ProjectLane(title: "В работе"), ProjectLane(title: "Готово")] }
        boardMode = enabled
    }
    func column(for item: Entry) -> UUID {
        columns.first { $0.id == item.lane }?.id ?? id
    }
}

enum SearchScope: String, CaseIterable {
    case items = "Задачи и заметки", projects = "Проекты и секции", tags = "Теги"
}

enum GroupMode: String, CaseIterable {
    case none = "Без группировки", project = "По проектам", late = "По просрочке"
}

struct RecordFilter: Equatable {
    enum Field: String, CaseIterable {
        case start = "Старт", deadline = "Срок", created = "Создание", completed = "Выполнение"
    }
    var project: UUID?
    var tag: String?
    var priority: Int?
    var done: Bool? = false
    var note: Bool?
    var dateField = Field.start
    var from: Day?
    var through: Day?

    func accepts(_ item: Entry, completed: Day?) -> Bool {
        guard !item.deleted, project == nil || item.project == project,
              tag == nil || tag.map(item.tags.contains) == true,
              priority == nil || (item.priority ?? 0) == priority,
              note == nil || item.isNote == note,
              done == nil || item.done == done else { return false }
        if from == nil && through == nil { return true }
        let day: Day? = switch dateField {
        case .start: item.day
        case .deadline: item.deadline
        case .created: item.createdAt.map(Day.init)
        case .completed: completed
        }
        guard let day else { return false }
        return (from ?? day) <= day && day <= (through ?? day)
    }
}

extension Planner {
    var allTags: [String] {
        Set(entries.filter { !$0.deleted }.flatMap(\.tags)).union(knownTags ?? []).sorted()
    }

    mutating func move(_ id: UUID, in projectID: UUID, to lane: UUID, before target: UUID? = nil) -> Bool {
        guard let project = projects.first(where: { $0.id == projectID }),
              project.columns.contains(where: { $0.id == lane }),
              let source = entries.firstIndex(where: { $0.id == id && $0.project == projectID && !$0.deleted }),
              target != id else { return false }
        var item = entries[source]
        if let target, !entries.contains(where: {
            $0.id == target && $0.project == projectID && project.column(for: $0) == lane
        }) { return false }
        item.lane = lane
        item.modifiedAt = .now
        entries.remove(at: source)
        let index = entries.firstIndex { $0.id == target } ?? entries.endIndex
        entries.insert(item, at: index)
        return true
    }
}
