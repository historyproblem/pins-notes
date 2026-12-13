#if os(macOS)
import SwiftUI

struct ChildrenList: View {
    @Bindable var board: Board
    let parent: Entry
    @State private var folded = false
    var body: some View {
        let children = board.data.children(of: parent.id)
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                Button { folded.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: folded ? "chevron.right" : "list.bullet.indent")
                            .foregroundStyle(Palette.accent).frame(width: 20)
                        Text("Подзадачи").fontWeight(.medium)
                        Text("\(children.filter(\.done).count) из \(children.count)").foregroundStyle(Palette.muted)
                    }
                }.buttonStyle(.plain)
                Spacer()
                tool("plus", "Новая подзадача") { board.composeChild(of: parent) }
            }.padding(.leading, 5)
            if !folded {
                ForEach(children) { child in
                    HStack(spacing: 8) {
                        TaskCheck(done: child.done, priority: child.priority) {
                            var updated = child
                            updated.done.toggle()
                            board.data.save(updated)
                        }
                        Button { board.open(child) } label: {
                            HStack {
                                Text(child.title).lineLimit(1).strikethrough(child.done)
                                Spacer()
                                if let day = child.day { Text(day.shortText).font(.caption).foregroundStyle(Palette.muted) }
                                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Palette.muted)
                            }.frame(height: 28)
                        }.buttonStyle(FlatButton())
                    }.padding(.horizontal, 5)
                }
            }
        }.padding(.top, 10)
    }
}

struct TaskActions: View {
    @Bindable var board: Board
    let item: Entry

    private func update(_ change: (inout Entry) -> Void) {
        guard var value = board.data.entries.first(where: { $0.id == item.id }), !value.deleted else { return }
        change(&value)
        board.data.save(value)
    }

    var body: some View {
        Button("Открыть", systemImage: "arrow.up.right.square") { board.open(item) }
        Menu("Дата старта", systemImage: "calendar") {
            Button("Сегодня") { update { $0.schedule(board.today) } }
            Button("Завтра") { update { $0.schedule(board.today.adding(1)) } }
            Button("Когда-нибудь") { update { $0.schedule(nil, deferred: true) } }
            Button("Без даты") { update { $0.schedule(nil) } }
            Button("Дата и время…") { board.openOptions(.start, for: item) }
        }
        if !item.isNote {
            Button("Повторять…", systemImage: "repeat") { board.openOptions(.series, for: item) }
                .disabled(item.successor != nil)
            Button("Крайний срок…", systemImage: "flag") { board.openOptions(.deadline, for: item) }
            Menu("Приоритет", systemImage: "exclamationmark.circle") {
                ForEach([3, 2, 1, 0], id: \.self) { level in
                    Button {
                        update { $0.priority = level == 0 ? nil : level }
                    } label: {
                        let name = ["Без приоритета", "Низкий", "Средний", "Высокий"][level]
                        if (item.priority ?? 0) == level { Label(name, systemImage: "checkmark") }
                        else { Text(name) }
                    }
                }
            }
        }
        Button(item.pinned == true ? "Открепить" : "Закрепить", systemImage: "pin") {
            update { $0.pinned = $0.pinned == true ? nil : true }
        }
        Menu("Перенести в проект", systemImage: "shuffle") {
            if !item.isNote { Button("Входящие") { update { $0.moveToInbox() } } }
            Button("Без проекта") { update { $0.project = nil } }
            ForEach(board.data.projects.filter { item.isNote || !$0.isBook }) { project in
                Button(project.title) { update { $0.project = project.id } }
            }
        }
        Divider()
        Button("Добавить пункт чек-листа", systemImage: "checklist") { board.startChecklist(in: item) }
        Button("Создать копию…", systemImage: "doc.on.doc") { board.copyTask(item) }
        if !item.isNote {
            Button("Новая подзадача", systemImage: "list.bullet.indent") { board.composeChild(of: item) }
            if let parent = board.data.parent(of: item) {
                Button("К родительской задаче", systemImage: "arrow.up.left") { board.open(parent) }
            }
            Button("Помодоро", systemImage: "timer") { board.open(item); board.showTimer(for: item) }
            Divider()
            Button(item.done ? "Вернуть в работу" : "Завершить", systemImage: "checkmark.square") {
                update { $0.done.toggle() }
                if board.selected == item.id { board.clearSelection() }
            }
        }
    }
}
#endif
