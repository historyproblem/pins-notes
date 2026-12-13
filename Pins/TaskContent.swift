import SwiftUI

private enum ContentField: Hashable {
    case note, block(UUID), check(UUID)
}

// Resolve a row by identity on every edit, including focus changes after reordering.
private extension Binding where Value: MutableCollection, Value.Element: Identifiable {
    func row(_ item: Value.Element) -> Binding<Value.Element> {
        Binding<Value.Element>(get: {
            wrappedValue.first { $0.id == item.id } ?? item
        }, set: { newValue in
            if let index = wrappedValue.firstIndex(where: { $0.id == item.id }) {
                wrappedValue[index] = newValue
            }
        })
    }
}

struct TaskContent: View {
    @Binding var entry: Entry
    let noteRequest: Int
    var board: Board?
    @FocusState private var focused: ContentField?
    @State private var chooser = false
    @State private var collapsed = false
    @State private var target: UUID?
    @State private var scrollTarget: ContentField?
    #if os(macOS)
    @Environment(TaskPopupState.self) private var popup: TaskPopupState?
    @State private var menuID = UUID()
    #endif

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    note.id(ContentField.note)
                    ForEach(entry.blocks) { block in
                        blockView(block).id(ContentField.block(block.id))
                    }
                    if !entry.checks.isEmpty {
                        checklist
                    }
                    #if os(macOS)
                    if let board, !board.data.children(of: entry.id).isEmpty {
                        ChildrenList(board: board, parent: entry)
                    }
                    #endif
                    Color.clear.frame(height: 20).contentShape(Rectangle()).onTapGesture { focused = .note }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: noteRequest) { _, _ in select(.note) }
            .onChange(of: entry.checks.map(\.id), initial: true) { before, after in
                if let new = after.first(where: { !before.contains($0) }) {
                    collapsed = false
                    select(.check(new))
                } else if let id = board?.pendingCheck, after.contains(id) {
                    board?.pendingCheck = nil
                    collapsed = false
                    select(.check(id))
                }
            }
            .task(id: scrollTarget) {
                guard let next = scrollTarget else { return }
                proxy.scrollTo(next, anchor: .center)
                await Task.yield()
                guard !Task.isCancelled else { return }
                focused = next
                scrollTarget = nil
            }
        }
        .font(.system(size: 14))
    }

    private func select(_ field: ContentField) {
        scrollTarget = field
    }

    private var note: some View {
        TextField("", text: $entry.note, axis: .vertical)
            .accessibilityLabel("Заметка")
            .textFieldStyle(.plain)
            .focused($focused, equals: .note)
            .background(alignment: .topLeading) {
                if entry.note.isEmpty {
                    Text("Напишите что-нибудь…").foregroundStyle(Palette.muted).allowsHitTesting(false)
                }
            }
            .onChange(of: entry.note) { _, text in
                if focused == .note && (text == "/" || text.hasSuffix("\n/")) {
                    entry.note.removeLast()
                    showChooser()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            .contentShape(Rectangle()).onTapGesture { focused = .note }
            .popover(isPresented: $chooser, arrowEdge: .bottom) {
                BlockPicker { kind in
                    chooser = false
                    if let kind {
                        let block = NoteBlock(kind)
                        entry.blocks.append(block)
                        if kind != .divider && kind != .table { select(.block(block.id)) }
                    } else { select(.check(entry.addCheck())) }
                }
            }
            .onChange(of: chooser) { _, value in
                #if os(macOS)
                if value { popup?.current = menuID }
                else if popup?.current == menuID { popup?.current = nil }
                #endif
            }
            #if os(macOS)
            .onChange(of: popup?.current) { _, id in if id != menuID { chooser = false } }
            #endif
            .contextMenu { Button("Вставить блок…") { showChooser() } }
    }

    private func showChooser() { chooser = true }

    @ViewBuilder private func blockView(_ block: NoteBlock) -> some View {
        let index = entry.blocks.firstIndex { $0.id == block.id } ?? 0
        let value = $entry.blocks.row(block)
        HStack(alignment: .top, spacing: 7) {
            VStack(alignment: .leading, spacing: 6) {
                switch block.kind {
                case .divider: Divider().padding(.vertical, 10)
                case .table: BlockTable(block: value)
                default:
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        switch block.kind {
                        case .bullet: Text("•").foregroundStyle(Palette.accent)
                        case .number: Text("\(number(at: index)).").foregroundStyle(Palette.accent)
                        case .quote: Image(systemName: "quote.opening").foregroundStyle(Palette.accent)
                        case .link: Image(systemName: "link").foregroundStyle(Palette.accent)
                        case .fold, .spoiler:
                            Button { value.folded.wrappedValue.toggle() } label: {
                                Image(systemName: block.folded ? "chevron.right" : "chevron.down")
                                    .foregroundStyle(Palette.accent)
                            }.buttonStyle(.plain).accessibilityLabel(block.folded ? "Раскрыть" : "Свернуть")
                        default: EmptyView()
                        }
                        TextField(block.kind.rawValue, text: value.text, axis: .vertical)
                            .textFieldStyle(.plain).font(font(for: block.kind))
                            .focused($focused, equals: .block(block.id))
                            .onKeyPress(keys: [.return]) { event in
                                guard !event.modifiers.contains(.shift),
                                      block.kind == .number || block.kind == .bullet else { return .ignored }
                                let next = NoteBlock(block.text.isEmpty ? .paragraph : block.kind)
                                entry.blocks.insert(next, at: index + 1)
                                select(.block(next.id))
                                return .handled
                            }
                    }
                    .padding(block.kind == .code ? 9 : 0)
                    .background(block.kind == .code ? Palette.field : .clear, in: RoundedRectangle(cornerRadius: 4))
                    if (block.kind == .fold || block.kind == .spoiler) && !block.folded {
                        TextField("Содержимое", text: value.detail, axis: .vertical)
                            .textFieldStyle(.plain).padding(.leading, 20)
                    }
                    if block.kind == .link {
                        TextField("Адрес ссылки", text: value.detail).textFieldStyle(.plain)
                            .foregroundStyle(Palette.accent).padding(.leading, 22)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Menu {
                Button("Вставить блок…") { showChooser() }
                Button("Выше") { entry.blocks.swapAt(index, index - 1) }.disabled(index == 0)
                Button("Ниже") { entry.blocks.swapAt(index, index + 1) }.disabled(index + 1 >= entry.blocks.count)
                if block.kind != .table && block.kind != .divider && block.detail.isEmpty {
                    Menu("Формат") {
                        ForEach(NoteBlock.Kind.allCases.filter { $0 != .table && $0 != .divider }) { kind in
                            Button(kind.rawValue) { value.kind.wrappedValue = kind }
                        }
                    }
                }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Palette.muted).frame(width: 20, height: 20) }
            .buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            #if os(macOS)
            .menuStyle(.borderlessButton)
            #endif
        }
        .padding(.vertical, 3)
    }

    private func number(at index: Int) -> Int {
        1 + entry.blocks.prefix(index).reversed().prefix { $0.kind == .number }.count
    }

    private func font(for kind: NoteBlock.Kind) -> Font {
        switch kind {
        case .heading: .system(size: 22, weight: .bold)
        case .heading2, .fold: .system(size: 18, weight: .semibold)
        case .heading3: .system(size: 16, weight: .semibold)
        case .code: .system(size: 13, design: .monospaced)
        case .quote: .system(size: 14).italic()
        default: .system(size: 14)
        }
    }

    private var checklist: some View {
        VStack(spacing: 3) {
            HStack(spacing: 8) {
                Button { collapsed.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: collapsed ? "chevron.right" : "list.bullet.rectangle")
                            .frame(width: 20).foregroundStyle(Palette.accent)
                        Text("Чек-лист").fontWeight(.medium)
                        Text("выполнено \(entry.completedChecks) из \(entry.checks.count)")
                            .foregroundStyle(Palette.muted).lineLimit(1)
                    }
                }.buttonStyle(.plain)
                Spacer(minLength: 0)
                Button { collapsed = false; select(.check(entry.addCheck())) } label: {
                    Image(systemName: "plus").frame(width: 22, height: 24).foregroundStyle(Palette.muted)
                }.buttonStyle(.plain).accessibilityLabel("Добавить пункт")
            }.padding(.horizontal, 5).frame(height: 30)
            if !collapsed {
                ForEach(entry.checks) { item in
                    checkRow(item).id(ContentField.check(item.id))
                }
            }
        }
    }

    private func checkRow(_ item: CheckItem) -> some View {
        let value = $entry.checks.row(item)
        let index = entry.checks.firstIndex { $0.id == item.id } ?? 0
        return HStack(spacing: 8) {
            Button { value.done.wrappedValue.toggle() } label: {
                Image(systemName: item.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18)).foregroundStyle(item.done ? Palette.accent : Palette.muted)
            }.buttonStyle(.plain).accessibilityLabel(item.done ? "Снять отметку с пункта \(index + 1)" : "Выполнить пункт \(index + 1)")
            TextField("", text: value.title).accessibilityLabel("Пункт \(index + 1)").textFieldStyle(.plain)
                .focused($focused, equals: .check(item.id)).strikethrough(item.done)
                .foregroundStyle(item.done ? Palette.muted : .white)
                .onSubmit {
                    if item.title.isEmpty { focused = nil }
                    else { select(.check(entry.addCheck(after: item.id))) }
                }
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                .frame(width: 22, height: 24).foregroundStyle(Palette.muted)
                .accessibilityLabel("Переместить пункт")
                .draggable(item.id.uuidString)
        }
        .padding(.horizontal, 6).frame(height: 28)
        .background(focused == .check(item.id) || target == item.id ? Palette.selected : .clear,
                    in: RoundedRectangle(cornerRadius: 4))
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first.flatMap(UUID.init(uuidString:)), entry.checks.contains(where: { $0.id == id }) else { return false }
            entry.moveCheck(id, to: item.id)
            return true
        } isTargeted: { over in target = over ? item.id : nil }
        .contextMenu {
            Button("Выше") { entry.checks.swapAt(index, index - 1) }.disabled(index == 0)
            Button("Ниже") { entry.checks.swapAt(index, index + 1) }.disabled(index + 1 >= entry.checks.count)
        }
    }
}

