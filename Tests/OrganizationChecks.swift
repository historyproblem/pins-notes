import Foundation

@main
struct OrganizationChecks {
    static func main() throws {
        let previous = Data(#"{"projects":[{"id":"A0E368BD-BE19-4931-989D-AFF58C3A1473","title":"Список","color":1}],"entries":[],"habits":[]}"#.utf8)
        let legacy = try JSONDecoder().decode(Planner.self, from: previous)
        precondition(legacy.projects[0].columns.count == 1 && legacy.settings.work == 25)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let board = Board(library: Library(url: url))
        board.newProject()
        board.saveProject(board.creatingProject!)
        precondition(board.data.projects.isEmpty)
        var work = board.creatingProject!
        work.title = "Переезд"
        work.setBoard(true)
        let initial = work.columns.map(\.id)
        work.setBoard(false)
        work.setBoard(true)
        precondition(initial.count == 3 && work.columns.map(\.id) == initial)
        board.saveProject(work)
        board.editLane(at: 0)
        board.saveLane("Потом")
        precondition(board.activeProject?.columns.first?.title == "Потом")
        board.editLane(board.activeProject!.columns.last!)
        board.saveLane("Проверено")
        precondition(board.activeProject?.columns.last?.id == initial.last)
        board.composeIn(initial[1])
        board.draft.title = "Заказ коробок #дом"
        board.draft.schedule(board.today)
        board.draft.deadline = board.today.adding(2)
        board.draft.labels = ["#покупки"]
        board.commit()
        let item = board.current!
        precondition(item.project == work.id && item.lane == initial[1])
        let second = Entry(title: "Адрес", project: work.id, priority: 2)
        board.data.save(second)
        precondition(board.activeProject?.column(for: second) == work.id)
        let before = board.data.entries
        precondition(!board.data.move(item.id, in: work.id, to: UUID()))
        precondition(!board.data.move(item.id, in: UUID(), to: work.id))
        precondition(!board.data.move(item.id, in: work.id, to: work.id, before: item.id))
        precondition(before == board.data.entries)
        precondition(board.data.move(item.id, in: work.id, to: work.id, before: second.id))
        let moved = board.current!
        precondition(moved.id == item.id && moved.day == item.day && moved.deadline == item.deadline)
        precondition(moved.project == work.id && moved.lane == work.id && board.data.entries.count == 2)
        precondition(board.visible.map(\.id) == [item.id, second.id])
        precondition(ListOrder.priority.arranged(board.visible).first?.id == second.id)
        precondition(ListOrder.title.arranged(board.visible, reverse: true).first?.id == item.id)
        precondition(ListOrder.deadline.arranged(board.visible).first?.id == item.id)
        board.newProject(book: true)
        var book = board.creatingProject!
        book.title = "Документы"
        board.saveProject(book)
        board.composeNote()
        board.draft.title = "Договор"
        board.draft.labels = ["#бумаги"]
        board.draft.schedule(board.today)
        board.commit()
        let note = board.current!
        precondition(note.isNote && board.notebook && board.visible == [note])
        precondition(board.items(.inbox).isEmpty && board.items(.today) == [moved])
        precondition(board.items(.plans) == [moved] && board.items(.notes) == [note])
        precondition(board.items(.calendar).count == 2)
        precondition(board.items(.tag("#бумаги")) == [note])
        precondition(Set(board.data.allTags) == ["#дом", "#покупки", "#бумаги"])
        board.query = "бумаги"
        board.searchEverywhere()
        precondition(board.visible == [note])
        board.go(.filters)
        board.filter = RecordFilter(project: work.id, tag: "#покупки", dateField: .deadline,
                                    from: board.today, through: board.today.adding(2))
        precondition(board.visible == [moved])
        board.filter.through = board.today
        precondition(board.visible.isEmpty)
        board.filter = RecordFilter(note: true)
        precondition(board.visible == [note])
        var done = moved
        done.done = true
        board.data.save(done)
        board.filter = RecordFilter(done: true, dateField: .completed, from: board.today, through: board.today)
        precondition(board.visible.first?.id == item.id)
        done.done = false
        board.data.save(done)
        precondition(board.visible.isEmpty)
        board.startReview()
        precondition(board.activeProject?.id == work.id)
        board.markReviewed()
        precondition(!board.reviewing && board.project(work.id)?.reviewed == board.today)
        board.data.settings.quickInbox = true
        board.quickAdd()
        precondition(board.draft.day == nil && board.draft.project == nil)
        board.cancelTask()
        let restored = Board(library: Library(url: url))
        restored.go(.project(work.id))
        precondition(restored.projectBoard && restored.visible.first?.lane == work.id)
        precondition(restored.data.settings.quickInbox && restored.items(.notes) == [note])
        var deferred = note
        deferred.schedule(nil, deferred: true)
        restored.data.save(deferred)
        precondition(restored.items(.someday).map(\.id) == [note.id])
        var late = moved
        late.schedule(board.today.adding(-2))
        restored.data.save(late)
        let key = restored.noticeKey
        precondition(!key.isEmpty && restored.overdue.map(\.id) == [moved.id])
        late.schedule(board.today.adding(-1))
        restored.data.save(late)
        precondition(restored.noticeKey != key)
        late.done = true
        restored.data.save(late)
        precondition(restored.noticeKey.isEmpty)
        var recent = Project(title: "Книга", color: 2)
        recent.reviewed = restored.today.adding(-1)
        restored.saveProject(recent)
        restored.startReview()
        precondition(restored.activeProject?.id == recent.id)
        restored.markReviewed()
        precondition(!restored.reviewing)
        print("Projects, notes, review, notices and filter checks passed")
    }
}
