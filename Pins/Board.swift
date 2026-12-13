import Foundation
import Observation

enum Panel: String, Identifiable {
    case task, project, habit, timer, settings, notifications, menu, calendar
    var id: Self { self }
}

@Observable
final class Library {
    private let url: URL
    private(set) var blocked = false
    var issue: String?
    var data: Planner {
        didSet {
            guard !blocked else { return }
            do { try data.write(to: url) }
            catch { issue = "Не удалось сохранить изменения. " + error.localizedDescription }
        }
    }
    static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "com.historyproblem.pinsnotes")
            .appending(path: "planner.json")
    }

    init(url: URL = Library.defaultURL) {
        self.url = url
        do { data = try Planner.load(from: url) }
        catch {
            data = Planner()
            blocked = true
            issue = "Не удалось открыть данные. Запись заблокирована для защиты файла. " + error.localizedDescription
        }
    }
}

@Observable
final class Board {
    let library: Library
    var data: Planner {
        get { library.data }
        set { library.data = newValue }
    }
    init(library: Library) { self.library = library }

    var section = SectionID.today
    var selected: UUID?
    private(set) var inline: Entry?
    var expanded = false
    var noteRequest = 0

    var current: Entry? {
        guard let selected else { return nil }
        if let inline, inline.id == selected { return inline }
        return data.entries.first { $0.id == selected }
    }

    func edit(_ item: Entry) {
        guard item.id == selected, !item.deleted else { return }
        if item.id == inline?.id {
            inline = item
        } else if !item.trimmedTitle.isEmpty {
            data.save(item)
        }
    }

    func createInList() {
        guard modal == nil && !library.blocked else { return }
        #if os(macOS)
        guard showDetail, !isSearching, section == .inbox || (section == .today && !kanban) else {
            compose()
            return
        }
        finishInline()
        planning = false
        expanded = false
        let item = Entry(title: "", day: section == .today ? today : nil)
        inline = item
        selected = item.id
        #else
        compose()
        #endif
    }

    // A draft is shared by the list and inspector. Only one place inserts it.
    func finishInline() {
        guard var item = inline else { return }
        inline = nil
        item.title = item.trimmedTitle
        if item.title.isEmpty {
            item.title = String(item.note.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80))
        }
        if item.title.isEmpty {
            selected = nil
            expanded = false
        } else {
            data.save(item)
        }
    }

    func clearSelection() {
        finishInline()
        selected = nil
        expanded = false
    }

    func focusNote() {
        planning = false
        showDetail = true
        noteRequest += 1
    }

    var query = "" {
        willSet { if newValue != query { clearSelection() } }
    }
    var showDetail = true
    var showSidebar = true
    var showDone = false
    var byTitle = false
    var date = Date()
    var today = Day(.now)
    var modal: Panel? {
        willSet { if newValue != nil { finishInline() } }
    }
    var draft = Entry(title: "")
    var timerEnd: Date?

    var focusProject: UUID?
    var extended = true
    var kanban = false
    var planning = false
    var dictation = false

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var title: String {
        if isSearching { return "Поиск" }
        if case let .project(id) = section { return project(id)?.title ?? section.label }
        return section.label
    }
    func project(_ id: UUID?) -> Project? { data.projects.first { $0.id == id } }
    func items(_ section: SectionID) -> [Entry] {
        data.list(section, today: today, selected: Day(date))
    }
    var visible: [Entry] {
        let rows = data.list(section, today: today, selected: Day(date), search: query, showDone: showDone)
        guard byTitle || rows.contains(where: { $0.pinned == true }) else { return rows }
        return rows.sorted {
            if ($0.pinned == true) != ($1.pinned == true) { return $0.pinned == true }
            return byTitle && $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
    var overdue: [Entry] {
        items(.plans).filter { ($0.day ?? today) < today }
    }
    func go(_ destination: SectionID) {
        clearSelection()
        query = ""
        section = destination
        if case .project(let id) = destination, focusProject != nil { focusProject = id }
        modal = nil
    }
    func compose() {
        guard modal == nil, !library.blocked else { return }
        finishInline()
        expanded = false
        dictation = false
        draft = Entry(title: "")
        if !isSearching {
            switch section {
            case .today, .unassigned: draft.day = today
            case .someday: draft.someday = true
            case .calendar: draft.day = Day(date)
            case .plans: draft.day = today
            case .project(let id): draft.project = id
            default: break
            }
        }
        modal = .task
    }
    func open(_ entry: Entry) {
        finishInline()
        selected = entry.id
        #if os(iOS)
        draft = entry
        modal = .task
        #else
        showDetail = true
        planning = false
        #endif
    }
    func cancelTask() {
        guard modal == .task else { return }
        modal = nil
        dictation = false
        draft = Entry(title: "")
    }

    func commit() {
        guard modal == .task, !library.blocked, !draft.deleted else { return }
        draft.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.title.isEmpty else { return }
        data.save(draft)
        dictation = false
        modal = nil
        if !visible.contains(where: { $0.id == draft.id }) {
            if draft.done { go(.archive) }
            else if draft.deferred { go(.someday) }
            else if let project = draft.project { go(.project(project)) }
            else if let day = draft.day { date = day.date; go(day == today ? .today : .calendar) }
            else { go(.inbox) }
        }
        selected = draft.id
    }
}