private struct BlockPicker: View {
    var choose: (NoteBlock.Kind?) -> Void
    @State private var query = ""
    @FocusState private var focus: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let kinds = NoteBlock.Kind.allCases.filter { query.isEmpty || $0.rawValue.localizedStandardContains(query) }
        let checks = query.isEmpty || "Чек-лист".localizedStandardContains(query)
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted)
                TextField("Поиск блоков", text: $query).textFieldStyle(.plain).focused($focus)
                    .onSubmit {
                        if let first = kinds.first { choose(first) }
                        else if checks { choose(nil) }
                    }
            }.frame(height: 28).padding(.horizontal, 8)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if checks { option("Чек-лист", "checklist", nil) }
                    ForEach(kinds) { kind in option(kind.rawValue, kind.symbol, kind) }
                    if !checks && kinds.isEmpty { Text("Ничего не найдено").foregroundStyle(Palette.muted).padding(8) }
                }
            }
        }.padding(8).frame(width: 268, height: 310).task { focus = true }
            .presentationCompactAdaptation(.popover)
    }

    private func option(_ title: String, _ icon: String, _ kind: NoteBlock.Kind?) -> some View {
        Button { choose(kind) } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 22).foregroundStyle(Palette.muted)
                Text(title)
                Spacer()
            }.padding(.horizontal, 8).frame(height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct BlockTable: View {
    @Binding var block: NoteBlock

    var body: some View {
        let cells = Binding(get: { block.cells ?? [] }, set: { block.cells = $0 })
        if block.cells != nil {
            VStack(alignment: .leading, spacing: 4) {
                ScrollView(.horizontal) {
                    VStack(spacing: 1) {
                        ForEach(cells.wrappedValue.indices, id: \.self) { row in
                            HStack(spacing: 1) {
                                ForEach(cells.wrappedValue[row].indices, id: \.self) { col in
                                    TextField("", text: cells[row][col]).textFieldStyle(.plain)
                                        .accessibilityLabel("Ячейка \(row + 1), \(col + 1)")
                                        .padding(6).frame(width: 110).background(Palette.field)
                                }
                            }
                        }
                    }.padding(1).background(Palette.divider)
                }
                HStack {
                    Button("+ Строка") { cells.wrappedValue.append(Array(repeating: "", count: cells.wrappedValue.first?.count ?? 2)) }
                    Button("+ Столбец") {
                        var rows = cells.wrappedValue
                        for index in rows.indices { rows[index].append("") }
                        cells.wrappedValue = rows
                    }
                }.buttonStyle(.plain).font(.caption).foregroundStyle(Palette.accent)
            }
        }
    }
}
