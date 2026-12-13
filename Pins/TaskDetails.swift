import Foundation

struct NoteBlock: Codable, Identifiable, Equatable {
    enum Kind: String, CaseIterable, Codable, Identifiable {
        case paragraph = "Текст"
        case heading = "Заголовок 1"
        case heading2 = "Заголовок 2"
        case heading3 = "Заголовок 3"
        case fold = "Сворачиваемый заголовок"
        case bullet = "Маркированный список"
        case number = "Нумерованный список"
        case quote = "Цитата"
        case code = "Код"
        case divider = "Разделитель"
        case spoiler = "Спойлер"
        case link = "Ссылка"
        case table = "Таблица"
        var id: Self { self }

        var symbol: String {
            switch self {
            case .heading, .heading2, .heading3: "textformat.size"
            case .fold: "chevron.down"
            case .bullet: "list.bullet"
            case .number: "list.number"
            case .quote: "quote.opening"
            case .code: "chevron.left.forwardslash.chevron.right"
            case .divider: "minus"
            case .spoiler: "eye.slash"
            case .link: "link"
            case .table: "tablecells"
            case .paragraph: "text.alignleft"
            }
        }
    }
    var id = UUID()
    var kind: Kind
    var text = ""
    var detail = ""
    var folded = false
    var cells: [[String]]?

    init(_ kind: Kind) {
        self.kind = kind
        if kind == .table { cells = [["", ""], ["", ""]] }
    }
    var searchable: String {
        ([text, detail] + (cells ?? []).flatMap { $0 }).joined(separator: " ")
    }
}

struct CheckItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = ""
    var done = false
}

extension Entry {
    var blocks: [NoteBlock] {
        get { noteBlocks ?? [] }
        set { noteBlocks = newValue }
    }
    var checks: [CheckItem] {
        get { checklist ?? [] }
        set { checklist = newValue }
    }
    var completedChecks: Int { checks.lazy.filter(\.done).count }
    var hasNote: Bool { !note.isEmpty || !blocks.isEmpty }
    var allText: String {
        ([note] + blocks.map(\.searchable) + checks.map(\.title)).joined(separator: "\n")
    }

    @discardableResult
    mutating func addCheck(after id: UUID? = nil) -> UUID {
        if let empty = checks.first(where: { $0.title.isEmpty && !$0.done }) { return empty.id }
        let row = CheckItem()
        if let id, let index = checks.firstIndex(where: { $0.id == id }) {
            checks.insert(row, at: index + 1)
        } else { checks.append(row) }
        return row.id
    }

    mutating func moveCheck(_ id: UUID, to target: UUID) {
        guard let source = checks.firstIndex(where: { $0.id == id }),
              let destination = checks.firstIndex(where: { $0.id == target }), source != destination else { return }
        var items = checks
        let item = items.remove(at: source)
        items.insert(item, at: destination)
        checks = items
    }

    func copyForNewTask() -> Entry {
        var copy = self
        copy.id = UUID()
        copy.createdAt = nil
        copy.modifiedAt = nil
        copy.done = false
        copy.deleted = false
        copy.successor = nil
        copy.checklist = checklist?.map { CheckItem(title: $0.title) }
        copy.noteBlocks = noteBlocks?.map { value in
            var block = value
            block.id = UUID()
            return block
        }
        return copy
    }
}

extension Planner {
    func children(of id: UUID) -> [Entry] {
        entries.filter { !$0.deleted && $0.parent == id }.reversed()
    }
    func parent(of item: Entry) -> Entry? {
        guard let parent = item.parent else { return nil }
        return entries.first { $0.id == parent && !$0.deleted }
    }
}
