import Foundation
import Observation

enum TaskOption: String, Identifiable {
    case start, deadline, series
    var id: Self { self }
}

enum Panel: String, Identifiable {
    case task, tags, timer, settings, notifications, menu, calendar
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
    init(library: Library) {
        self.library = library
        showDetail = library.data.settings.openDetail
        showDone = library.data.settings.completed
        extended = !library.data.settings.compactTools
    }

    var section = SectionID.today
    var selected: UUID?
    private(set) var inline: Entry?
    var expanded = false
    var noteRequest = 0
    var planDay: Day?
    var calendarMode = CalendarMode.month
    var pendingCheck: UUID?
    var options: TaskOption?

    var stripDays: [Day] {
        let dates = (0..<31).map(today.adding)
        guard let planDay, !dates.contains(planDay) else { return dates }
        return (dates + [planDay]).sorted()
    }
    func choosePlan(_ day: Day?) {
        clearSelection()
        planDay = day
    }
    func jump(to day: Day) {
        go(.calendar)
        date = day.date
        calendarMode = .day
    }

    func openOptions(_ option: TaskOption, for item: Entry) {
        open(item)
        options = option
    }

    func refreshDay(_ now: Date = .now) {
        today = Day(now)
        var updated = data
        updated.advanceSeries(now: now)
        if updated.entries.count != data.entries.count { data = updated }
    }

    func composeChild(of parent: Entry) {
        guard modal == nil, !parent.deleted, data.entries.contains(where: { $0.id == parent.id }) else { return }
        compose()
        draft = Entry(title: "", project: parent.project, parent: parent.id)
    }

    func copyTask(_ entry: Entry) {
        guard modal == nil, !entry.deleted else { return }
        compose()
        draft = entry.copyForNewTask()
        draft.title += " (копия)"
    }

    func startChecklist(in item: Entry) {
        open(item)
        var updated = item
        pendingCheck = updated.addCheck()
        edit(updated)
    }

    func compose(on day: Day, minutes: Int? = nil) {
        guard modal == nil else { return }
        compose()
        draft.schedule(day)
        draft.time = minutes.map { TaskTime(start: $0) }
    }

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
        if section == .habits && !isSearching { editingHabit = Habit(title: ""); return }
        if notebook { composeNote(); return }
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
            item.title = String(item.allText.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(80))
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
        options = nil
        pendingCheck = nil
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
    var timerRunning: Bool { data.clock?.started != nil }
    var tagsVisible = false
    var scope = SearchScope.items
    var filter = RecordFilter()
    var order = ListOrder.manual
    var reversed = false
    var grouping = GroupMode.none
    var reviewing = false
    var creatingProject: Project?
    var editingLane: ProjectLane?
    var laneIndex: Int?
    var editingHabit: Habit?
    var searchRequest = 0
    var previousSection = SectionID.today
    var revealLane: UUID?
    var activeProject: Project? {
        guard case let .project(id) = section, !isSearching else { return nil }
        return project(id)
    }
    var projectBoard: Bool { activeProject?.boardMode == true }
    var notebook: Bool { activeProject?.isBook == true || (section == .notes && !isSearching) }

    func newProject(book: Bool = false, parent: UUID? = nil) {
        clearSelection()
        query = ""
        modal = nil
        planning = false
        creatingProject = Project(title: "", color: data.projects.count % 6, notebook: book, parent: parent)
    }

    func saveProject(_ project: Project) {
        guard !project.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let index = data.projects.firstIndex(where: { $0.id == project.id }) {
            data.projects[index] = project
        } else {
            data.projects.append(project)
            go(.project(project.id))
        }
    }
    func editLane(_ lane: ProjectLane? = nil, at index: Int? = nil) {
        laneIndex = index
        editingLane = lane ?? ProjectLane(title: "")
    }
    func saveLane(_ name: String) {
        guard var project = activeProject, var lane = editingLane else { return }
        lane.title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lane.title.isEmpty else { return }
        if let index = project.columns.firstIndex(where: { $0.id == lane.id }) {
            project.columns[index] = lane
        } else {
            let end = project.columns.count
            project.columns.insert(lane, at: min(laneIndex ?? end, end))
        }
        saveProject(project)
        editingLane = nil
    }
    func composeNote() {
        guard modal == nil, !library.blocked else { return }
        compose()
        draft.standalone = true
        draft.someday = nil
        if section != .calendar { draft.day = nil }
    }
    func composeIn(_ lane: UUID) {
        compose()
        draft.lane = lane
    }
    func searchEverywhere() {
        let previous = query
        go(.search)
        query = previous
        scope = .items
        searchRequest += 1
    }
    func startReview() {
        guard let project = data.projects.filter({ !$0.isBook }).min(by: {
            ($0.reviewed?.date ?? .distantPast) < ($1.reviewed?.date ?? .distantPast)
        }) else { return }
        focusProject = nil
        go(.project(project.id))
        reviewing = true
    }
    func markReviewed() {
        guard var project = activeProject else { return }
        project.reviewed = today
        saveProject(project)
        if data.projects.contains(where: { candidate in
            !candidate.isBook && (candidate.reviewed?.adding(data.settings.reviewDays) ?? today) <= today
        }) { startReview() }
        else { reviewing = false }
    }
    func showTimer(for item: Entry? = nil) {
        var clock = data.activeClock
        if clock.started == nil && clock.accumulated == 0 {
            clock.task = item?.id
            clock.project = item?.project ?? activeProject?.id
            if clock != data.activeClock { data.activeClock = clock }
        }
        modal = .timer
    }

