#if os(macOS)
import SwiftUI

struct PlannerCommands: Commands {
    let board: Board?
    private var unavailable: Bool {
        guard let board else { return true }
        return board.modal != nil || board.library.blocked || board.creatingProject != nil || board.editingLane != nil
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Group {
                Button("Новая задача") { board?.createInList() }.keyboardShortcut("n")
                Button("Новая заметка") { board?.composeNote() }.keyboardShortcut("g")
                Button("Новый блокнот") { board?.newProject(book: true) }.keyboardShortcut("g", modifiers: [.shift, .command])
                Button("Новый проект") { board?.newProject() }.keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Новая секция") { board?.editLane() }.disabled(board?.activeProject == nil)
                Button("Новая подзадача") {
                    if let entry = board?.current { board?.composeChild(of: entry) }
                }.disabled(board?.current == nil || board?.current?.isNote == true || board?.inline != nil)
            }.disabled(unavailable)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Настройки…") { board?.modal = .settings }.keyboardShortcut(",").disabled(unavailable)
        }
        CommandMenu("Перейти в раздел") {
            Group {
                ForEach(SectionID.primary + [.notes, .unassigned, .someday, .archive, .trash], id: \.self) { section in
                    Button(section.label) { board?.go(section) }
                }
                Divider()
                Button("Искать везде") { board?.searchEverywhere() }.keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Теги") { board?.tagsVisible.toggle() }.keyboardShortcut("t", modifiers: [.command, .shift])
                Button("Фильтр") { board?.go(.filters) }
                Button("Проверка проектов") { board?.startReview() }
            }.disabled(unavailable)
        }
        CommandMenu("Задачи") {
            if let board, let entry = board.current, !entry.deleted, board.inline == nil {
                TaskActions(board: board, item: entry).disabled(unavailable)
            } else { Text("Выберите задачу") }
        }
        CommandGroup(after: .toolbar) {
            Group {
                Button("Боковое меню") { board?.showSidebar.toggle() }
                Button("Панель задачи") { board?.clearSelection(); board?.showDetail.toggle() }
                Button("Помодоро и секундомер") { board?.showTimer() }
                Button("Короткая панель инструментов") { board?.extended.toggle() }
            }.disabled(unavailable)
        }
    }
}
#endif
