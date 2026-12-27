import Foundation

enum SystemUsageTests {
    static func run() {
        func worker(_ pid: Int32, _ name: String, _ cpu: Double, _ ram: UInt64) -> Worker {
            Worker(
                pid: pid, parent: name == "renderer" ? 201 : 1,
                kind: name == "com.apple.Virtualization" ? 4 : 0, born: 1, ram: ram, ticks: 0, port: 0,
                clients: 0,
                owner: "", name: name, cwd: "", cpu: cpu)
        }
        let one = worker(101, "node", 120.1, 300)
        let server = worker(102, "node", 0.1, 6200)
        let browser = worker(201, "Google Chrome", 80, 50)
        let helper = worker(202, "renderer", 190, 50)
        var docker = worker(301, "com.apple.Virtualization", 250, 150)
        docker.dockerVM = true
        let other = worker(302, "com.apple.Virtualization", 2, 50)
        var sample = Sample(stamp: Date(), cpu: 73, total: 8192, used: 5000)
        sample.sessions = [
            Session(id: "running", title: "Compile", cwd: "/test", phase: .working, workers: [one]),
            Session(id: "old", title: "Old preview", cwd: "/test", phase: .ready, workers: [server, one]),
        ]
        sample.all = [server, one, browser, helper, docker, other, one]
        sample.systemWorkers = [worker(99, "WindowServer", 5, 200)]
        let tree = UsageTree(sample)
        func group(_ kind: UsageGroup) -> UsageNode { tree.groups.first { $0.id == kind.rawValue }! }
        precondition(tree.measured.count == 7 && tree.measured.bytes == 7000)
        precondition(group(.active).bytes == 300 && group(.inactive).bytes == 6200)
        precondition(group(.docker).count == 1 && group(.virtual).count == 1)
        precondition(group(.browsers).raw == 270 && group(.system).count == 1)
        precondition(tree.memoryDifference == -2000)
        precondition(
            abs(tree.cpuDifference + tree.measured.raw / Double(CPUUsage.logicalCPUs) - sample.cpu) < 0.0001)
        let rows = tree.lines(expanded: [], sort: .memory, ascending: false, query: "")
        precondition(rows.first?.id == "inactive")
        let found = tree.lines(expanded: [], sort: .cpu, ascending: false, query: "PID 202")
        precondition(found.first?.id == "browsers" && found.last?.node.pid == 202 && found.count == 3)
        precondition(found[0].node.bytes == 100)
        let open = tree.lines(expanded: ["active"], sort: .cpu, ascending: false, query: "")
        precondition(open[0].id == "browsers" && open.count == rows.count + 1)
        let visible = tree.lines(expanded: [], sort: .cpu, ascending: true, query: "Old preview")
        precondition(visible.last?.node.pid == 102 && visible.count == 4)

        let nav = Store()
        nav.paused = true
        nav.sample = sample
        nav.go(.system)
        nav.options.usageExpanded = ["active"]
        nav.options.usageSort = .memory
        nav.query = "Compile"
        nav.inspect(sample.sessions[0])
        precondition(nav.page == .sessions && nav.selection == "running")
        nav.goBack()
        precondition(nav.page == .system && nav.query == "Compile")
        precondition(nav.options.usageExpanded == ["active"] && nav.options.usageSort == .memory)
        nav.goForward()
        precondition(nav.page == .sessions && nav.selection == "running")
        var sampler = ServiceSampler()
        let input = "  88  400  1 Wed Nov 25 19:58:00 2026  22:03.40  520 Example Service\n"
        let first = sampler.read(input, at: 10)
        precondition(first.count == 1 && !first[0].cpuMeasured && first[0].ram == 520 * 1024)
        let second = sampler.read(input.replacingOccurrences(of: "03.40", with: "04.40"), at: 14)
        precondition(second[0].cpuMeasured && abs(second[0].cpu - 25) < 0.001)
        let reused = sampler.read(input.replacingOccurrences(of: "19:58", with: "19:59"), at: 16)
        precondition(!reused[0].cpuMeasured)
        precondition(
            sampler.read("bad input\n" + input.replacingOccurrences(of: "88 ", with: "501 "), at: 18).isEmpty)
        print(
            "PASS system tree, mixed projects, VM ownership, deduplication, search, sorting, counters and signed differences"
        )
    }

    static func live() {
        let sampler = Sampler()
        _ = sampler.sample(includeServices: true)
        Thread.sleep(forTimeInterval: 3)
        let sample = sampler.sample(includeServices: true)
        let store = Store()
        store.sample = sample
        let tree = store.usageTree
        let processes = Set((sample.all + sample.systemWorkers).map(\.id))
        precondition(tree.measured.count == processes.count)
        precondition(Int64(tree.measured.bytes) + tree.memoryDifference == Int64(sample.used))
        precondition(sample.systemWorkers.contains { $0.cpuMeasured })
        precondition(sample.systemWorkers.allSatisfy { $0.owner.isEmpty && $0.cwd.isEmpty && $0.kind == 0 })
        print("Measured", processes.count, "processes. System services", sample.systemWorkers.count)
        for group in tree.groups.sorted(by: { $0.raw > $1.raw }) {
            print(group.id, group.count, CPUUsage(raw: group.raw).macText, sizeText(group.bytes))
        }
        print(
            "Mac", CPUUsage(system: sample.cpu).macText, sizeText(sample.used), "Difference",
            tree.cpuDifference,
            Double(tree.memoryDifference) / 1_073_741_824, "GB")
        print("PASS live sample totals")
    }
}
