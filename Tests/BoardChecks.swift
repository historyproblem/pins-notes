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
        board.cancelTask()
        board.kanban = false
        board.compose()
        precondition(board.draft.day == board.today)
        let draftID = board.draft.id
        board.draft.title = "  Прочитать главу  "
        board.draft.note = "Со страницы 15"
        board.draft.deadline = task.deadline
        for level: Int? in [3, 2, 1, nil, 3] {
            board.draft.cyclePriority()
            precondition(board.draft.priority == level)
        }
        board.compose()
        board.createInList()
        precondition(board.draft.id == draftID && board.inline == nil)
        board.cancelTask()
        board.commit()
        precondition(board.data.entries == restored.entries && board.modal == nil)

        let project = Project(title: "Чтение", color: 1)
        board.data.projects.append(project)
        board.go(.project(project.id))
        board.compose()
        precondition(board.draft.project == project.id && board.draft.day == nil)
        board.draft.title = "   "
        board.commit()
        precondition(board.modal == .task && board.data.entries == restored.entries)
        board.draft.title = "  Прочитать главу  "
        board.draft.note = "Со страницы 15"
        board.draft.pinned = true
        board.draft.cyclePriority()
        board.draft.deadline = task.deadline
        board.draft.schedule(board.today)
        let pinnedID = board.draft.id
        board.commit()
        board.commit()
        precondition(board.data.entries.count == 4 && board.selected == pinnedID)
        precondition(board.current?.note == "Со страницы 15" && board.current?.title == "Прочитать главу")
        board.go(.today)
        board.compose()
        board.draft.title = "Абонемент"
        board.commit()
        board.byTitle = true
        precondition(board.visible.first?.id == pinnedID)
        let file = try Planner.load(from: url)
        let pinned = file.entries.first { $0.id == pinnedID }!
        precondition(pinned.priority == 3 && pinned.pinned == true && pinned.project == project.id)
        precondition(pinned.deadline == task.deadline && pinned.day == board.today)
        board.compose()
        board.draft.project = project.id
        board.draft.moveToInbox()
        precondition(board.draft.project == nil && board.draft.day == nil && !board.draft.deferred)
        board.cancelTask()
        precondition(board.data.entries == file.entries)
        let date = board.today.adding(5)
        board.go(.plans)
        board.choosePlan(date)
        board.compose()
        precondition(board.draft.day == date)
        _ = board.draft.addCheck()
        board.draft.checks[0].title = "Проверить"
        board.draft.recurrence = Recurrence(anchor: date)
        board.cancelTask()
        precondition(board.data.entries == file.entries)
        board.jump(to: date)
        precondition(board.section == .calendar && board.calendarMode == .day && board.planDay == nil)
        board.compose(on: date, minutes: 510)
        board.draft.title = "Встреча"
        board.commit()
        let meeting = board.current!
        precondition(meeting.day == date && meeting.time?.start == 510)
        board.go(.plans)
        board.choosePlan(date)
        precondition(board.visible == [meeting])
        board.composeChild(of: meeting)
        board.draft.title = "Слайды"
        board.commit()
        precondition(board.data.children(of: meeting.id).first?.title == "Слайды")
        board.copyTask(meeting)
        precondition(board.draft.id != meeting.id && board.draft.time == meeting.time)
        board.cancelTask()
        print("Board checks passed")
    }
}
