import SwiftUI

struct ProjectMark: View {
    let project: Project
    var body: some View {
        Group {
            if let emoji = project.emoji, !emoji.isEmpty { Text(emoji) }
            else { Image(systemName: project.isBook ? "book.closed" : "circle") }
        }.foregroundStyle(Palette.projects[project.color])
    }
}

struct ProjectActions: View {
    let board: Board
    let project: Project
    var body: some View {
        if !project.isBook {
            ForEach([false, true], id: \.self) { mode in
                Button {
                    var value = project
                    value.setBoard(mode)
                    board.saveProject(value)
                    board.go(.project(project.id))
                } label: {
                    Label(mode ? "Канбан" : "Список", systemImage: (project.boardMode == true) == mode ? "checkmark" : mode ? "rectangle.split.3x1" : "list.bullet")
                }
            }
            Divider()
        }
        Button("Переименовать и оформить") {
            board.go(.project(project.id))
            board.creatingProject = project
        }
        if !project.isBook {
            Button("Новая секция") { board.go(.project(project.id)); board.editLane() }
            Button("Новый подпроект") { board.newProject(parent: project.id) }
            Button(board.focusProject == project.id ? "Убрать фокус" : "Фокус на проекте") {
                let wasFocused = board.focusProject == project.id
                board.go(.project(project.id))
                board.focusProject = wasFocused ? nil : project.id
            }
        }
        Button("Новая заметка") { board.go(.project(project.id)); board.composeNote() }
        Button("Новый блокнот") { board.newProject(book: true) }
    }
}

struct ProjectEditor: View {
    @Bindable var board: Board
    @State var project: Project
    @FocusState private var focused: Bool
    @State private var style = false
    private var valid: Bool { !project.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func finish() {
        guard valid else { return }
        project.title = project.title.trimmingCharacters(in: .whitespacesAndNewlines)
        board.saveProject(project)
        board.creatingProject = nil
        board.go(.project(project.id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Button { style.toggle() } label: {
                    ProjectMark(project: project).frame(width: 28, height: 28)
                }.accessibilityLabel("Оформление").popover(isPresented: $style) { ProjectStyle(project: $project) }
                TextField(project.isBook ? "Название блокнота" : "Название проекта", text: $project.title)
                    .font(.system(size: 20, weight: .medium)).textFieldStyle(.plain)
                    .onSubmit(finish).focused($focused)
            }
            TextField("Описание", text: Binding(get: { project.details ?? "" }, set: { project.details = $0 }), axis: .vertical)
                .textFieldStyle(.plain).padding(.leading, 36)
            HStack(spacing: 18) {
                Button("Отмена") { board.creatingProject = nil }.keyboardShortcut(.cancelAction)
                Button("Сохранить", action: finish).foregroundStyle(valid ? Palette.accent : Palette.muted)
                    .disabled(!valid).keyboardShortcut(.defaultAction)
            }.padding(.leading, 36).padding(.top, 12)
            Spacer()
        }.buttonStyle(.plain).padding(14).task { await Task.yield(); focused = true }
    }
}

private struct ProjectStyle: View {
    @Binding var project: Project
    @State private var query = ""
    private let symbols = ["📚 Учёба","✈️ Поездка","🏠 Дом","💼 Работа","🎧 Музыка","⭐️ Важное","🛒 Покупки","💡 Идеи","🎯 Цели","💻 Код","❤️ Семья","🌱 Сад","🏃 Спорт","📅 Планы","📝 Записи","🎨 Дизайн","☕️ Отдых","🚗 Машина"]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6)) {
                ForEach(Palette.projects.indices, id: \.self) { index in
                    Button { project.color = index } label: {
                        Circle().fill(Palette.projects[index]).frame(width: 24, height: 24)
                            .overlay { if index == project.color { Image(systemName: "checkmark").foregroundStyle(.white) } }
                    }.accessibilityLabel("Цвет \(index + 1)")
                }
            }
            Divider()
            TextField("Поиск эмодзи", text: $query)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6)) {
                ForEach(symbols.filter { query.isEmpty || $0.localizedStandardContains(query) }, id: \.self) { name in
                    Button(String(name.prefix(1))) { project.emoji = String(name.prefix(1)) }.font(.title3).help(name)
                }
            }
            HStack {
                TextField("Свой эмодзи", text: Binding(get: { project.emoji ?? "" }, set: { project.emoji = String($0.prefix(1)) }))
                Button("Без эмодзи") { project.emoji = nil }
            }
        }.buttonStyle(.plain).padding(14).frame(width: 250).presentationCompactAdaptation(.popover)
    }
}

