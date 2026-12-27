import AppKit
import SwiftUI

@main struct HierarchyTests {
    static func main() throws {
        SystemUsageTests.run()
        if CommandLine.arguments.contains("--usage-live") {
            SystemUsageTests.live()
            return
        }
        precondition(elapsed(172800 + 3600) == (Language.current == .ko ? "2일 1시간" : "2d 1h"))
        try SessionDeletionTests.run()
        if CommandLine.arguments.contains("--codex-fixture") { try CodexDeletionTests.run() }
        let usage = CPUUsage(raw: 120.1, cores: 18)
        precondition(usage.raw == 120.1 && usage.macText == "6.7%")
        precondition(usage.rawText == (Language.current == .ko ? "코어 120.1%" : "120.1% raw"))
        precondition(CPUUsage(raw: 0, cores: 18).macText == "0.0%")
        precondition(CPUUsage(raw: 0.2, cores: 18).macText == "<0.1%")
        precondition(CPUUsage(raw: 100, cores: 8).mac == 12.5)
        precondition(CPUUsage(raw: 810, cores: 8).mac == 100)
        precondition(CPUUsage(raw: 810, cores: 8).raw == 810)
        precondition(CPUUsage(raw: 50, cores: 0).mac == 50)
        let host = CPUUsage(system: 38, cores: 18)
        precondition(host.macText == "38.0%" && host.raw == 684)
        let minimum = ProjectFilter(cpu: true, cpuMinimum: 5)
        let cores = Double(CPUUsage.logicalCPUs)
        precondition(minimum.resources(cores * 4.96, 0))
        precondition(!minimum.resources(cores * 4.94, 0))
        precondition(!minimum.resources(0, 0))
        print("PASS whole-Mac and raw CPU, tiny readings, host scale and rounded thresholds")
        let finished = Session(id: "parent", title: "Build", cwd: "/folder", phase: .ready)
        let child = Session(id: "child", title: "Review", cwd: "/folder", parent: "parent", phase: .working)
        let idle = Session(id: "idle", title: "Quiet", cwd: "/folder", phase: .idle)
        let deep = Session(id: "deep", title: "Block", cwd: "/folder", parent: "child", phase: .attention)
        let sample = [idle, child, finished, deep]
        let tree = SessionForest(sample, page: .working, activeOnly: false, query: "")
        precondition(tree.ids == Set(["child", "parent", "deep"]))
        precondition(tree.projects.count == 1 && tree.projects[0].roots.count == 1)
        precondition(tree.projects[0].roots[0].children[0].children[0].id == "deep")
        precondition(
            SessionForest(sample, page: .sessions, activeOnly: false, query: "Block").ids == tree.ids)
        precondition(SessionForest(sample, page: .sessions, activeOnly: false, query: "").ids.count == 4)
        let projects: Set<ProjectRef> = [
            ProjectRef(id: "demo:river", name: "Riverbank"),
            ProjectRef(id: "demo:forest", name: "Forest Notes"),
        ]
        var example = Session(id: "session", title: "Build Riverbank toolbar", cwd: "/sandbox")
        example.sourceProject = ProjectRef(id: "src", name: "Sandbox")
        example.suggestedProject = ProjectRef.recognized(
            title: example.title, cwd: example.cwd, among: projects)
        let helper = Session(
            id: "helper", title: "Hooke", cwd: "/sandbox", parent: "session", phase: .working,
            agentTask: Session.taskLabel(path: "/root/ios_release_check", role: ""))
        precondition(helper.displayName == "iOS release check" && helper.activityLine.contains("Hooke"))
        precondition(Session.taskLabel(path: "/root/queue_design", role: "") == "Queue design")
        precondition(ProjectRef.recognized(title: "CTO", cwd: "/sandbox", among: projects) == nil)
        precondition(
            ProjectRef.recognized(title: "Forest Notes and Riverbank", cwd: "/sandbox", among: projects)
                == nil)
        precondition(
            ProjectRef.recognized(title: "Build", cwd: "/worktrees/riverbank-feature", among: projects)
                == example.suggestedProject)
        precondition(
            ProjectRef.recognized(
                title: "Build", cwd: "/worktrees/forest-notes-feature/apps/ios", among: projects)?.name
                == "Forest Notes")
        for term in ["Hooke", "iOS release", "Riverbank"] {
            let view = SessionForest([example, helper], page: .working, activeOnly: false, query: term)
            precondition(
                view.projects.count == 1 && view.projects.first?.name == "Riverbank" && view.ids.count == 2)
        }
        let manual = SessionForest(
            [example, helper], page: .sessions, activeOnly: false, query: "",
            links: ["session": example.sourceProject!])
        precondition(manual.projects.first?.name == "Sandbox")
        print("PASS meaningful subtask labels, nickname search, precise project matches and manual override")
        let alpha = Session(id: "alpha", title: "Alpha", cwd: "/folder", phase: .working)
        let zeta = Session(id: "zeta", title: "Zeta", cwd: "/folder", phase: .working)
        for rows in [[alpha, zeta], [zeta, alpha]] {
            precondition(
                SessionForest(rows, page: .working, activeOnly: false, query: "").projects[0].roots.map(\.id)
                    == ["alpha", "zeta"])
        }
        let ref = ProjectRef(id: "manual", name: "My Project")
        let app = PickleActivity(installed: true, running: true)
        let links = ["parent": ref, PickleActivity.bundleID: ref]
        let grouped = SessionForest(
            sample, page: .sessions, activeOnly: false, query: "", links: links, pickle: app)
        precondition(grouped.projects.count == 2 && grouped.projects.first?.activeCount == 2)
        precondition(grouped.projects[0].pickle && grouped.projects[0].roots.first?.id == "parent")
        precondition(grouped.projects[1].roots.first?.id == "idle")
        let filtered = SessionForest(
            sample, page: .sessions, activeOnly: true, query: "My Project", links: links, pickle: app)
        precondition(filtered.ids == tree.ids && !filtered.projects[0].pickle)
        let store = Store()
        let expanded = OutlineRow.rows(grouped, store: store)
        precondition(expanded.first(where: { $0.id == "deep" })?.guides.count == 3)
        precondition(expanded.first(where: { $0.id == "child" })?.guides == [true, false])
        store.setExpanded("manual", false)
        precondition(!OutlineRow.rows(grouped, store: store).contains(where: { $0.id == "parent" }))
        let folder = fm.temporaryDirectory.appendingPathComponent("AgentControl-" + UUID().uuidString)
        defer { try? fm.removeItem(at: folder) }
        let main = folder.appendingPathComponent("Demo")
        let git = main.appendingPathComponent(".git")
        let worktree = folder.appendingPathComponent("feature")
        try fm.createDirectory(at: git, withIntermediateDirectories: true)
        try fm.createDirectory(at: worktree, withIntermediateDirectories: true)
        try ("gitdir: " + git.path + "/worktrees/feature\n").write(
            to: worktree.appendingPathComponent(".git"), atomically: true, encoding: .utf8)
        precondition(
            ProjectRef.folder(main.appendingPathComponent("src").path) == ProjectRef.folder(worktree.path))
        func worker(_ pid: Int32, _ parent: Int32, _ born: UInt64) -> Worker {
            Worker(
                pid: pid, parent: parent, kind: 0, born: born, ram: 100, ticks: 0, port: 0, clients: 0,
                owner: "", name: "app", cwd: "")
        }
        let live = Session(id: "live", title: "Working", cwd: "/a", phase: .working)
        var busy = worker(901, 1, 50)
        busy.cpu = 6.7 * cores
        let heavy = Worker(
            pid: 902, parent: 1, kind: 1, born: 70, ram: 4 * 1_073_741_824, ticks: 0, port: 3456, clients: 0,
            owner: "heavy", name: "preview", cwd: "/b")
        let fields = [
            live, Session(id: "busy", title: "Using CPU", cwd: "/a", phase: .working, workers: [busy]),
            Session(id: "heavy", title: "Done with server", cwd: "/b", phase: .ready, workers: [heavy]),
            Session(id: "gone", title: "Quiet", cwd: "/b", phase: .idle),
        ]
        let ui = Store()
        ui.sample.sessions = fields
        ui.setScope(.active)
        precondition(ui.forest.ids == Set(["live", "busy"]))
        ui.options.projectFilter.cpu = true
        ui.options.projectFilter.memory = true
        precondition(ui.forest.ids == Set(["busy"]))
        ui.setScope(.all)
        precondition(ui.forest.ids == Set(["busy", "heavy"]))
        precondition(ui.forest.ids == Set(ui.visible.map(\.id)))
        ui.options.projectFilter.requireAll = true
        precondition(ui.forest.ids == Set(["busy"]))
        ui.options.projectFilter = ProjectFilter(memory: true, memoryMB: 1024, sort: .memory)
        precondition(ui.forest.ids == Set(["heavy"]))
        precondition(ui.forest.projects.first?.totals.ram == heavy.ram)
        precondition(OutlineRow.rows(ui.forest, store: ui).contains(where: { $0.id == "heavy" }))
        ui.go(.previews)
        ui.goBack()
        precondition(ui.forest.ids == Set(["heavy"]) && ui.projectFilter.memoryMB == 1024)
        ui.options.projectFilter = ProjectFilter(sort: .memory)
        precondition(ui.forest.projects.first?.id == "/b")
        ui.options.projectFilter = ProjectFilter(sort: .cpu)
        precondition(ui.forest.projects.first?.id == "/a")
        ui.options.projectFilter = ProjectFilter(cpu: true, cpuMinimum: 5)
        precondition(ui.forest.ids == Set(["busy"]))
        ui.query = "Done"
        precondition(ui.forest.ids.isEmpty)
        ui.query = ""
        var sub = helper
        sub.workers = [heavy]
        var original = example
        original.workers = [busy]
        ui.sample.sessions = [original, sub]
        ui.options.projectFilter = ProjectFilter(memory: true, memoryMB: 512)
        let project = ui.forest.projects.first!
        precondition(
            project.matchCount == 1 && project.roots[0].contextOnly && project.totals.ram == heavy.ram)
        precondition(ui.visible.map(\.id) == [sub.id])
        precondition(OutlineRow.rows(ui.forest, store: ui).contains(where: { $0.id == sub.id }))
        precondition(UsageTotals([heavy, heavy]).ram == heavy.ram)
        precondition(UsageTotals([busy, busy]).cpu == busy.cpu)
        precondition(minimum.matches(PickleActivity(installed: true, running: true, processes: [busy])))
        var idleWorker = heavy
        idleWorker.cpu = 1.2
        precondition(!idleWorker.quiet)
        precondition(!ui.projectFilter.matches(PickleActivity(installed: true, running: false)))
        precondition(
            ui.projectFilter.matches(PickleActivity(installed: true, running: true, processes: [heavy])))
        print(
            "PASS Active, CPU, memory, any/all, thresholds, project totals, tree and table, subagents, deduplication, history"
        )
        let demo = Store()
        demo.sample.sessions = fields + [deep]
        precondition(demo.selected?.id == "heavy" && demo.showInspector)
        demo.setScope(.waiting)
        precondition(demo.selected?.id == "deep" && demo.scopeCounts[.waiting] == 1)
        demo.goBack()
        precondition(demo.selected?.id == "heavy")
        demo.sortProjects(.cpu)
        precondition(demo.selected?.id == "busy")
        demo.sortProjects(.cpu)
        precondition(demo.projectFilter.ascending && demo.forest.projects.first?.id == "/b")
        demo.setScope(.waiting)
        demo.options.projectFilter.memory = true
        precondition(demo.selected == nil && demo.scopeCounts[.waiting] == 0)
        var history = SessionMemory()
        for second in 0...2100 {
            history.record(Sample(stamp: Date(timeIntervalSince1970: Double(second)), sessions: fields))
        }
        let points = history.points["heavy"]!
        precondition(
            points.count <= 181 && points.first!.time.timeIntervalSince1970 >= 300
                && points.last!.bytes == heavy.ram)
        history.record(Sample())
        precondition(history.points.isEmpty)
        print("PASS project scopes, stable selection, both sort directions and 30-minute session history")
        let nav = Store()
        nav.sample.sessions = [example, helper]
        let server = worker(42, 1, 50)
        nav.go(.codex)
        nav.tree = true
        nav.activeOnly = true
        nav.query = "Riverbank"
        nav.setExpanded(example.id, true)
        nav.setExpanded("previews:" + example.id, true)
        nav.setExpanded("another", false)
        nav.inspect(helper)
        nav.review(server, from: "process:" + server.id)
        precondition(nav.page == .previews && nav.previewID == server.id && nav.backPage == .codex)
        nav.query = "3100"
        nav.onlyQuiet = true
        nav.options.previewOrder = [KeyPathComparator(\Worker.port)]
        nav.inspect(helper)
        precondition(nav.page == .sessions && nav.selected?.id == helper.id && nav.showInspector)
        precondition(nav.options.treeAnchor == helper.id && nav.expanded.contains("demo:river"))
        nav.goBack()
        precondition(
            nav.page == .previews && nav.query == "3100" && nav.onlyQuiet && nav.previewID == server.id)
        precondition(nav.options.previewOrder == [KeyPathComparator(\Worker.port)])
        nav.goBack()
        precondition(nav.page == .codex && nav.activeOnly && nav.query == "Riverbank")
        precondition(nav.tree && nav.showInspector && nav.selected?.id == helper.id)
        precondition(
            nav.options.treeAnchor == "process:" + server.id
                && nav.expanded.contains("previews:" + example.id))
        precondition(nav.collapsed.contains("another") && nav.forwardPage == .previews)
        nav.goForward()
        nav.goForward()
        precondition(nav.page == .sessions && nav.selected?.id == helper.id && nav.forwardPage == nil)
        nav.goBack()
        nav.go(.settings)
        precondition(nav.forwardPage == nil && nav.backPage == .previews)
        nav.goBack()
        nav.goBack()
        nav.goBack()
        nav.goBack()
        precondition(nav.backPage == nil && nav.page == .sessions)
        print(
            "PASS Back/Forward with a preview, project owner, inspector, selected server, sort, branch, search, filters and history invalidation"
        )
        let processes = [
            worker(1, 0, 10), worker(2, 1, 12), worker(3, 2, 20), worker(4, 1, 8), worker(5, 0, 20),
        ]
        precondition(PickleActivity.related(processes, [1]).map(\.pid) == [1, 2, 3])
        print(
            "PASS project override, child inheritance, visual depth, filtering, worktrees, Pickle process tree"
        )
        let s = Session(id: UUID().uuidString.lowercased(), title: "Source", cwd: "/tmp")
        let tabs = [
            BrowserTab(id: "1", title: "Source", site: "test", window: 1, active: false),
            BrowserTab(id: "2", title: "Link", site: "chatgpt.com", window: 1, active: true, sessionID: s.id),
        ]
        let matched = AsideSnapshot.match(tabs, [s])
        precondition(matched.count == 1 && matched["2"] == s.id)
        print(
            "PASS hierarchy, active child with finished parent, search, exact tab assignment, no title matching"
        )
        if CommandLine.arguments.contains("--local") {
            let rows = try AsideBrowser.list()
            let local = Sampler().sample()
            let sessions = local.sessions
            for provider in ["Codex", "Claude"] {
                let subset = sessions.filter { $0.provider == provider }
                let prepared = subset.compactMap { try? SessionDeletion.prepare($0) }
                print("Read-only verification", provider, prepared.count, "of", subset.count)
            }
            let localForest = SessionForest(
                sessions, page: .sessions, activeOnly: false, query: "", pickle: local.pickle)
            let appRows = OutlineRow.rows(localForest, store: store)
            print(
                "Projects", localForest.projects.count, "Codex assignments",
                sessions.filter { $0.sourceProject?.id.hasPrefix("codex:") == true }.count, "Pickle",
                local.pickle.status)
            precondition(Set(appRows.map(\.id)).count == appRows.count)
            let attached = AsideSnapshot.match(rows, sessions)
            print("Local tabs", rows.count, "direct ID matches", attached.count)
            precondition(Set(rows.map { $0.id }).count == rows.count)
        }
    }
}
