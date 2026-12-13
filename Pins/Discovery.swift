import SwiftUI

struct Discovery: View {
    @Bindable var board: Board
    @State private var conditions = true
    @FocusState private var focus: Bool
    private var filtering: Bool { board.section == .filters && !board.isSearching }
    private func matches(_ name: String) -> Bool { board.query.isEmpty || name.localizedStandardContains(board.query) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: filtering ? "line.3.horizontal.decrease" : "magnifyingglass")
                if filtering {
                    Text("Фильтр").font(.title2)
                    Spacer()
                    Button("Сбросить") { board.filter = RecordFilter() }.foregroundStyle(Palette.accent)
                    icon("slider.horizontal.3", "Условия") { conditions.toggle() }
                } else {
                    TextField("Искать везде", text: $board.query).textFieldStyle(.plain).focused($focus)
                        .font(.system(size: 18))
                        .task(id: board.searchRequest) { await Task.yield(); focus = true }
                }
                icon("xmark", "Вернуться") { board.go(board.previousSection) }
            }.padding(.horizontal, 16).frame(height: 46)
            if !filtering {
                ScrollView(.horizontal) {
                    HStack(spacing: 22) {
                        ForEach(SearchScope.allCases, id: \.self) { scope in
                            Button { board.scope = scope; board.clearSelection() } label: {
                                Text(scope.rawValue).frame(height: 34)
                                    .foregroundStyle(board.scope == scope ? Palette.accent : .white)
                                    .overlay(alignment: .bottom) { if board.scope == scope { Palette.accent.frame(height: 2) } }
                            }
                        }
                    }.padding(.horizontal, 16)
                }.scrollIndicators(.hidden)
            }
            Divider()
            GeometryReader { area in
                HStack(spacing: 0) {
                    if !filtering || !conditions || area.size.width >= 560 {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                if filtering || board.scope == .items {
                                    if board.visible.isEmpty { empty }
                                    ForEach(board.visible) { ProjectRecord(board: board, entry: $0, card: false) }
                                } else if board.scope == .tags {
                                    let tags = board.data.allTags.filter(matches)
                                    if tags.isEmpty { empty }
                                    ForEach(tags, id: \.self) { tag in
                                        Button(tag) { board.go(.tag(tag)) }.foregroundStyle(Palette.accent).padding(10)
                                    }
                                } else {
                                    let projects = board.data.projects.filter { project in
                                        matches(project.title) || matches(project.details ?? "") ||
                                        (project.lanes ?? []).contains { matches($0.title) }
                                    }
                                    if projects.isEmpty { empty }
                                    ForEach(projects) { project in
                                        Button { board.go(.project(project.id)) } label: {
                                            HStack {
                                                ProjectMark(project: project)
                                                Text(project.title)
                                                Spacer()
                                            }.padding(10).contentShape(Rectangle())
                                        }
                                        ForEach((project.lanes ?? []).filter { matches($0.title) }) { lane in
                                            Button {
                                                var value = project
                                                if let index = value.columns.firstIndex(where: { $0.id == lane.id }) {
                                                    value.columns[index].folded = false
                                                    board.saveProject(value)
                                                }
                                                board.go(.project(project.id))
                                                board.revealLane = lane.id
                                            } label: { Label(lane.title, systemImage: "rectangle.split.1x2") }
                                                .foregroundStyle(Palette.muted).padding(.leading, 36).padding(.vertical, 6)
                                        }
                                    }
                                }
                            }.padding(.vertical, 10).frame(maxWidth: .infinity)
                        }
                    }
                    if filtering && conditions {
                        Divider()
                        ScrollView {
                            FilterFields(board: board)
                            Button("Показать · \(board.visible.count)") { conditions = false }
                                .foregroundStyle(Palette.accent).padding()
                        }.frame(width: area.size.width >= 560 ? 260 : max(0, area.size.width - 1))
                    }
                }
            }
            .onChange(of: board.selected) { _, id in
                if filtering && id != nil { conditions = false }
            }
        }.buttonStyle(.plain)
    }
    private var empty: some View {
        Text("Ничего не найдено").foregroundStyle(Palette.muted)
            .frame(maxWidth: .infinity).padding(.top, 90)
    }
}

private struct FilterFields: View {
    @Bindable var board: Board
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Статус", selection: $board.filter.done) {
                Text("Все").tag(nil as Bool?)
                Text("В работе").tag(Optional(false))
                Text("Выполнены").tag(Optional(true))
            }
            Picker("Тип", selection: $board.filter.note) {
                Text("Все").tag(nil as Bool?)
                Text("Задачи").tag(Optional(false))
                Text("Заметки").tag(Optional(true))
            }
            Picker("Проект", selection: $board.filter.project) {
                Text("Все").tag(nil as UUID?)
                ForEach(board.data.projects) { Text($0.title).tag(Optional($0.id)) }
            }
            Picker("Тег", selection: $board.filter.tag) {
                Text("Все").tag(nil as String?)
                ForEach(board.data.allTags, id: \.self) { Text($0).tag(Optional($0)) }
            }
            Picker("Приоритет", selection: $board.filter.priority) {
                Text("Любой").tag(nil as Int?)
                ForEach(0...3, id: \.self) { index in
                    Text(["Без приоритета","Низкий","Средний","Высокий"][index]).tag(Optional(index))
                }
            }
            Divider()
            Picker("Дата", selection: $board.filter.dateField) {
                ForEach(RecordFilter.Field.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.onChange(of: board.filter.dateField) { _, field in
                if field == .completed { board.filter.done = true }
            }
            boundary("С", $board.filter.from)
            boundary("По", $board.filter.through)
            if let lower = board.filter.from, let upper = board.filter.through, upper < lower {
                Text("Конец периода раньше его начала").foregroundStyle(.orange)
            }
        }.padding(16)
    }

    private func boundary(_ label: String, _ day: Binding<Day?>) -> some View {
        HStack {
            Toggle(label, isOn: Binding(get: { day.wrappedValue != nil },
                                        set: { day.wrappedValue = $0 ? board.today : nil }))
            if day.wrappedValue != nil {
                DatePicker(label, selection: Binding(get: { (day.wrappedValue ?? board.today).date },
                                                       set: { day.wrappedValue = Day($0) }), displayedComponents: .date)
                    .labelsHidden()
            }
        }
    }
}