struct OrderMenu: View {
    @Bindable var board: Board
    var project: Project?
    private var order: ListOrder { project?.sort ?? (project == nil ? (board.byTitle ? .title : board.order) : .manual) }
    private var reverse: Bool { project?.reverse ?? (project == nil && board.reversed) }
    var body: some View {
        Menu {
            ForEach(ListOrder.allCases, id: \.self) { choice in
                Button {
                    if var value = project {
                        value.sort = choice
                        board.saveProject(value)
                    } else { board.byTitle = false; board.order = choice }
                } label: {
                    if order == choice { Label(choice.rawValue, systemImage: "checkmark") }
                    else { Text(choice.rawValue) }
                }
            }
            Toggle("В обратном порядке", isOn: Binding(get: { reverse }, set: { new in
                if var value = project { value.reverse = new; board.saveProject(value) }
                else { board.reversed = new }
            })).disabled(order == .manual)
            if board.section == .today && !board.isSearching {
                Divider()
                Picker("Группировка", selection: $board.grouping) {
                    ForEach(GroupMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            if board.section != .archive && board.section != .trash && !board.isSearching && !board.notebook {
                Divider()
                Toggle("Показывать выполненные", isOn: $board.showDone)
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease").font(.system(size: 16)).frame(width: 28, height: 28)
        }.buttonStyle(.plain).menuIndicator(.hidden).foregroundStyle(Palette.muted)
            .help("Сортировка и вид списка").accessibilityLabel("Сортировка и вид списка")
    }
}

struct ProjectWorkspace: View {
    @Bindable var board: Board
    let project: Project
    @State private var style = false
    @State private var name = ""
    @FocusState private var editingName: Bool
    @State private var bounds: [UUID: CGRect] = [:]
    @GestureState private var drag: CardDrag?
    private struct CardDrag {
        let id: UUID
        let location: CGPoint
    }

    private var value: Binding<Project> {
        Binding(get: { board.project(project.id) ?? project }, set: { board.saveProject($0) })
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { style.toggle() } label: {
                    ProjectMark(project: project).font(.system(size: 17)).frame(width: 28, height: 28)
                }.accessibilityLabel("Оформление").popover(isPresented: $style) { ProjectStyle(project: value) }
                Text(project.title).font(.system(size: 20, weight: .medium)).lineLimit(1)
                    .onTapGesture(count: 2) { board.creatingProject = project }
                Menu { ProjectActions(board: board, project: project) } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28)
                }.menuIndicator(.hidden).foregroundStyle(Palette.muted).accessibilityLabel("Меню проекта")
                Spacer(minLength: 0)
                OrderMenu(board: board, project: project)
            }.padding(.leading, 12).padding(.trailing, 18).frame(height: 44)
            TextField(project.isBook ? "Описание блокнота" : "Описание проекта", text: Binding(
                get: { project.details ?? "" }, set: { value.details.wrappedValue = $0 }),
                prompt: Text(project.isBook ? "Описание блокнота" : "Описание проекта").foregroundColor(Palette.muted),
                axis: .vertical)
                .lineLimit(1...4).textFieldStyle(.plain).font(.system(size: 14))
                .padding(.leading, 48).padding(.trailing, 18).padding(.top, 8).padding(.bottom, 16)
            ScrollViewReader { proxy in
            Group {
            if project.boardMode == true {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(project.columns) { lane in column(lane).id(lane.id) }
                        Button { board.editLane() } label: {
                            Image(systemName: "plus").frame(width: 38, height: 40)
                        }.foregroundStyle(Palette.muted).accessibilityLabel("Добавить колонку")
                    }
                }.frame(maxHeight: .infinity).padding(.bottom, 12)
                    .coordinateSpace(name: project.id)
                    .overlay(alignment: .topLeading) {
                        if let drag, let entry = board.data.entries.first(where: { $0.id == drag.id }) {
                            Text(entry.title).lineLimit(2).padding(10).frame(width: 200, alignment: .leading)
                                .background(Palette.selected, in: RoundedRectangle(cornerRadius: 6))
                                .position(drag.location).allowsHitTesting(false)
                        }
                    }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(project.columns) { lane in
                            let list = members(lane)
                            if project.lanes != nil { laneHeader(lane).padding(.horizontal, 30).id(lane.id) }
                            if !lane.folded {
                                ForEach(list) { entry in
                                    ProjectRecord(board: board, entry: entry, card: false)
                                        #if os(macOS)
                                        .draggable(entry.id.uuidString)
                                        #endif
                                        .dropDestination(for: String.self) { payload, _ in move(payload, lane, entry.id) }
                                }
                            }
                        }
                    }
                }.overlay {
                    if board.visible.isEmpty && project.lanes == nil {
                        #if os(macOS)
                        let hint = "Нажмите ⌘G или пробел для создания заметки"
                        #else
                        let hint = "Нажмите «Новая заметка» внизу экрана"
                        #endif
                        Text(project.isBook ? hint : "Тут пока ничего нет")
                            .foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                    }
                }
                HStack(spacing: 16) {
                    Button { board.createInList() } label: {
                        Label(project.isBook ? "Новая заметка" : "Новая задача", systemImage: "plus")
                    }.keyboardShortcut(.space, modifiers: [])
                    if !project.isBook {
                        Button { board.editLane() } label: { Label("Секция", systemImage: "rectangle.split.1x2") }
                    }
                    Spacer()
                }.foregroundStyle(Palette.accent).padding(18)
            }
            }.onChange(of: board.revealLane, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .center) }
            }
            }
        }.buttonStyle(.plain)
        .sheet(item: $board.editingLane) { lane in
            VStack(alignment: .leading, spacing: 16) {
                Text(project.columns.contains(lane) ? "Переименовать" : project.boardMode == true ? "Новая колонка" : "Новая секция").font(.headline)
                TextField("Название", text: $name).focused($editingName).onSubmit { board.saveLane(name) }
                HStack {
                    Button("Отмена") { board.editingLane = nil }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Сохранить") { board.saveLane(name) }.keyboardShortcut(.defaultAction)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.padding(22).frame(minWidth: 300).presentationDetents([.medium])
                .onAppear { name = lane.title; editingName = true }
        }
    }

    private func members(_ lane: ProjectLane) -> [Entry] {
        board.visible.filter { project.column(for: $0) == lane.id }
    }

    private func move(_ payload: [String], _ lane: ProjectLane, _ target: UUID? = nil) -> Bool {
        guard let string = payload.first, let id = UUID(uuidString: string) else { return false }
        return board.data.move(id, in: project.id, to: lane.id, before: target)
    }

    private func column(_ lane: ProjectLane) -> some View {
        VStack(spacing: 0) {
            laneHeader(lane)
            Divider()
            ScrollView {
                LazyVStack(spacing: 8) {
                    if !lane.folded {
                        ForEach(members(lane)) { entry in
                            ProjectRecord(board: board, entry: entry, card: true)
                                #if os(macOS)
                                .opacity(drag?.id == entry.id ? 0.4 : 1)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(project.id)) } action: {
                                    bounds[entry.id] = $0
                                }
                                .highPriorityGesture(DragGesture(minimumDistance: 5, coordinateSpace: .named(project.id))
                                    .updating($drag) { event, state, _ in
                                        state = CardDrag(id: entry.id, location: event.location)
                                    }
                                    .onEnded { event in
                                        guard let column = project.columns.first(where: { bounds[$0.id]?.contains(event.location) == true }) else { return }
                                        let before = members(column).first {
                                            $0.id != entry.id && (bounds[$0.id]?.midY ?? -.infinity) > event.location.y
                                        }
                                        _ = board.data.move(entry.id, in: project.id, to: column.id, before: before?.id)
                                    })
                                #else
                                .dropDestination(for: String.self) { payload, _ in move(payload, lane, entry.id) }
                                #endif
                        }
                    }
                }.padding(8)
            }.overlay(alignment: .trailing) { Palette.divider.frame(width: 1) }
        }.frame(width: lane.folded ? 114 : 216)
            .background(drag.map { bounds[lane.id]?.contains($0.location) == true } == true ? Palette.field : .clear)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(project.id)) } action: { bounds[lane.id] = $0 }
            .contentShape(Rectangle()).dropDestination(for: String.self) { payload, _ in move(payload, lane) }
    }

    private func laneHeader(_ lane: ProjectLane) -> some View {
        let index = project.columns.firstIndex { $0.id == lane.id } ?? 0
        return HStack(spacing: 0) {
            Button {
                var changed = project
                changed.columns[index].folded.toggle()
                board.saveProject(changed)
            } label: {
                HStack(spacing: 4) {
                    if lane.folded { Image(systemName: "chevron.right").font(.caption) }
                    Text(lane.title).lineLimit(1).font(.system(size: 14, weight: .medium))
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }
            if !lane.folded {
                Button { board.composeIn(lane.id) } label: {
                    Image(systemName: "plus").frame(width: 28, height: 28)
                }.foregroundStyle(Palette.muted).accessibilityLabel("Добавить в «\(lane.title)»")
            }
            Menu {
                Button("Добавить задачу") { board.composeIn(lane.id) }
                Button("Переименовать") { board.editLane(lane) }
                Button("Вставить перед") { board.editLane(at: index) }
                Button("Вставить после") { board.editLane(at: index + 1) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 28, height: 28)
            }.menuIndicator(.hidden).foregroundStyle(Palette.muted).accessibilityLabel("Меню «\(lane.title)»")
        }.padding(.leading, 18).padding(.trailing, 14).frame(height: 40)
            .contentShape(Rectangle()).dropDestination(for: String.self) { payload, _ in move(payload, lane) }
    }
}