    var focusProject: UUID?
    var extended = true
    var kanban = false
    var planning = false
    var roomForPlanning = false
    var dictation = false

    var isSearching: Bool { section == .search || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var title: String {
        if isSearching { return "Поиск" }
        if section == .plans, let planDay { return planDay.text }
        if case let .project(id) = section { return project(id)?.title ?? section.label }
        return section.label
    }
    func project(_ id: UUID?) -> Project? { data.projects.first { $0.id == id } }
    func items(_ section: SectionID) -> [Entry] {
        data.list(section, today: today, selected: Day(date))
    }
    var visible: [Entry] {
        var rows = data.list(section, today: today, selected: Day(date), search: query, showDone: showDone)
        if section == .plans && !isSearching {
            if let planDay { rows = rows.filter { $0.day == planDay } }
            rows.sort { ($0.time?.start ?? -1) < ($1.time?.start ?? -1) }
        }
        if section == .filters && !isSearching {
            rows = rows.filter { filter.accepts($0, completed: data.completionDates?[$0.id]) }
        }
        if let project = activeProject {
            return (project.sort ?? .manual).arranged(rows, reverse: project.reverse ?? false)
        }
        if order != .manual && !byTitle { return order.arranged(rows, reverse: reversed) }
        guard byTitle || rows.contains(where: { $0.pinned == true }) else { return rows }
        return rows.sorted {
            if ($0.pinned == true) != ($1.pinned == true) { return $0.pinned == true }
            return byTitle && $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }
    var overdue: [Entry] {
        items(.plans).filter { !$0.done && !$0.isNote && ($0.day ?? today) < today }
    }
    var noticeKey: String {
        overdue.map { item in
            item.id.uuidString + "-" + String(Int(item.day?.date.timeIntervalSince1970 ?? 0))
        }.sorted().joined(separator: ",")
    }
    func go(_ destination: SectionID) {
        if section != .search && section != .filters { previousSection = section }
        revealLane = nil
        clearSelection()
        creatingProject = nil
        editingLane = nil
        editingHabit = nil
        reviewing = false
        query = ""
        planDay = nil
        if destination == .calendar || destination == .habits || destination == .filters { planning = false }
        section = destination
        if case .project(let id) = destination, focusProject != nil { focusProject = id }
        modal = nil
    }
    func quickAdd() {
        guard modal == nil else { return }
        compose()
        if data.settings.quickInbox { draft = Entry(title: "") }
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
            case .plans: draft.day = planDay ?? today
            case .project(let id):
                draft.project = id
                if project(id)?.isBook == true { draft.standalone = true }
            case .tag(let tag): draft.labels = [tag]
            case .notes: draft.standalone = true
            default: break
            }
        }
        modal = .task
    }
    func open(_ entry: Entry) {
        finishInline()
        pendingCheck = nil
        options = nil
        selected = entry.id
        #if os(iOS)
        draft = entry
        modal = .task
        #else
        showDetail = true
        if section == .habits && !isSearching, let day = entry.day { jump(to: day); selected = entry.id }
        if !roomForPlanning { planning = false }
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
        if section == .calendar && !isSearching, let day = draft.day { date = day.date }
        if section == .plans && !isSearching && planDay != nil { planDay = draft.day }
        if !visible.contains(where: { $0.id == draft.id }) {
            if draft.isNote { go(draft.project.map(SectionID.project) ?? .notes) }
            else if draft.done { go(.archive) }
            else if draft.deferred { go(.someday) }
            else if let project = draft.project { go(.project(project)) }
            else if let day = draft.day { date = day.date; go(day == today ? .today : .calendar) }
            else { go(.inbox) }
        }
        if !roomForPlanning { planning = false }
        selected = draft.id
    }
}