struct TagsPanel: View {
    @Bindable var board: Board
    @State private var name = ""
    @FocusState private var editing: Bool
    private var label: String {
        "#" + name.split(whereSeparator: { $0.isWhitespace || $0 == "#" }).joined(separator: "-")
    }
    private func add() {
        guard label.count > 1 else { return }
        board.data.knownTags = (board.data.knownTags ?? []).union([label])
        name = ""
        editing = false
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Теги").font(.title2)
                Spacer()
                icon("plus", "Создать тег") { editing = true }
                icon("xmark", "Закрыть теги") { board.tagsVisible = false; if board.modal == .tags { board.modal = nil } }
            }.padding(.horizontal, 16).frame(height: 46)
            HStack {
                TextField("Новый тег", text: $name).focused($editing).onSubmit(add).textFieldStyle(.plain)
                    #if os(macOS)
                    .onExitCommand { name = ""; editing = false }
                    #endif
                Button("Добавить", action: add).disabled(label.count < 2)
            }.padding(12).background(Palette.field)
            if let entry = board.current, !entry.deleted {
                Text("Назначить тег · \(entry.title)").lineLimit(1).foregroundStyle(Palette.muted).padding(10)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(board.data.allTags, id: \.self) { tag in
                        HStack {
                            Button {
                                board.tagsVisible = false
                                board.go(.tag(tag))
                            } label: {
                                HStack {
                                    Text(tag)
                                    Spacer()
                                    Text("\(board.data.list(.tag(tag), today: board.today, selected: board.today).count)")
                                        .foregroundStyle(Palette.muted)
                                }.contentShape(Rectangle())
                            }
                            if let entry = board.current, !entry.deleted {
                                TagToggle(entry: board.bindingForTags(entry), tag: tag)
                            }
                        }.padding(.horizontal, 16).frame(height: 36)
                    }
                }
            }
        }.buttonStyle(.plain).background(Palette.sidebar)
    }
}

extension Board {
    func bindingForTags(_ entry: Entry) -> Binding<Entry> {
        Binding(get: { self.current ?? entry }, set: { self.edit($0) })
    }
}

struct TagToggle: View {
    @Binding var entry: Entry
    let tag: String
    var body: some View {
        Button {
            var values = entry.labels ?? []
            if !values.insert(tag).inserted { values.remove(tag) }
            entry.labels = values
        } label: {
            Image(systemName: entry.tags.contains(tag) ? "checkmark.square.fill" : "square")
                .foregroundStyle(Palette.accent)
        }.accessibilityLabel(tag).disabled(entry.tags.contains(tag) && entry.labels?.contains(tag) != true)
    }
}

struct FocusStrip: View {
    @Bindable var board: Board
    var body: some View {
        if board.reviewing, let project = board.activeProject {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Проверка проектов").fontWeight(.medium)
                    if let last = project.reviewed {
                        Text("Последняя \(last.shortText) · Следующая \(last.adding(board.data.settings.reviewDays).shortText)")
                            .font(.caption).foregroundStyle(Palette.muted)
                    } else { Text("Первая проверка").font(.caption).foregroundStyle(Palette.muted) }
                }.lineLimit(1)
                Spacer()
                Button("Проверено") { board.markReviewed() }
                Button("Выйти") { board.reviewing = false }
            }.padding(.horizontal, 14).frame(minHeight: 50).background(Palette.selected)
        } else if let focused = board.project(board.focusProject) {
            HStack {
                Text("Фокус · \(focused.title)")
                Spacer()
                Button("Убрать фокус") { board.focusProject = nil }
            }.padding(.horizontal, 14).frame(height: 34).background(Palette.selected)
        }
    }
}

struct TagChooser: View {
    let board: Board
    @Binding var entry: Entry
    @State private var name = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Новый тег", text: $name).onSubmit(add)
            Button("Назначить тег", action: add).foregroundStyle(Palette.accent)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Set(board.data.allTags).union(entry.tags).sorted(), id: \.self) { tag in
                        HStack {
                            TagToggle(entry: $entry, tag: tag)
                            Text(tag)
                            Spacer()
                        }
                    }
                }
            }
        }.buttonStyle(.plain).padding().frame(width: 220, height: 235)
    }
    private func add() {
        let text = name.split(whereSeparator: { $0 == "#" || $0.isWhitespace }).joined(separator: "-")
        if !text.isEmpty { entry.labels = (entry.labels ?? []).union(["#" + text]); name = "" }
    }
}
