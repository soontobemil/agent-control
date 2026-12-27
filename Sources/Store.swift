import AppKit
import SwiftUI
import UserNotifications

enum Page: String, CaseIterable, Identifiable {
    case sessions = "Projects"
    case system = "System Usage"
    case pickle = "Pickle"
    case working = "Active"
    case attention = "Needs Input"
    case codex = "Codex"
    case claude = "Claude"
    case children = "Subagents"
    case aside = "Aside"
    case previews = "Previews"
    case docker = "Docker"
    case jobs = "Build Queue"
    case settings = "Settings"
    var id: String { rawValue }
    var isSession: Bool {
        self != .system && self != .pickle && self != .aside && self != .previews && self != .docker && self != .jobs
            && self != .settings
    }
    var icon: String {
        switch self {
        case .sessions: return "folder"
        case .system: return "gauge.with.dots.needle.67percent"
        case .pickle: return "app"
        case .working: return "play.circle"
        case .attention: return "hand.raised"
        case .children: return "arrow.triangle.branch"
        case .codex: return "terminal"
        case .claude: return "sun.max"
        case .aside: return "macwindow"
        case .previews: return "server.rack"
        case .docker: return "shippingbox"
        case .jobs: return "hammer"
        case .settings: return "gearshape"
        }
    }
    func includes(_ s: Session) -> Bool {
        if s.isChild && self != .working && self != .attention { return self == .children }
        switch self {
        case .working: return s.active
        case .attention: return s.phase == .attention
        case .codex, .claude: return s.provider == rawValue
        case .sessions: return true
        default: return false
        }
    }
}
enum ProjectSort: String, CaseIterable {
    case standard = "Default order"
    case cpu = "Highest CPU"
    case memory = "Most memory"
}
enum ProjectScope: String, CaseIterable {
    case all = "All"
    case active = "Active"
    case waiting = "Needs input"
    func includes(_ s: Session) -> Bool {
        switch self {
        case .all: return true
        case .active: return s.active
        case .waiting: return s.phase == .attention
        }
    }
}
// Worker counters use 100% for one logical CPU. Host ticks already use the whole Mac.
// Keep the original counters for sorting, aggregation, and idle/build safety checks.
struct CPUUsage {
    static let logicalCPUs = max(1, ProcessInfo.processInfo.processorCount)
    let raw: Double
    let mac: Double
    let cores: Int

    init(raw: Double, cores: Int = logicalCPUs) {
        self.cores = max(1, cores)
        self.raw = max(0, raw)
        mac = min(100, self.raw / Double(self.cores))
    }

    init(system: Double, cores: Int = logicalCPUs) {
        self.cores = max(1, cores)
        mac = min(100, max(0, system))
        raw = mac * Double(self.cores)
    }

    // Match the tenths people see in the column, even at a filter boundary.
    var displayedMac: Double { (mac * 10).rounded() / 10 }
    private func percent(_ value: Double) -> String {
        if value > 0 && value < 0.05 { return "<0.1%" }
        return String(format: "%.1f%%", (value * 10).rounded() / 10)
    }
    var macText: String { percent(mac) }
    var rawText: String {
        let value = percent(raw)
        return bilingual("\(value) raw", "코어 \(value)")
    }
    var summary: String { "\(macText) · \(rawText)" }
    var detail: String {
        let used = String(format: "%.2f", raw / 100)
        return bilingual(
            "\(macText) of this Mac · \(rawText) · \(used) of \(cores) logical cores. 100% raw is one core.",
            "Mac 전체 \(macText) · \(rawText) · 논리 코어 \(cores)개 중 \(used)개 사용. 코어 100%는 코어 1개입니다.")
    }
}

