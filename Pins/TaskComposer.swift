#if os(macOS)
import SwiftUI

struct TaskComposer: View {
    @Bindable var board: Board
    @State private var popup = TaskPopupState()
    @State private var initial: Entry?
    @State private var expanded = false
    @State private var centered = false
    @State private var showValidation = false
    @FocusState private var field: Field?
    private enum Field { case title, note }

    var body: some View {
        GeometryReader { area in
            let size = DesktopLayout.taskCard(in: area.size, expanded: expanded)
            ZStack {
                Color.black.opacity(0.5)
                    .onTapGesture { if board.draft == initial { board.cancelTask() } }
                VStack(spacing: 0) {
                    header
                    Palette.divider.frame(height: 1)
                    editor
                        .frame(maxWidth: expanded && centered ? 800 : .infinity)
                    footer
                }
                .frame(width: size.width, height: size.height)
                .background(Palette.canvas, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
                .shadow(color: .black.opacity(0.5), radius: 24, y: 16)
            }
        }
        .task {
            initial = board.draft
            await Task.yield()
            field = .title
        }
        .environment(popup)
        .onKeyPress(.escape) {
            if popup.consumeEscape() { return .handled }
            if board.draft == initial { board.cancelTask() }
            else { field = .title }
            return .handled
        }
        .background {
            Button("Сохранить задачу", action: save).keyboardShortcut(.return, modifiers: .command).hidden()
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            ProjectButton(board: board, entry: $board.draft, header: true)
            Spacer()
            tool(expanded ? "arrow.down.right.and.arrow.up.left" : "viewfinder",
                 expanded ? "Свернуть" : "Развернуть") { expanded.toggle() }
            if expanded {
                tool("arrow.right.and.line.vertical.and.arrow.left", "Текст по центру",
                     selected: centered) { centered.toggle() }
            }
            tool("xmark", "Закрыть") { board.cancelTask() }
        }.padding(.leading, 16).padding(.trailing, 8).frame(height: 44)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                TaskCheck(done: board.draft.done, priority: board.draft.priority) { board.draft.done.toggle() }
                VStack(alignment: .leading, spacing: 4) {
                    TextField("", text: $board.draft.title)
                        .accessibilityLabel("Новая задача")
                        .background(alignment: .leading) {
                            if board.draft.title.isEmpty {
                                Text("Новая задача").foregroundStyle(Palette.muted).allowsHitTesting(false)
                            }
                        }
                        .textFieldStyle(.plain).font(.system(size: 18, weight: .medium))
                        .frame(minHeight: 24).focused($field, equals: .title)
                        .onKeyPress(keys: [.return]) { key in
                            if key.modifiers.contains(.shift) { field = .note }
                            else { save() }
                            return .handled
                        }
                        .onSubmit(save)
                    if showValidation && board.draft.trimmedTitle.isEmpty {
                        Text("Введите название задачи").font(.caption).foregroundStyle(.orange)
                    }
                    if board.dictation {
                        Text("Для диктовки в выбранном поле используйте клавишу микрофона на Mac.")
                            .font(.caption).foregroundStyle(Palette.muted)
                    }
                }
            }.padding(.horizontal, 14).padding(.top, 11)
            TextEditor(text: $board.draft.note)
                .font(.system(size: 14)).scrollContentBackground(.hidden)
                .focused($field, equals: .note).accessibilityLabel("Заметка")
                .overlay(alignment: .topLeading) {
                    if board.draft.note.isEmpty {
                        Text("Напишите что-нибудь…").font(.system(size: 14))
                            .foregroundStyle(Palette.muted).padding(.leading, 5).allowsHitTesting(false)
                    }
                }
                .padding(.leading, 39).padding(.trailing, 14).padding(.top, 12).padding(.bottom, 8)
        }
    }

    private var footer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Menu {
                    Button("К названию") { field = .title }
                    Button("К заметке") { field = .note }
                    Divider()
                    Button(board.draft.done ? "Вернуть в работу" : "Завершить") { board.draft.done.toggle() }
                    Button(board.draft.pinned == true ? "Открепить" : "Закрепить") {
                        board.draft.pinned = board.draft.pinned == true ? nil : true
                    }.keyboardShortcut("0")
                } label: {
                    Image(systemName: "ellipsis").frame(width: 28, height: 28).foregroundStyle(Palette.muted)
                }.menuStyle(.button).buttonStyle(FlatButton()).menuIndicator(.hidden).help("Действия с задачей")
                ParameterRows {
                    TaskParameters(board: board, entry: $board.draft)
                }
            }
            HStack(spacing: 4) {
                Button(board.draft == initial ? "Закрыть" : "Отмена") { board.cancelTask() }
                    .frame(minWidth: 72).background(Palette.field, in: RoundedRectangle(cornerRadius: 4))
                Button("ОК", action: save)
                    .frame(width: 48).background(Palette.accent, in: RoundedRectangle(cornerRadius: 4))
            }.buttonStyle(ConfirmationButton()).fixedSize()
        }
        .padding(.leading, 10).padding(.trailing, 12).padding(.bottom, 12)
    }

    private func save() {
        guard !board.draft.trimmedTitle.isEmpty else {
            showValidation = true
            field = .title
            return
        }
        board.commit()
    }
}

private struct ConfirmationButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14)).foregroundStyle(.white)
            .padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 28)
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}
#endif