struct ProjectRecord: View {
    let board: Board
    let entry: Entry
    let card: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if entry.isNote {
                Image(systemName: "note.text").frame(width: 20, height: 24).foregroundStyle(Palette.accent)
            } else {
                Button {
                    var edited = entry
                    edited.done.toggle()
                    board.data.save(edited)
                    if board.selected == edited.id { board.clearSelection() }
                } label: {
                    Image(systemName: entry.done ? "checkmark.square.fill" : "square")
                        .font(.system(size: 18)).foregroundStyle(entry.done ? Palette.accent : Palette.muted)
                        .frame(width: 20, height: 24)
                }.accessibilityLabel(entry.done ? "Вернуть в работу" : "Завершить")
            }
            Button { board.open(entry) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.title).strikethrough(entry.done).font(.system(size: 14)).lineSpacing(2)
                        .lineLimit(card ? 6 : 2).padding(.top, 3)
                    HStack(spacing: 6) {
                        if entry.pinned == true { Image(systemName: "pin.fill") }
                        if entry.hasNote { Image(systemName: "doc.text") }
                        if let day = entry.day { Text(day.shortText) }
                        if let time = entry.time { Text(time.text) }
                        if !entry.checks.isEmpty { Text("\(entry.completedChecks)/\(entry.checks.count)") }
                        if let level = entry.priority { Text(String(repeating: "!", count: min(3, max(0, level)))).foregroundStyle(.orange) }
                    }.font(.caption).foregroundStyle(Palette.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
        }.buttonStyle(.plain).padding(.horizontal, 10).padding(.vertical, 7)
        .background(board.selected == entry.id ? Palette.selected : card ? Palette.sidebar : .clear)
        .overlay(alignment: .leading) {
            if card, let project = board.project(entry.project) { Palette.projects[project.color].frame(width: 2) }
        }.clipShape(RoundedRectangle(cornerRadius: card ? 7 : 4))
        .padding(.horizontal, card ? 0 : 12)
        #if os(iOS)
        .draggable(entry.id.uuidString)
        #endif
        .contextMenu {
            if let project = board.project(entry.project), project.columns.count > 1 {
                Menu("Переместить в секцию") {
                    ForEach(project.columns) { lane in
                        Button(lane.title) { _ = board.data.move(entry.id, in: project.id, to: lane.id) }
                    }
                }
            }
            #if os(macOS)
            TaskActions(board: board, item: entry)
            #else
            Button("Открыть") { board.open(entry) }
            Button("Копировать") { board.copyTask(entry) }
            #endif
        }
    }
}