struct ProjectFilter: Equatable {
    var scope: ProjectScope = .all
    var cpu = false, memory = false, requireAll = false
    var cpuMinimum = 0.1
    var memoryMB = 0
    var sort: ProjectSort = .standard
    var ascending = false
    var enabled: Bool { scope != .all || cpu || memory }
    var focused: Bool { enabled }
    var cpuLabel: String { bilingual("Mac CPU ≥ ", "Mac 전체 CPU ≥ ") + String(format: "%g%%", cpuMinimum) }
    var memoryLabel: String {
        memoryMB == 0 ? ui("Memory > 0") : ui("Memory ≥ ") + sizeText(UInt64(memoryMB) * 1_048_576)
    }
    func resources(_ percent: Double, _ ram: UInt64) -> Bool {
        guard cpu || memory else { return true }
        let busy = cpu && CPUUsage(raw: percent).displayedMac >= cpuMinimum
        let resident = ram > 0 && ram >= UInt64(memoryMB) * 1_048_576
        if requireAll { return (!cpu || busy) && (!memory || resident) }
        return (cpu && busy) || (memory && resident)
    }
    func matches(_ s: Session) -> Bool {
        scope.includes(s) && resources(s.cpu, s.ram)
    }
    func matches(_ app: PickleActivity) -> Bool {
        scope == .all && (!enabled || (app.running && resources(app.cpu, app.ram)))
    }
}

// Keep only measured sessions. Names, paths and samples never go to disk.
struct SessionMemory {
    struct Point {
        let time: Date
        let bytes: UInt64
    }
    private(set) var points = [String: [Point]]()
    mutating func record(_ sample: Sample) {
        let live = sample.sessions.filter { !$0.workers.isEmpty }
        let ids = Set(live.map(\.id))
        for key in points.keys where !ids.contains(key) { points[key] = nil }
        for session in live {
            let now = sample.stamp
            let point = Point(time: now, bytes: session.ram)
            var series = points.removeValue(forKey: session.id) ?? []
            if let previous = series.last, now.timeIntervalSince(previous.time) < 0 { series.removeAll() }
            series.removeAll { now.timeIntervalSince($0.time) > 1800 }
            // Coalesce refreshes in ten-second buckets without losing the current reading.
            if let last = series.last,
                floor(last.time.timeIntervalSince1970 / 10) == floor(now.timeIntervalSince1970 / 10)
            {
                series.removeLast()
            }
            series.append(point)
            points[session.id] = series
        }
    }
}

