import Foundation

@main
struct BoardChecks {
    static func main() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let board = Board(library: Library(url: url))
        board.go(.inbox)
        board.createInList()
        precondition(board.inline != nil && board.current?.day == nil && board.modal == nil)
        var blank = board.current!
        blank.title = "   "
        board.edit(blank)
        board.finishInline()
        precondition(board.selected == nil && board.data.entries.isEmpty)
        precondition(!FileManager.default.fileExists(atPath: url.path))

        board.go(.today)
        board.createInList()
        var task = board.current!
        precondition(task.day == board.today && board.selected == task.id)
        task.title = " Купить билеты "
        board.edit(task)
        board.focusNote()
        task.note = "Без багажа"
        task.priority = 2
        task.deadline = Day(Day.calendar.date(byAdding: .day, value: 2, to: board.today.date)!)
        board.edit(task)
        precondition(board.current == task && board.visible.isEmpty)
        board.finishInline()
        board.finishInline()
        precondition(board.visible.count == 1 && board.current?.title == "Купить билеты")
        precondition(board.current?.note == task.note && board.current?.deadline == task.deadline)
        let created = board.current!.createdAt
        precondition(created != nil && board.current?.modifiedAt == created)

        var saved = board.current!
        saved.schedule(nil)
        board.edit(saved)
        precondition(board.visible.isEmpty && board.items(.inbox).count == 1)
        precondition(board.current?.createdAt == created && board.current?.deadline == task.deadline)
        board.createInList()
        var next = board.current!
        board.edit(task)
        precondition(board.current == next)
        next.note = "Только заметка"
        board.edit(next)
        board.go(.inbox)
        precondition(board.items(.today).first?.title == next.note)
        precondition(board.current == nil)
        board.createInList()
        var another = board.current!
        another.title = "Ещё одно дело"
        board.edit(another)
        board.createInList()
        precondition(board.visible.count == 2 && board.inline?.id != another.id)
        board.open(saved)
        precondition(board.inline == nil && board.current?.id == saved.id)
        board.showDetail = false
        board.createInList()
        precondition(board.modal == .task && board.inline == nil)
        board.modal = nil
        board.showDetail = true
        board.compose()
        precondition(board.modal == .task && board.inline == nil)
        board.modal = nil
        board.query = "билеты"
        board.createInList()
        precondition(board.modal == .task && board.inline == nil)
        board.go(.today)
        board.kanban = true
        board.createInList()
        precondition(board.modal == .task && board.draft.day == board.today)
        let restored = try Planner.load(from: url)
        precondition(restored.entries == board.data.entries && restored.entries.count == 3)
        print("Board checks passed")
    }
}
