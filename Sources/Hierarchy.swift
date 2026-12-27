import SwiftUI

// Session workers already include preview processes. Count each process once,
// including when an app and a session refer to the same PID and start time.
struct UsageTotals {
    var cpu = 0.0
    var ram: UInt64 = 0
    var measured = false
    init(_ workers: [Worker]) {
        var seen = Set<String>()
        for w in workers where seen.insert(w.id).inserted {
            cpu += w.cpu
            ram += w.ram
            measured = true
        }
    }
    func precedes(_ other: Self, by sort: ProjectSort, ascending: Bool) -> Bool? {
        if sort != .standard, measured != other.measured { return measured }
        switch sort {
        case .cpu where cpu != other.cpu: return ascending ? cpu < other.cpu : cpu > other.cpu
        case .memory where ram != other.ram: return ascending ? ram < other.ram : ram > other.ram
        default: return nil
        }
    }
}
struct SessionBranch: Identifiable {
    let session: Session
    var children: [SessionBranch]
    var contextOnly: Bool
    var matchingWorkers: [Worker] {
        (contextOnly ? [] : session.workers) + children.flatMap(\.matchingWorkers)
    }
    var matchCount: Int { children.reduce(contextOnly ? 0 : 1) { $0 + $1.matchCount } }
    var id: String { session.id }
    var activeCount: Int {
        children.reduce(session.active && !contextOnly ? 1 : 0) { $0 + $1.activeCount }
    }
    var active: Bool { activeCount > 0 }
}
struct ProjectBranch: Identifiable {
    let id: String, name: String
    var roots: [SessionBranch]
    var pickle: Bool = false
    var totals: UsageTotals
    var matchCount: Int { roots.reduce(0) { $0 + $1.matchCount } }
    var activeCount: Int { roots.reduce(0) { $0 + $1.activeCount } }
    var active: Bool { activeCount > 0 }
}
struct SessionForest {
    let projects: [ProjectBranch]
    let ids: Set<String>
    let matches: Set<String>
    init(
        _ sessions: [Session], page: Page, activeOnly: Bool, query: String,
        links: [String: ProjectRef] = [:],
        pickle: PickleActivity = PickleActivity(), filter: ProjectFilter = ProjectFilter()
    ) {
        let index = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func project(_ s: Session) -> ProjectRef {
            links[s.id] ?? s.automaticProject
                ?? (s.cwd.isEmpty ? .unassigned : ProjectRef(id: s.cwd, name: s.project))
        }
        var included = Set<String>()
        var matched = Set<String>()
        for s in sessions {
            let match: Bool
            switch page {
            case .working: match = s.active
            case .attention: match = s.phase == .attention
            case .sessions: match = true
            case .children: match = s.isChild
            case .codex, .claude: match = s.provider == page.rawValue
            default: match = false
            }
            guard match, !activeOnly || s.active, filter.matches(s) else { continue }
            if !query.isEmpty {
                var root = s
                var seen = Set<String>()
                while let parent = index[root.parent], seen.insert(root.id).inserted { root = parent }
                guard
                    [s.searchText, project(root).name].joined(
                        separator: " "
                    ).localizedCaseInsensitiveContains(query)
                else { continue }
            }
            matched.insert(s.id)
            var node: Session? = s
            while let current = node, included.insert(current.id).inserted {
                node = index[current.parent]
            }
        }
        ids = included
        matches = matched
        let rows = sessions.filter { included.contains($0.id) }
        let children = Dictionary(grouping: rows, by: { $0.parent })
        // Break usage ties by activity, task name and immutable ID.
        func ordered(_ a: SessionBranch, _ b: SessionBranch) -> Bool {
            if filter.sort != .standard,
                let first = UsageTotals(a.matchingWorkers).precedes(
                    UsageTotals(b.matchingWorkers), by: filter.sort, ascending: filter.ascending)
            {
                return first
            }
            if a.active != b.active { return a.active }
            let order = a.session.taskName.localizedStandardCompare(b.session.taskName)
            return order == .orderedSame ? a.id < b.id : order == .orderedAscending
        }
        func branch(_ s: Session) -> SessionBranch {
            SessionBranch(
                session: s, children: (children[s.id] ?? []).map { branch($0) }.sorted(by: ordered),
                contextOnly: filter.enabled && !matched.contains(s.id))
        }
        let roots = rows.filter { !included.contains($0.parent) }
        var groups = Dictionary(grouping: roots, by: { project($0).id })
        let appProject = links[PickleActivity.bundleID] ?? .unassigned
        let showApp =
            page == .sessions && !activeOnly && pickle.installed && filter.matches(pickle)
            && (query.isEmpty || ("Pickle " + appProject.name).localizedCaseInsensitiveContains(query))
        if showApp && groups[appProject.id] == nil { groups[appProject.id] = [] }
        let names = groups.mapValues { $0.first.map(project)?.name ?? appProject.name }
        let counts = Dictionary(grouping: names.values, by: { $0 })
        projects = groups.map { key, sessions in
            let name = names[key] ?? appProject.name
            let label = counts[name, default: []].count > 1 && key.hasPrefix("/") ? shortPath(key) : name
            let roots = sessions.map(branch).sorted(by: ordered)
            let hasApp = showApp && key == appProject.id
            let data = UsageTotals(roots.flatMap(\.matchingWorkers) + (hasApp ? pickle.processes : []))
            return ProjectBranch(id: key, name: label, roots: roots, pickle: hasApp, totals: data)
        }.sorted { a, b in
            if let first = a.totals.precedes(b.totals, by: filter.sort, ascending: filter.ascending) {
                return first
            }
            if a.active != b.active { return a.active }
            if a.id == ProjectRef.unassigned.id || b.id == ProjectRef.unassigned.id {
                return b.id == ProjectRef.unassigned.id && a.id != b.id
            }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

// Keep the tree as a flat, lazy native List. Each row draws the continuation of its own ancestors.
struct OutlineRow: Identifiable {
    enum Content {
        case project(ProjectBranch)
        case ancestor(Session)
        case session(Session, Int, Int, Int)
        case group(String, String, Int)
        case preview(Worker)
        case tab(BrowserTab)
        case pickle
    }
    let id: String, content: Content, guides: [Bool], open: Bool?
    static func selected(in rows: [Self], id: String?) -> Session? {
        var first: Session?
        for row in rows {
            guard case .session(let session, _, _, _) = row.content else { continue }
            if id == session.id { return session }
            if first == nil { first = session }
        }
        return first
    }
    static func rows(_ forest: SessionForest, store: Store) -> [Self] {
        var rows = [Self]()
        let searching = !store.query.isEmpty
        let focused = store.projectFilter.focused
        func add(_ id: String, _ content: Content, _ guides: [Bool], _ initial: Bool? = nil) -> Bool {
            let open = initial.map { value -> Bool in
                if searching {
                    switch content {
                    case .project, .ancestor: return true
                    case .session(_, let count, _, _) where count > 0: return true
                    default: break
                    }
                }
                return store.isExpanded(id, default: value)
            }
            rows.append(Self(id: id, content: content, guides: guides, open: open))
            return open == true
        }
        func session(_ node: SessionBranch, _ lines: [Bool]) {
            let s = node.session
            if node.contextOnly {
                if add(s.id, .ancestor(s), lines, true) {
                    for (i, child) in node.children.enumerated() {
                        session(child, lines + [i + 1 < node.children.count])
                    }
                }
                return
            }
            let previews = s.workers.filter { $0.kind == 1 && $0.port > 0 }.sorted { $0.port < $1.port }
            let tabs = store.tabs(s)
            let n = node.children.count
            let groups = (previews.isEmpty ? 0 : 1) + (tabs.isEmpty ? 0 : 1)
            let auto =
                node.children.contains { $0.active || !$0.matchingWorkers.isEmpty }
                || store.page == .children || searching
                || (store.projectFilter.enabled && !node.children.isEmpty)
            guard
                add(s.id, .session(s, n, previews.count, tabs.count), lines, n + groups > 0 ? auto : nil)
            else { return }
            for (i, child) in node.children.enumerated() { session(child, lines + [i + 1 < n + groups]) }
            if !previews.isEmpty
                && add(
                    "previews:" + s.id,
                    .group(bilingual("Dev servers", "개발 서버"), "server.rack", previews.count),
                    lines + [!tabs.isEmpty], previews.count == 1)
            {
                for (i, w) in previews.enumerated() {
                    _ = add("process:" + w.id, .preview(w), lines + [!tabs.isEmpty, i + 1 < previews.count])
                }
            }
            if !tabs.isEmpty
                && add(
                    "tabs:" + s.id, .group(ui("Aside Tabs"), "macwindow", tabs.count), lines + [false], true)
            {
                for (i, t) in tabs.enumerated() {
                    _ = add("tab:" + t.id, .tab(t), lines + [false, i + 1 < tabs.count])
                }
            }
        }
        for p in forest.projects {
            let sorted = store.projectFilter.sort != .standard
            let split =
                (p.active || p.pickle || p.totals.measured) && !searching && !focused
                && (!sorted || p.roots.count > 8) && store.page == .sessions
            func prominent(_ node: SessionBranch) -> Bool {
                node.active || (sorted && !node.matchingWorkers.isEmpty)
            }
            let direct = split ? p.roots.filter(prominent) : p.roots
            let other = split ? p.roots.filter { !prominent($0) } : []
            let initial =
                p.active || focused || (sorted && p.totals.measured) || searching || p.pickle
                || forest.projects.count == 1
                || store.page != .sessions
            guard add(p.id, .project(p), [], initial) else { continue }
            for (i, node) in direct.enumerated() {
                session(node, [i + 1 < direct.count || !other.isEmpty || p.pickle])
            }
            if p.pickle { _ = add(PickleActivity.bundleID, .pickle, [!other.isEmpty]) }
            if !other.isEmpty
                && add("other:" + p.id, .group(ui("Other Sessions"), "clock", other.count), [false], false)
            {
                for (i, node) in other.enumerated() { session(node, [false, i + 1 < other.count]) }
            }
        }
        return rows
    }
}

struct BranchGuide: View {
    let lines: [Bool]
    let step: CGFloat
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            for (i, continues) in lines.enumerated() where continues || i == lines.count - 1 {
                let x = 9 + CGFloat(i) * step
                path.move(to: CGPoint(x: x, y: -3))
                path.addLine(to: CGPoint(x: x, y: continues ? size.height + 3 : size.height / 2))
                if i == lines.count - 1 {
                    path.move(to: CGPoint(x: x, y: size.height / 2))
                    path.addLine(to: CGPoint(x: x + step - 10, y: size.height / 2))
                }
            }
            ctx.stroke(path, with: .color(Color.secondary.opacity(0.48)), lineWidth: 1)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct UsageColumns: View {
    @ObservedObject var store: Store
    let compact: Bool
    var session: Session?
    var project: ProjectBranch?
    var peak: UInt64 = 0
    private func heading(_ key: ProjectSort, _ name: String) -> some View {
        let filter = store.projectFilter
        let current = filter.sort == key
        return Button {
            store.sortProjects(key)
        } label: {
            HStack(spacing: 2) {
                if current {
                    Image(systemName: filter.ascending ? "arrow.up" : "arrow.down").imageScale(.small)
                }
                Text(name)
            }.foregroundStyle(current ? Color.accentColor : Color.secondary).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(store.page != .sessions)
            .help(ui("Sort project folders and sessions by combined usage, including subagents"))
    }
    var body: some View {
        let scale = min(store.scale, 1.15)
        let measured = session.map { !$0.workers.isEmpty } ?? project?.totals.measured ?? false
        let value = session?.ram ?? project?.totals.ram ?? 0
        let cpu = session?.cpu ?? project?.totals.cpu ?? 0
        let header = session == nil && project == nil
        HStack(spacing: 9) {
            if !compact {
                Group {
                    if header {
                        Text(ui("Status")).foregroundStyle(.secondary)
                    } else if let session {
                        StatusText(phase: session.phase)
                    } else if let project, project.active {
                        Text(bilingual("\(project.activeCount) active", "활성 \(project.activeCount)개"))
                            .foregroundStyle(.secondary)
                    } else {
                        Color.clear.frame(height: 1)
                    }
                }.frame(width: 86 * scale, alignment: .leading)
            }
            Group {
                if header {
                    heading(.cpu, "CPU")
                } else {
                    CPUCell(raw: measured ? cpu : nil)
                }
            }.frame(width: 70 * scale, alignment: .trailing)
            Group {
                if header {
                    heading(.memory, ui("Memory"))
                } else {
                    Text(sizeText(value)).overlay(alignment: .bottomTrailing) {
                        if session != nil, value > 0, peak > 0 {
                            Capsule().fill(Color.accentColor.opacity(0.7))
                                .frame(
                                    width: max(2, 58 * scale * CGFloat(value) / CGFloat(peak)), height: 2.5
                                )
                                .offset(y: 5)
                        }
                    }
                }
            }.frame(width: 76 * scale, alignment: .trailing)
        }.monospacedDigit().lineLimit(1).fixedSize()
            .font(
                .system(
                    size: (session == nil ? 11.5 : 12.5) * scale, weight: session == nil ? .regular : .medium)
            )
            .foregroundStyle(session == nil ? Color.secondary : Color.primary)
    }
}

struct SessionTree: View {
    @ObservedObject var store: Store
    var body: some View {
        let rows = OutlineRow.rows(store.forest, store: store)
        let picked = store.showInspector ? OutlineRow.selected(in: rows, id: store.selection)?.id : nil
        let peak =
            rows.compactMap { row -> UInt64? in
                if case .session(let s, _, _, _) = row.content { return s.ram }
                return nil
            }.max() ?? 0
        GeometryReader { frame in
            let compact = frame.size.width < 545 * min(1.15, store.scale)
            VStack(spacing: 0) {
                HStack {
                    Text(bilingual("Session", "세션")).foregroundStyle(.secondary).font(.callout)
                    Spacer()
                    UsageColumns(store: store, compact: compact)
                }.padding(.horizontal, 24).padding(.vertical, 6)
                Divider()
                ScrollViewReader { proxy in
                    List(rows) { row in
                        TreeLine(
                            store: store, row: row, compact: compact, peak: peak, picked: picked == row.id
                        )
                        .listRowBackground(picked == row.id ? Color.accentColor.opacity(0.18) : Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8))
                        .listRowSeparator(
                            .hidden)
                    }
                    .listStyle(.inset)
                    .onChange(of: store.options.treeAnchor, initial: true) { _, id in
                        if let id, rows.contains(where: { $0.id == id }) { proxy.scrollTo(id) }
                    }
                }
                .overlay {
                    if rows.isEmpty {
                        if store.sample.stamp == .distantPast {
                            ProgressView(ui("Reading sessions…"))
                        } else if store.projectFilter.enabled {
                            FilterEmpty(store: store)
                        } else if !store.query.isEmpty {
                            ContentUnavailableView.search(text: store.query)
                        } else {
                            ContentUnavailableView {
                                Label(
                                    store.page == .working || store.activeOnly
                                        ? ui("No Active Sessions") : ui("No Matching Sessions"),
                                    systemImage: "rectangle.stack")
                            } actions: {
                                Button(ui("Show All Projects")) { store.go(.sessions) }
                            }
                        }
                    }
                }
            }
        }
    }
}
struct TreeLine: View {
    @ObservedObject var store: Store
    let row: OutlineRow
    let compact: Bool
    let peak: UInt64
    let picked: Bool
    var step: CGFloat {
        min(compact ? 16 : 23, 66 / CGFloat(max(row.guides.count, 1))) * min(store.scale, 1.1)
    }
    var disclosureName: String {
        switch row.content {
        case .project(let p): return p.id == ProjectRef.unassigned.id ? ui("Unassigned") : p.name
        case .session(let s, _, _, _), .ancestor(let s): return s.displayName
        case .group(let name, _, _): return name
        default: return ""
        }
    }
    func toggle() { if let open = row.open { store.setExpanded(row.id, !open) } }
    var body: some View {
        HStack(spacing: 4) {
            if let open = row.open {
                Button(action: toggle) {
                    Image(systemName: open ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 18, height: 26).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(
                    (open ? ui("Collapse ") : ui("Expand ")) + disclosureName)
            } else {
                Color.clear.frame(width: 18, height: 1)
            }
            content
        }
        .padding(.leading, step * CGFloat(row.guides.count))
        .background { BranchGuide(lines: row.guides, step: step) }
        .font(.system(size: 13 * store.scale))
    }
    @ViewBuilder private var content: some View {
        switch row.content {
        case .project(let p):
            Button(action: toggle) {
                HStack(spacing: 9) {
                    Image(systemName: row.open == true ? "folder.fill" : "folder")
                        .foregroundStyle(Color.accentColor).font(.system(size: 16 * store.scale))
                    Text(p.id == ProjectRef.unassigned.id ? ui("Unassigned") : p.name).fontWeight(.semibold)
                        .lineLimit(1).truncationMode(.middle)
                    Text(String(p.matchCount + (p.pickle ? 1 : 0))).foregroundStyle(.secondary).font(.caption)
                    Spacer(minLength: 0)
                    UsageColumns(store: store, compact: compact, project: p)
                        .help(ui("Matched processes in this project, including previews"))
                }.padding(.vertical, 9 * store.scale).contentShape(Rectangle())
            }.buttonStyle(.plain).help(p.id.hasPrefix("/") ? shortPath(p.id) : p.name)
                .contextMenu {
                    Button(bilingual("Ask about this project…", "이 프로젝트에 질문하기…")) { store.askAbout(p) }
                }
        case .group(let name, let symbol, let count):
            Button(action: toggle) {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                    Text(name)
                    Text(String(count)).monospacedDigit()
                    Spacer()
                }.foregroundStyle(.secondary).padding(.vertical, 6).contentShape(Rectangle())
            }.buttonStyle(.plain)
        case .ancestor(let s):
            Button(action: toggle) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.branch")
                    Text(ui("Parent · ") + s.displayName).lineLimit(1)
                    Spacer()
                }.font(.callout).foregroundStyle(.secondary).padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain).help(ui("Only the matching subagents below are counted"))
        case .session(let s, let n, let previews, let tabs):
            label(s, n, tabs, previews)
        case .preview(let w):
            Button {
                store.review(w, from: "process:" + w.id)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "server.rack").foregroundStyle(.secondary)
                    Text(w.project).lineLimit(1)
                    Text(":\(String(w.port))").foregroundStyle(.secondary)
                    Spacer()
                    Text(sizeText(w.ram)).monospacedDigit()
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }.padding(.vertical, 5).contentShape(Rectangle())
            }.buttonStyle(.plain)
        case .tab(let tab):
            Button {
                store.refreshTabs(focus: tab.id)
            } label: {
                HStack(spacing: 8) {
                    if let icon = Marks.aside {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    }
                    Text(tab.title).lineLimit(1)
                    Spacer()
                    Text(tab.site).foregroundStyle(.secondary).lineLimit(1)
                    Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                }.padding(.vertical, 4).contentShape(Rectangle())
            }.buttonStyle(.plain).contextMenu {
                Button(ui("Focus in Aside")) { store.refreshTabs(focus: tab.id) }
                Menu(ui("Assign to Session")) { AssignmentMenu(store: store, ids: [tab.id]) }
            }
        case .pickle:
            PickleRow(store: store)
        }
    }
    private func label(_ s: Session, _ n: Int, _ tabs: Int, _ previews: Int) -> some View {
        let scale = store.scale
        return Button {
            store.inspect(s)
        } label: {
            HStack(spacing: compact ? 6 : 9) {
                SessionIcon(session: s, edge: min(34, 30 * scale))
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.displayName).font(.system(size: 13 * scale, weight: picked ? .semibold : .medium))
                        .lineLimit(1)
                        .truncationMode(s.repeated ? .middle : .tail)
                    HStack(spacing: 6) {
                        if compact {
                            Circle().fill(s.phase.color).frame(width: 6, height: 6)
                            Text(ui(s.phase.rawValue))
                        } else {
                            Text(s.provider)
                        }
                        if previews > 0 {
                            Label(
                                previews == 1
                                    ? bilingual("Server running", "서버 실행 중")
                                    : bilingual("\(previews) servers", "서버 \(previews)개"),
                                systemImage: "server.rack")
                        }
                        if n > 0 { Label("\(n)", systemImage: "arrow.triangle.branch").help(ui("Subagents")) }
                        if tabs > 0 { Label("\(tabs)", systemImage: "macwindow").help(ui("Aside tabs")) }
                    }.lineLimit(1).font(.system(size: 11 * scale)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
                UsageColumns(store: store, compact: compact, session: s, peak: peak)
            }.padding(.vertical, 8 * scale).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .help(
                s.displayName + " · " + s.activityLine + " · "
                    + elapsed(Date().timeIntervalSince1970 - s.updated)
            )
            .accessibilityAddTraits(picked ? .isSelected : [])
            .contextMenu {
                Button(bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")) { store.open(s) }
                Button(ui("Show Details")) { store.inspect(s) }
                Button(bilingual("Ask about this session…", "이 세션에 질문하기…")) { store.askAbout(s) }
                Button(ui("Edit Task Name…")) { store.renaming = s }
                if let link = s.route { Button(ui("Copy Session Link")) { store.copyLink(link) } }
                Button(ui("Copy Session ID")) { store.copyID(s) }
                if !s.isChild { ProjectMenu(store: store, id: s.id) }
                Divider()
                DeleteSessionButton(store: store, session: s)
            }
    }
}

struct ProjectMenu: View {
    @ObservedObject var store: Store
    let id: String
    var menuTitle = ui("Move to Project")
    var body: some View {
        Menu(menuTitle) {
            Button(ui("New Project…")) { store.movingID = id }
            Divider()
            ForEach(store.projectChoices) { ref in
                Button {
                    store.move(id, to: ref)
                } label: {
                    if store.projectLinks[id]?.id == ref.id {
                        Label(ref.name, systemImage: "checkmark")
                    } else {
                        Text(ref.name)
                    }
                }
            }
            Divider()
            Button(ui("Automatic")) { store.move(id, to: nil) }.disabled(store.projectLinks[id] == nil)
        }
    }
}
struct TaskNameEditor: View {
    @ObservedObject var store: Store
    let session: Session
    @State private var text = ""
    @FocusState private var focused: Bool
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ui("Edit Task Name")).font(.headline)
            TextField(ui("What is this agent doing?"), text: $text).focused($focused)
            Text(
                bilingual(
                    "Only Agent Control uses this name. The original \(session.provider) session stays unchanged.",
                    "Agent Control에서만 이 이름을 사용합니다. \(session.provider) 원본은 그대로 유지됩니다.")
            )
            .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal: false, vertical: true)
            HStack {
                if !session.localName.isEmpty { Button(ui("Reset")) { store.rename(session, to: nil) } }
                Spacer()
                Button(ui("Cancel")) { store.renaming = nil }.keyboardShortcut(.cancelAction)
                Button(ui("Save")) { store.rename(session, to: clean) }.disabled(
                    clean.isEmpty || clean.count > 120
                )
                .keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 406).onAppear {
            text = session.taskName
            focused = true
        }
    }
}
struct NewProject: View {
    @ObservedObject var store: Store
    let id: String
    @State private var name = ""
    @FocusState private var focus: Bool
    var clean: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(90)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ui("New Project")).font(.headline)
            TextField(ui("Project name"), text: $name).focused($focus)
            Text(
                ui(
                    "This groups the selection in Agent Control only. Your files and original sessions stay where they are."
                )
            ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(ui("Cancel")) { store.movingID = nil }.keyboardShortcut(.cancelAction)
                Button(ui("Move")) {
                    let ref =
                        store.projectChoices.first {
                            $0.name.localizedCaseInsensitiveCompare(clean) == .orderedSame
                        } ?? ProjectRef(id: "user:" + UUID().uuidString, name: clean)
                    store.move(id, to: ref)
                }.keyboardShortcut(.defaultAction).disabled(clean.isEmpty)
            }
        }.padding(22).frame(width: 362).onAppear { focus = true }
    }
}