// Navigation stores presentation state only. Live processes, actions, and preferences
// other than the selected layout are never replayed by Back or Forward.
struct PageOptions {
    var projectFilter = ProjectFilter(sort: .memory)
    var filteredDisclosure = [String: Bool]()
    var sessionOrder = [KeyPathComparator<Session>]()
    var previewOrder = [KeyPathComparator(\Worker.ram, order: .reverse)]
    var asideSelection = Set<String>(), asideCollapsed = Set<String>()
    var asideActive = false
    var dockerCategory = 0
    var dockerContainer: String?, dockerImage: String?
    var treeAnchor: String?
    var usageExpanded = Set<String>()
    var usageSort = ProjectSort.cpu
    var usageAscending = false
}
private struct Visit {
    let page: Page
    let query: String
    let tree: Bool, activeOnly: Bool, onlyQuiet: Bool, inspector: Bool
    let selection: String?, previewID: String?
    let expanded: Set<String>, collapsed: Set<String>
    var options: PageOptions
}
final class Store: ObservableObject {
    @Published var language = Language.current {
        didSet {
            cachedUsage = nil
            UserDefaults.standard.set(language.rawValue, forKey: "interfaceLanguage")
        }
    }
    @Published var options = PageOptions() {
        didSet { if oldValue.projectFilter != options.projectFilter { cachedForest = nil } }
    }
    @Published private var past = [Visit]()
    @Published private var future = [Visit]()
    var backPage: Page? { past.last?.page }
    var forwardPage: Page? { future.last?.page }
    @Published var page: Page = .sessions { didSet { cachedForest = nil } }
    @Published var tree = (UserDefaults.standard.object(forKey: "hierarchy") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(tree, forKey: "hierarchy") }
    }
    @Published var zoom = (UserDefaults.standard.object(forKey: "zoomPercent") as? Int) ?? 100 {
        didSet { UserDefaults.standard.set(zoom, forKey: "zoomPercent") }
    }
    var scale: CGFloat { CGFloat(min(150, max(80, zoom))) / 100 }
    func changeZoom(_ d: Int) {
        let amount = d == 0 ? 100 : min(150, max(80, zoom + d))
        withAnimation(
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeInOut(duration: 0.18)
        ) {
            zoom = amount
        }
    }
    @Published var tabData = AsideSnapshot()
    @Published var tabBusy = false
    @Published var tabMessage = ""
    @Published var assigned =
        UserDefaults.standard.dictionary(forKey: "tabLinks") as? [String: String] ?? [:]
    {
        didSet { UserDefaults.standard.set(assigned, forKey: "tabLinks") }
    }
    @Published var projectLinks =
        (try? JSONDecoder().decode(
            [String: ProjectRef].self, from: UserDefaults.standard.data(forKey: "projectLinks") ?? Data()))
        ?? [:]
    {
        didSet {
            cachedForest = nil
            cachedUsage = nil
            if let data = try? JSONEncoder().encode(projectLinks) {
                UserDefaults.standard.set(data, forKey: "projectLinks")
            }
        }
    }
    @Published var ask: AskSnapshot?
    @Published var renaming: Session?
    private var taskNames =
        UserDefaults.standard.dictionary(forKey: "taskNames") as? [String: String] ?? [:]
    private func applyNames(_ rows: inout [Session]) {
        for i in rows.indices { rows[i].localName = taskNames[rows[i].id] ?? "" }
        Sampler.markRepeats(&rows)
    }
    func rename(_ s: Session, to title: String?) {
        taskNames[s.id] = title
        UserDefaults.standard.set(taskNames, forKey: "taskNames")
        var updated = sample.sessions
        applyNames(&updated)
        sample.sessions = updated
        renaming = nil
    }
    func root(of s: Session) -> Session {
        var row = s
        var seen = Set<String>()
        while !row.parent.isEmpty, seen.insert(row.id).inserted,
            let parent = sample.sessions.first(where: { $0.id == row.parent })
        { row = parent }
        return row
    }
    func project(of s: Session) -> ProjectRef {
        let parent = root(of: s)
        return projectLinks[parent.id] ?? parent.automaticProject ?? .unassigned
    }
    @Published var movingID: String?
    var projectFilter: ProjectFilter { page == .sessions ? options.projectFilter : ProjectFilter() }
    // Toolbar, inspector and rows share one projection of the current sample.
    private var cachedForest: SessionForest?
    var forest: SessionForest {
        if let cachedForest { return cachedForest }
        let result = SessionForest(
            sample.sessions, page: page, activeOnly: activeOnly, query: query, links: projectLinks,
            pickle: sample.pickle, filter: projectFilter)
        cachedForest = result
        return result
    }
    var scopeCounts: [ProjectScope: Int] {
        var base = projectFilter
        base.scope = .all
        var counts = [ProjectScope: Int]()
        let matches: [Session]
        if query.isEmpty {
            matches = sample.sessions.filter(base.matches)
        } else if tree {
            let unscoped = SessionForest(
                sample.sessions, page: .sessions, activeOnly: false, query: query, links: projectLinks,
                filter: base)
            matches = sample.sessions.filter { unscoped.matches.contains($0.id) }
        } else {
            matches = sample.sessions.filter { s in
                base.matches(s)
                    && (query.isEmpty
                        || (s.searchText + " " + project(of: s).name).localizedCaseInsensitiveContains(query))
            }
        }
        for mode in ProjectScope.allCases { counts[mode] = matches.filter(mode.includes).count }
        return counts
    }
    var projectChoices: [ProjectRef] {
        var byID = [String: ProjectRef]()
        for item in projectLinks.values { byID[item.id] = item }
        for s in sample.conversations {
            if let item = s.sourceProject { byID[item.id] = item }
            if let item = s.suggestedProject { byID[item.id] = item }
        }
        return byID.values.filter { $0 != .unassigned }.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
    func move(_ id: String, to ref: ProjectRef?) {
        projectLinks[id] = ref
        if let ref {
            setExpanded(ref.id, true)
            if let s = sample.sessions.first(where: { $0.id == id }), !s.active {
                setExpanded("other:" + ref.id, true)
            }
            toast(
                bilingual(
                    "Moved to " + ref.name + " in Agent Control", "Agent Control에서 \(ref.name) 그룹으로 이동했습니다."))
        } else {
            toast(ui("Restored automatic grouping"))
        }
        movingID = nil
    }
    func setExpanded(_ id: String, _ value: Bool) {
        if projectFilter.focused {
            options.filteredDisclosure[id] = value
            return
        }
        if value {
            expanded.insert(id)
            collapsed.remove(id)
        } else {
            expanded.remove(id)
            collapsed.insert(id)
        }
    }
    func isExpanded(_ id: String, default initial: Bool) -> Bool {
        if projectFilter.focused { return options.filteredDisclosure[id] ?? initial }
        return expanded.contains(id) || (initial && !collapsed.contains(id))
    }
    func openPickle() {
        guard
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: PickleActivity.bundleID)
        else {
            toast(ui("Pickle isn’t installed on this Mac."))
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] app, error in
            DispatchQueue.main.async {
                if app == nil { self?.toast(ui("Couldn’t open Pickle.")) }
                self?.refresh()
            }
        }
    }
    @Published var collapsed = Set<String>()
    @Published var expanded = Set<String>()
    @Published var activeOnly = false { didSet { cachedForest = nil } }
    @Published var sample = Sample() {
        didSet {
            cachedForest = nil
            cachedUsage = nil
        }
    }
    private var cachedUsage: UsageTree?
    var usageTree: UsageTree {
        if let cachedUsage { return cachedUsage }
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let names = Dictionary(apps.map { ($0.processIdentifier, $0.localizedName ?? "") },
                               uniquingKeysWith: { a, _ in a })
        let result = UsageTree(sample, links: projectLinks, apps: names)
        cachedUsage = result
        return result
    }
    @Published var dock = DockerState()
    @Published var selection: String?
    @Published var query = "" { didSet { cachedForest = nil } }
    @Published var showInspector = true
    var sessionMemory = SessionMemory()
    @Published var previewID: String?
    @Published var onlyQuiet = false
    @Published var deletion: SessionDeletion?
    @Published private(set) var deletionBusy = false
    @Published var confirm: Action?
    @Published var note: String?
    @Published var jobs = [Job]()
    @Published var scheduled = [String: Date]()
    @Published var rules = [String: Date]()
    @Published var scanning = false
    @Published var dockerBusy = false
    @Published var databaseChecks = [String: (Int, Date)]()
    @Published var paused = false
    @Published var cpu = [Double]()
    @Published var memory = [Double]()
    @Published var concurrency = [Double]()
    @Published var limit = max(1, UserDefaults.standard.integer(forKey: "parallel")) {
        didSet { UserDefaults.standard.set(limit, forKey: "parallel") }
    }
    @Published var hold = UserDefaults.standard.object(forKey: "hold") as? Bool ?? true {
        didSet { UserDefaults.standard.set(hold, forKey: "hold") }
    }
    @Published var alerts = UserDefaults.standard.bool(forKey: "alerts") {
        didSet { UserDefaults.standard.set(alerts, forKey: "alerts") }
    }
    @Published var interval = max(4, UserDefaults.standard.integer(forKey: "refresh")) {
        didSet { UserDefaults.standard.set(interval, forKey: "refresh") }
    }
    private var timer: Timer?, lastDocker = Date.distantPast, lastTick = Date.distantPast
    private let sampler = Sampler()
    private let work = DispatchQueue(label: "AgentControl.read", qos: .utility)
    private var processes = [UUID: Process]()
    private var restarts = [Int32: (Worker, Date)]()
    private var toastTimer: DispatchWorkItem?
    var selected: Session? {
        guard page.isSession else { return nil }
        if tree {
            return OutlineRow.selected(in: OutlineRow.rows(forest, store: self), id: selection)
        }
        let list = visible
        return list.first { $0.id == selection } ?? list.sorted(using: options.sessionOrder).first
    }
    func setScope(_ scope: ProjectScope) {
        guard scope != projectFilter.scope else { return }
        remember()
        options.projectFilter.scope = scope
        options.filteredDisclosure.removeAll()
        selection = nil
        options.treeAnchor = nil
    }
    func sortProjects(_ key: ProjectSort) {
        remember()
        options.projectFilter.ascending = projectFilter.sort == key && !projectFilter.ascending
        options.projectFilter.sort = key
        selection = nil
        options.treeAnchor = nil
    }
    var visible: [Session] {
        let filter = projectFilter
        return sample.sessions.filter { s in
            (page == .sessions || page.includes(s)) && filter.matches(s) && (!activeOnly || s.active)
                && (query.isEmpty
                    || (s.searchText + " " + project(of: s).name)
                        .localizedCaseInsensitiveContains(query))
        }
    }
    var queueHold: String? {
        guard jobs.contains(where: { $0.status == "Queued" }) else { return nil }
        if paused { return ui("Monitoring is paused. Resume to launch queued work.") }
        if processes.count >= limit { return ui("Waiting for a running job to finish.") }
        if hold && sample.pressure == 4 { return ui("Waiting for critical memory pressure to clear.") }
        if hold && sample.busyWorkers >= limit {
            return bilingual(
                "Waiting for active workers to drop below \(limit).",
                "작업 중인 프로세스 수가 \(limit)개 미만이 되기를 기다립니다.")
        }
        return nil
    }
    private func visit(anchor: String? = nil) -> Visit {
        var saved = options
        if let anchor { saved.treeAnchor = anchor }
        let current = showInspector && page.isSession ? selected?.id ?? selection : selection
        return Visit(
            page: page, query: query, tree: tree, activeOnly: activeOnly, onlyQuiet: onlyQuiet,
            inspector: showInspector, selection: current, previewID: previewID, expanded: expanded,
            collapsed: collapsed, options: saved)
    }
    private func remember(anchor: String? = nil) {
        past.append(visit(anchor: anchor))
        if past.count > 50 { past.removeFirst() }
        future.removeAll()
    }
    func goBack() {
        guard let target = past.popLast() else { return }
        future.append(visit())
        restore(target)
    }
    func goForward() {
        guard let target = future.popLast() else { return }
        past.append(visit())
        restore(target)
    }
    private func restore(_ target: Visit) {
        page = target.page
        options = target.options
        query = target.query
        if tree != target.tree { tree = target.tree }
        activeOnly = target.activeOnly
        onlyQuiet = target.onlyQuiet
        selection = target.selection
        previewID = target.previewID
        expanded = target.expanded
        collapsed = target.collapsed
        showInspector = target.inspector && target.page.isSession
        if showInspector, let wanted = target.selection, selected?.id != wanted {
            showInspector = false
            selection = nil
            toast(ui("The previous session is no longer in this view."))
        }
        refreshPage()
    }
    private func refreshPage() {
        if page == .system && !paused { refresh() }
        if page == .aside { refreshTabs() }
        if page == .docker { refreshDocker() }
    }
    func go(_ p: Page, from anchor: String? = nil) {
        if page != p {
            remember(anchor: anchor)
            options = PageOptions()
            page = p
            showInspector = p == .sessions
        }
        if p == .sessions {
            if !tree { tree = true }
            options.projectFilter = ProjectFilter(sort: .memory)
            options.filteredDisclosure.removeAll()
        }
        selection = nil
        query = ""
        onlyQuiet = false
        activeOnly = false
        if p == .previews { previewID = sample.servers.first?.id }
        refreshPage()
    }
    func inspect(_ s: Session) {
        if !page.isSession
            || (!(tree && forest.matches.contains(s.id)) && !visible.contains(where: { $0.id == s.id }))
        {
            go(.sessions)
        } else if showInspector, let previous = selected, previous.id != s.id {
            remember(anchor: previous.id)
        }
        if tree {
            let projectID = project(of: s).id
            setExpanded(projectID, true)
            if !root(of: s).active { setExpanded("other:" + projectID, true) }
            var current = s
            var seen = Set<String>()
            while !current.parent.isEmpty, seen.insert(current.id).inserted,
                let parent = sample.sessions.first(where: { $0.id == current.parent })
            {
                setExpanded(parent.id, true)
                current = parent
            }
            options.treeAnchor = s.id
        }
        selection = s.id
        showInspector = true
    }
    func review(_ w: Worker, from anchor: String? = nil) {
        go(.previews, from: anchor)
        previewID = w.id
    }
    func open(_ s: Session) {
        selection = s.id
        if s.provider == "Claude" { inspect(s) }
        if let link = s.route {
            guard NSWorkspace.shared.open(link) else {
                toast(
                    bilingual(
                        "Couldn’t open \(s.provider). Use Copy Session ID to resume manually.",
                        "\(s.provider)을 열 수 없습니다. 세션 ID를 복사해 직접 재개하세요."))
                return
            }
            return
        }
        guard s.provider == "Claude", UUID(uuidString: s.id) != nil,
            let cli = [
                "/opt/homebrew/bin/claude", "/usr/local/bin/claude", home.path + "/.local/bin/claude",
            ]
            .first(where: fm.isExecutableFile(atPath:))
        else {
            toast(ui("No app is available for this session. Use Copy Session ID to resume manually."))
            return
        }
        // Claude requires terminal descriptors for --desktop. Never substitute the last session.
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: cli)
            p.arguments = ["--desktop", "--resume", s.id]
            p.currentDirectoryURL = s.cwd.hasPrefix("/") ? URL(fileURLWithPath: s.cwd) : home
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
            p.environment = env
            var master: Int32 = -1
            var slave: Int32 = -1
            guard openpty(&master, &slave, nil, nil, nil) == 0 else {
                DispatchQueue.main.async {
                    self.toast(ui("Claude needs a terminal. The exact session is selected here."))
                }
                return
            }
            let terminal = FileHandle(fileDescriptor: slave, closeOnDealloc: true)
            defer {
                close(master)
                try? terminal.close()
            }
            p.standardInput = terminal
            p.standardOutput = terminal
            p.standardError = terminal
            do {
                try p.run()
                DispatchQueue.global().asyncAfter(deadline: .now() + 10) {
                    if p.isRunning { p.terminate() }
                }
                p.waitUntilExit()
                if p.terminationStatus == 0 { return }
            } catch {}
            DispatchQueue.main.async {
                self.toast(
                    ui(
                        "Couldn’t resume in Claude Desktop. Check Claude CLI sign-in. This session’s activity is open here."
                    )
                )
            }
        }
    }
    func requestDelete(_ s: Session) {
        guard !deletionBusy, deletion == nil else { return }
        deletionBusy = true
        work.async {
            let result = Result { try SessionDeletion.prepare(s) }
            DispatchQueue.main.async {
                self.deletionBusy = false
                switch result {
                case .success(let plan): self.deletion = plan
                case .failure(let error): self.toast(error.localizedDescription)
                }
            }
        }
    }
    func deleteConfirmed(_ plan: SessionDeletion) {
        guard !deletionBusy, deletion?.id == plan.id, !plan.hasActiveWork(sample) else { return }
        deletionBusy = true
        deletion = nil
        work.async {
            let result = Result { try plan.execute(Sampler().sample()) }
            self.sampler.invalidateSessions()
            DispatchQueue.main.async {
                self.deletionBusy = false
                switch result {
                case .success:
                    let ids = plan.affected
                    if let selected = self.selected, ids.contains(selected.id) {
                        self.selection = nil
                        self.showInspector = false
                    }
                    self.sample.sessions.removeAll {
                        $0.provider == plan.session.provider && ids.contains($0.id)
                    }
                    self.assigned = self.assigned.filter { !ids.contains($0.value) }
                    self.tabData.detected = self.tabData.detected.filter { !ids.contains($0.value) }
                    self.projectLinks = self.projectLinks.filter { !ids.contains($0.key) }
                    self.taskNames = self.taskNames.filter { !ids.contains($0.key) }
                    UserDefaults.standard.set(self.taskNames, forKey: "taskNames")
                    self.toast(
                        plan.permanent
                            ? ui("Deleted the original Codex session.")
                            : ui("Moved the Claude Code session to Trash."))
                case .failure(let error): self.toast(error.localizedDescription)
                }
                self.refresh()
            }
        }
    }
    func copyLink(_ url: URL) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        toast(ui("Copied session link"))
    }
    func copyID(_ s: Session) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s.id, forType: .string)
        toast(ui("Copied session ID"))
    }
    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self, !self.paused else { return }
            let visible = NSApp.windows.contains {
                $0.isVisible && !$0.isMiniaturized && $0.contentView != nil && $0.canBecomeMain
            }
            if Date().timeIntervalSince(self.lastTick)
                >= Double(visible ? self.interval : max(10, self.interval))
            {
                self.refresh()
            }
            if self.page == .docker && visible && Date().timeIntervalSince(self.lastDocker) > 35 {
                self.refreshDocker()
            }
        }
    }
    func refresh() {
        guard !scanning else { return }
        scanning = true
        lastTick = Date()
        let services = page == .system
        work.async { [weak self] in
            guard let self = self else { return }
            let fresh = self.sampler.sample(includeServices: services)
            DispatchQueue.main.async { self.accept(fresh) }
        }
    }
    func refreshDocker() {
        guard !dockerBusy else { return }
        dockerBusy = true
        lastDocker = Date()
        DispatchQueue.global(qos: .utility).async {
            let data = Docker.read()
            DispatchQueue.main.async {
                self.dock = data
                self.dockerBusy = false
            }
        }
    }
    func accept(_ fresh: Sample) {
        var s = fresh
        applyNames(&s.sessions)
        scanning = false
        if sample.stamp != .distantPast {
            cpu = Array((cpu + [s.cpu]).suffix(60))
            memory = Array((memory + [100 * Double(s.used) / max(1, Double(s.total))]).suffix(60))
            concurrency = Array((concurrency + [Double(s.working)]).suffix(60))
            if alerts {
                for a in s.conversations where a.phase == .ready || a.phase == .attention {
                    if sample.sessions.first(where: { $0.id == a.id })?.phase == .working {
                        notify(
                            bilingual("Session · \(a.phase.rawValue)", "세션 · \(ui(a.phase.rawValue))"),
                            a.displayName)
                    }
                }
            }
        }
        let first = sample.stamp == .distantPast
        let gap = Date().timeIntervalSince(sample.stamp)
        sessionMemory.record(s)
        sample = s
        if first && AsideBrowser.running { refreshTabs() }
        for (port, record) in restarts {
            if s.servers.contains(where: {
                $0.port == port && $0.born != record.0.born && $0.cwd == record.0.cwd
            }) {
                toast(bilingual("Verified a new server on :\(port)", "포트 \(port)에서 새 서버를 확인했습니다."))
                restarts[port] = nil
            } else if Date().timeIntervalSince(record.1) > 40 {
                toast(
                    bilingual(
                        "No restart verified on :\(port). Check the project terminal.",
                        "포트 \(port)에서 재시작을 확인하지 못했습니다. 프로젝트 터미널을 확인하세요."))
                restarts[port] = nil
            }
        }
        guard !paused else { return }
        for (id, since) in scheduled {
            guard let w = s.servers.first(where: { $0.id == id }) else {
                scheduled[id] = nil
                continue
            }
            guard gap < 45, !s.activeOwner(in: w.cwd), Safety.readyToReload(w, among: s.servers),
                Safety.config(w) != nil
            else {
                scheduled[id] = Date.distantFuture
                continue
            }
            if since == Date.distantFuture {
                scheduled[id] = Date()
                continue
            }
            if Date().timeIntervalSince(since) >= 120 {
                scheduled[id] = nil
                do { try requestReload(w) } catch { toast(error.localizedDescription) }
            }
        }
        for (id, since) in rules {
            guard let w = s.servers.first(where: { $0.id == id }) else {
                rules[id] = nil
                continue
            }
            guard gap < 45, Safety.eligible(w, session: s.sessions.first(where: { $0.id == w.owner })),
                !s.sessions.contains(where: { $0.active && $0.parent == w.owner })
            else {
                rules[id] = Date.distantFuture
                continue
            }
            if since == Date.distantFuture {
                rules[id] = Date()
                continue
            }
            if Date().timeIntervalSince(since) > 900 {
                rules[id] = nil
                do {
                    try Safety.stop(w)
                    toast(bilingual("Stopped idle preview :\(w.port)", "포트 \(w.port)의 유휴 서버를 중지했습니다."))
                    if alerts {
                        notify(
                            ui("Preview stopped"),
                            bilingual(
                                ":\(w.port) was idle for 15 minutes.", "포트 \(w.port)의 서버가 15분간 유휴 상태였습니다."))
                    }
                } catch { toast(error.localizedDescription) }
            }
        }
        startNext()
    }
    func toast(_ msg: String) {
        note = msg
        toastTimer?.cancel()
        let clear = DispatchWorkItem { [weak self] in self?.note = nil }
        toastTimer = clear
        DispatchQueue.main.asyncAfter(deadline: .now() + 7, execute: clear)
    }
    func notify(_ title: String, _ text: String) {
        let body = UNMutableNotificationContent()
        body.title = title
        body.body = text
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: body, trigger: nil))
    }
    func notifications(_ enabled: Bool) {
        if !enabled {
            alerts = false
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            DispatchQueue.main.async {
                self.alerts = ok
                if !ok { self.toast(ui("Notifications are disabled in System Settings.")) }
            }
        }
    }
    func choose(_ script: String) {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.allowsMultipleSelection = false
        p.prompt = ui("Choose project")
        guard p.runModal() == .OK, let dir = p.url else { return }
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("package.json")),
            let pkg = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let scripts = pkg["scripts"] as? [String: Any], scripts[script] != nil
        else {
            toast(
                bilingual("This project has no npm \(script) script.", "이 프로젝트에 npm \(script) 스크립트가 없습니다."))
            return
        }
        confirm = .run(Job(path: dir, script: script))
    }
    func requestReload(_ w: Worker) throws {
        guard Safety.readyToReload(w, among: sample.servers) else {
            throw LocalError(ui("A preview in this directory is busy."))
        }
        try Safety.reload(w)
        restarts[w.port] = (w, Date())
        toast(bilingual("Watching :\(w.port) for a new process…", "포트 \(w.port)의 새 프로세스 대기 중…"))
    }
    func perform(_ a: Action) {
        confirm = nil
        do {
            switch a {
            case .run(let j):
                jobs.append(j)
                refresh()
            case .cancel(let j):
                if let p = processes[j.id], p.isRunning {
                    let pid = p.processIdentifier
                    if getpgid(pid) == pid { kill(-pid, SIGINT) } else { p.interrupt() }
                } else {
                    jobs.removeAll { $0.id == j.id }
                }
            case .stop(let w):
                try Safety.stop(w)
                toast(bilingual("Stop requested for :\(w.port)", "포트 \(w.port)의 서버에 중지를 요청했습니다."))
                refresh()
            case .restart(let w):
                rules[w.id] = nil
                scheduled[w.id] = Date.distantFuture
                toast(
                    bilingual(
                        "Watching :\(w.port) and nearby previews for two minutes of idle time.",
                        "포트 \(w.port) 및 같은 폴더의 서버가 2분간 유휴 상태를 유지할 때까지 기다립니다."))
            case .arm(let w):
                scheduled[w.id] = nil
                rules[w.id] = Date.distantFuture
            case .container(let s): dockerAction { try Docker.act(s) }
            case .erase(let i): dockerAction { try Docker.remove(i) }
            }
        } catch { toast(error.localizedDescription) }
    }
    func checkClients(_ s: Service) {
        guard !dockerBusy else { return }
        dockerBusy = true
        DispatchQueue.global(qos: .utility).async {
            let result = Result { try Docker.clients(s) }
            DispatchQueue.main.async {
                self.dockerBusy = false
                switch result {
                case .success(let n): self.databaseChecks[s.id] = (n, Date())
                case .failure(let error):
                    self.databaseChecks[s.id] = nil
                    self.toast(error.localizedDescription)
                }
            }
        }
    }
    func dockerAction(_ action: @escaping () throws -> String) {
        guard !dockerBusy else { return }
        dockerBusy = true
        DispatchQueue.global(qos: .utility).async {
            let msg: String
            do { msg = try action() } catch { msg = error.localizedDescription }
            DispatchQueue.main.async {
                self.dockerBusy = false
                self.toast(msg)
                self.refreshDocker()
            }
        }
    }
    func startNext() {
        guard let index = jobs.firstIndex(where: { $0.status == "Queued" }),
            Safety.canStart(
                pending: 1, running: processes.count, heavy: sample.busyWorkers, pressure: sample.pressure,
                maxJobs: limit, hold: hold)
        else { return }
        let job = jobs[index]
        let p = Process()
        p.currentDirectoryURL = job.path
        p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        p.arguments = ["npm", "run", job.script]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["CI"] = "1"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { task in
            DispatchQueue.main.async {
                self.processes[job.id] = nil
                if let idx = self.jobs.firstIndex(where: { $0.id == job.id }) {
                    self.jobs[idx].status =
                        task.terminationStatus == 0 ? "Passed" : "Exit \(task.terminationStatus)"
                    if self.alerts {
                        self.notify(
                            bilingual("Job · ", "작업 · ") + ui(self.jobs[idx].status),
                            job.path.lastPathComponent + " / " + job.script)
                    }
                }
                self.refresh()
            }
        }
        do {
            try p.run()
            processes[job.id] = p
            jobs[index].status = "Running"
            jobs[index].pid = p.processIdentifier
        } catch {
            jobs[index].status = "Launch failed"
            toast(error.localizedDescription)
        }
    }
}