struct PickleMark: View {
    let edge: CGFloat
    var body: some View {
        Group {
            if let mark = Marks.pickle {
                Image(nsImage: mark).resizable().scaledToFit()
            } else {
                Image(systemName: "app").resizable().scaledToFit()
            }
        }.frame(width: edge, height: edge).accessibilityLabel("Pickle")
    }
}
struct PickleRow: View {
    @ObservedObject var store: Store
    var body: some View {
        let app = store.sample.pickle
        HStack(spacing: 10) {
            Button {
                store.openPickle()
            } label: {
                HStack(spacing: 10) {
                    PickleMark(edge: 30 * store.scale)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pickle").fontWeight(.medium)
                        Text(ui("Desktop app")).foregroundStyle(.secondary).font(
                            .system(size: 11 * store.scale))
                    }
                    Spacer()
                    Text(ui(app.status)).foregroundStyle(.secondary)
                    if !app.processes.isEmpty {
                        CPUCell(raw: app.cpu).frame(width: 72 * store.scale, alignment: .trailing)
                        Text(sizeText(app.ram)).frame(width: 78 * store.scale, alignment: .trailing)
                    }
                    Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                }.monospacedDigit().padding(.vertical, 5 * store.scale).contentShape(Rectangle())
            }.buttonStyle(.plain).help(ui("Open Pickle"))
            Button(ui("Show Pickle Details"), systemImage: "info.circle") { store.go(.pickle) }
                .labelStyle(
                    .iconOnly
                ).buttonStyle(.borderless)
        }.contextMenu {
            Button(ui("Open Pickle")) { store.openPickle() }
            Button(ui("Show Details")) { store.go(.pickle) }
            ProjectMenu(store: store, id: PickleActivity.bundleID)
        }
    }
}
struct PicklePage: View {
    @ObservedObject var store: Store
    var body: some View {
        let app = store.sample.pickle
        let key = PickleActivity.bundleID
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PickleMark(edge: 48 * store.scale)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Pickle").font(.headline)
                            Label(ui(app.status), systemImage: "circle.fill").foregroundStyle(
                                app.running ? Color.green : Color.secondary
                            ).font(.callout)
                        }
                        Spacer()
                        Button(ui("Open Pickle"), systemImage: "arrow.up.right") { store.openPickle() }
                            .disabled(
                                !app.installed)
                    }.padding(.vertical, 4)
                    LabeledContent(ui("Project")) {
                        Text(store.projectLinks[key]?.name ?? ui("Unassigned")).foregroundStyle(.secondary)
                        ProjectMenu(store: store, id: key, menuTitle: ui("Change…")).fixedSize()
                    }
                }
                Section(ui("App Activity")) {
                    LabeledContent("CPU") {
                        if app.processes.isEmpty {
                            Text("—")
                        } else {
                            let usage = CPUUsage(raw: app.cpu)
                            Text(usage.summary).monospacedDigit().help(usage.detail)
                        }
                    }
                    LabeledContent(ui("Memory"), value: sizeText(app.ram))
                    Text(
                        ui(
                            "These readings cover the Pickle app and its child processes. Individual conversations and task status are unavailable."
                        )
                    ).foregroundStyle(.secondary).font(.callout)
                }
                if !app.processes.isEmpty {
                    Section(ui("Processes")) {
                        ForEach(app.processes) { w in
                            HStack(spacing: 10) {
                                Text(w.name).lineLimit(1)
                                Text("PID \(String(w.pid))").foregroundStyle(.secondary)
                                Spacer()
                                CPUCell(raw: w.cpu).frame(width: 72, alignment: .trailing)
                                Text(sizeText(w.ram)).frame(width: 86, alignment: .trailing)
                            }.monospacedDigit()
                        }
                    }
                }
            }.formStyle(.grouped)
            Divider()
            MacStatus(store: store)
        }
    }
}
