import AppKit
import SwiftUI

enum UsageGroup: String {
    case active, inactive, browsers, docker, virtual, apps, background, system
    var title: String {
        switch self {
        case .active: return bilingual("Active projects", "활성 프로젝트")
        case .inactive: return bilingual("Inactive projects", "비활성 프로젝트")
        case .browsers: return bilingual("Browsers", "브라우저")
        case .docker: return "Docker"
        case .virtual: return bilingual("Other virtual machines", "기타 가상 머신")
        case .apps: return bilingual("Other apps", "기타 앱")
        case .background: return bilingual("Background processes", "백그라운드 프로세스")
        case .system: return "macOS"
        }
    }
    var symbol: String {
        switch self {
        case .active: return "folder.fill"
        case .inactive: return "folder"
        case .browsers: return "globe"
        case .docker: return "shippingbox"
        case .virtual: return "rectangle.on.rectangle"
        case .apps: return "square.grid.2x2"
        case .background: return "gearshape.2"
        case .system: return "desktopcomputer"
        }
    }
}

struct UsageNode: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let children: [UsageNode]
    let sessionID: String?
    let pid: Int32?
    let count: Int
    let raw: Double
    let bytes: UInt64
    let hasCPU: Bool
    let hasMemory: Bool

    init(_ w: Worker) {
        id = "pid:" + w.id
        pid = w.pid
        sessionID = nil
        title = w.name.isEmpty ? "PID \(w.pid)" : w.name
        symbol = "terminal"
        children = []
        count = 1
        hasCPU = w.cpuMeasured && w.measured
        hasMemory = w.measured
        raw = hasCPU ? w.cpu : 0
        bytes = hasMemory ? w.ram : 0
    }

    init(_ id: String, _ title: String, _ symbol: String, _ children: [UsageNode], sessionID: String? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.children = children
        self.sessionID = sessionID
        pid = nil
        count = children.reduce(0) { $0 + $1.count }
        raw = children.reduce(0) { $0 + $1.raw }
        bytes = children.reduce(0) { $0 + $1.bytes }
        hasCPU = children.contains(where: \.hasCPU)
        hasMemory = children.contains(where: \.hasMemory)
    }
}

struct UsageLine: Identifiable {
    let node: UsageNode
    let depth: Int
    let open: Bool
    var id: String { node.id }
}

struct UsageTree {
    let groups: [UsageNode]
    let measured: UsageNode
    // These are signed differences, never new processes. Physical footprints
    // can include compressed or swapped memory and exceed resident RAM.
    let cpuDifference: Double
    let memoryDifference: Int64

    init(_ sample: Sample, links: [String: ProjectRef] = [:], apps: [Int32: String] = [:]) {
        var seen = Set<String>()
        var buckets = [UsageGroup: [UsageNode]]()
        let forest = SessionForest(
            sample.sessions, page: .sessions, activeOnly: false, query: "", links: links)
        // The same project can have both active sessions and old preview servers.
        // Give the current worker to the active session first, then exclude it everywhere else.
        for group in [UsageGroup.active, .inactive] {
            for project in forest.projects {
                var sessions = [UsageNode]()
                func collect(_ branch: SessionBranch) {
                    let s = branch.session
                    if s.active == (group == .active) {
                        let leaves = s.workers.filter { seen.insert($0.id).inserted }.map(UsageNode.init)
                        if !leaves.isEmpty {
                            sessions.append(
                                UsageNode(
                                    "session:" + s.id, s.displayName, "bubble.left", leaves, sessionID: s.id))
                        }
                    }
                    branch.children.forEach(collect)
                }
                project.roots.forEach(collect)
                if !sessions.isEmpty {
                    buckets[group, default: []].append(
                        UsageNode(
                            group.rawValue + ":" + project.id,
                            project.name, "folder.fill", sessions))
                }
            }
        }

        let index = Dictionary(sample.all.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        var names = [UsageGroup: [String: [UsageNode]]]()
        for w in sample.all where seen.insert(w.id).inserted {
            let (group, title) = Self.owner(w, index: index, apps: apps)
            names[group, default: [:]][title, default: []].append(UsageNode(w))
        }
        for w in sample.systemWorkers where seen.insert(w.id).inserted {
            names[.system, default: [:]][w.name, default: []].append(UsageNode(w))
        }
        for (group, families) in names {
            for (title, leaves) in families {
                if leaves.count == 1, leaves[0].title == title {
                    buckets[group, default: []].append(leaves[0])
                } else {
                    buckets[group, default: []].append(
                        UsageNode(
                            "family:" + group.rawValue + ":" + title,
                            title, group == .system || group == .background ? "gearshape" : "app", leaves))
                }
            }
        }
        groups = buckets.map { UsageNode($0.key.rawValue, $0.key.title, $0.key.symbol, $0.value) }
        measured = UsageNode("all", "", "", groups)
        cpuDifference = sample.cpu - measured.raw / Double(CPUUsage.logicalCPUs)
        memoryDifference = Int64(sample.used) - Int64(measured.bytes)
    }

    static let browsers = [
        "Google Chrome", "Safari", "Firefox", "Microsoft Edge",
        "Brave Browser", "Aside", "Arc", "Chromium", "Vivaldi", "Opera", "Orion", "Dia", "Zen",
    ]
    private static func owner(_ w: Worker, index: [Int32: Worker], apps: [Int32: String]) -> (
        UsageGroup, String
    ) {
        var current = w
        var application: String?
        for _ in 0..<24 {
            let name = current.name
            if current.kind == 4 {
                return current.dockerVM
                    ? (.docker, bilingual("Docker virtual machine", "Docker 가상 머신"))
                    : (.virtual, bilingual("Virtual machine", "가상 머신"))
            }
            if name.hasPrefix("com.docker.") || name == "Docker" || name.hasPrefix("Docker Desktop") {
                return (.docker, "Docker Desktop")
            }
            if let browser = browsers.first(where: { name == $0 || name.hasPrefix($0 + " ") }) {
                return (.browsers, browser)
            }
            if let app = apps[current.pid], !app.isEmpty {
                application = app
                break
            }
            guard let parent = index[current.parent], parent.pid != current.pid, parent.born <= current.born
            else { break }
            current = parent
        }
        if let application { return (.apps, application) }
        return (.background, w.name)
    }

    func lines(expanded: Set<String>, sort: ProjectSort, ascending: Bool, query: String) -> [UsageLine] {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        func earlier(_ a: UsageNode, _ b: UsageNode) -> Bool {
            let knownA = sort == .memory ? a.hasMemory : a.hasCPU
            let knownB = sort == .memory ? b.hasMemory : b.hasCPU
            if knownA != knownB { return knownA }
            if sort == .memory && a.bytes != b.bytes {
                return ascending ? a.bytes < b.bytes : a.bytes > b.bytes
            }
            if sort == .cpu && a.raw != b.raw { return ascending ? a.raw < b.raw : a.raw > b.raw }
            if a.title != b.title { return a.title.localizedStandardCompare(b.title) == .orderedAscending }
            return a.id < b.id
        }
        var output = [UsageLine]()
        func append(_ node: UsageNode, depth: Int, showAll: Bool) {
            let match =
                showAll || node.title.localizedCaseInsensitiveContains(filter)
                || node.pid.map { "PID \($0)".localizedCaseInsensitiveContains(filter) } == true
            let open = !node.children.isEmpty && (!filter.isEmpty || expanded.contains(node.id))
            let start = output.count
            output.append(UsageLine(node: node, depth: depth, open: open))
            if open {
                for child in node.children.sorted(by: earlier) {
                    append(child, depth: depth + 1, showAll: match)
                }
            }
            if !match && output.count == start + 1 { output.removeLast() }
        }
        for group in groups.sorted(by: earlier) { append(group, depth: 0, showAll: filter.isEmpty) }
        return output
    }
}

func memoryText(_ n: UInt64) -> String {
    if n == 0 { return "0 MB" }
    if n < 1_048_576 { return "<1 MB" }
    return sizeText(n)
}

private struct UsageBar: View {
    let fraction: Double
    let tint: Color
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.secondary.opacity(0.14))
                if fraction > 0 {
                    Capsule().fill(tint).frame(width: max(2, geometry.size.width * min(1, fraction)))
                }
            }
        }.frame(height: 5).accessibilityHidden(true)
    }
}

private struct SystemTotals: View {
    let sample: Sample
    let ready: Bool
    private func metric(
        _ name: String, value: String, extra: String, available: String, fraction: Double, tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).fontWeight(.semibold)
                Text(value).font(.title2.weight(.semibold))
                Spacer(minLength: 0)
                Text(extra).font(.callout).foregroundStyle(.secondary)
            }
            UsageBar(fraction: fraction, tint: tint)
            Text(available).font(.callout).foregroundStyle(.secondary)
        }
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
    }
    var body: some View {
        let cpu = CPUUsage(system: sample.cpu)
        let idle = CPUUsage(system: 100 - cpu.mac).macText
        let total = memoryText(sample.total)
        let fraction = Double(sample.used) / max(1, Double(sample.total))
        let percent = String(format: "%.1f%%", fraction * 100)
        let available = memoryText(sample.total - min(sample.used, sample.total))
        HStack(spacing: 22) {
            metric(
                "CPU", value: ready ? cpu.macText : "—", extra: ready ? cpu.rawText : "",
                available: ready
                    ? bilingual(
                        "\(idle) idle · \(cpu.cores) logical cores", "유휴 \(idle) · 논리 코어 \(cpu.cores)개")
                    : bilingual("Measuring…", "측정 중…"),
                fraction: ready ? cpu.mac / 100 : 0, tint: .blue)
            Divider()
            metric(
                ui("Memory"), value: memoryText(sample.used),
                extra: bilingual("\(percent) of \(total)", "전체 \(total) 중 \(percent)"),
                available: bilingual(
                    "\(available) available · \(ui(sample.pressureLabel)) pressure",
                    "가용 \(available) · 메모리 압력 \(ui(sample.pressureLabel))"),
                fraction: fraction, tint: .teal)
        }.padding(.horizontal, 21).padding(.vertical, 16).fixedSize(horizontal: false, vertical: true)
    }
}

private struct UsageRow: View {
    let line: UsageLine
    let store: Store
    let searching: Bool
    let width: CGFloat
    let ready: Bool
    var node: UsageNode { line.node }
    var main: Bool { line.depth == 0 }
    var size: CGFloat { min(1.18, store.scale) }
    private static let browserIcons: [String: NSImage] = {
        var icons = [String: NSImage]()
        for app in UsageTree.browsers { icons[app] = Marks.app(app) }
        return icons
    }()
    @ViewBuilder var mark: some View {
        if main && line.id == UsageGroup.docker.rawValue {
            DockerIcon(edge: 19 * size)
        } else if line.depth == 1, let icon = Self.browserIcons[node.title] {
            Image(nsImage: icon).renderingMode(.original).resizable().scaledToFit().frame(
                width: 19 * size, height: 19 * size)
        } else if let sid = node.sessionID, let session = store.sample.sessions.first(where: { $0.id == sid })
        {
            SessionIcon(session: session, edge: 19 * size)
        } else {
            Image(systemName: node.symbol).font(.system(size: (main ? 16 : 13) * size))
                .foregroundStyle(main || node.symbol == "folder.fill" ? Color.accentColor : Color.secondary)
        }
    }
    var name: some View {
        HStack(spacing: 7) {
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                .rotationEffect(.degrees(line.open ? 90 : 0))
                .frame(width: 13).foregroundStyle(.secondary).opacity(node.children.isEmpty ? 0 : 1)
            mark.frame(width: 21 * size)
            Text(node.title).truncationMode(.middle)
                .font(.system(size: 13 * size, weight: main ? .semibold : .regular))
            if let pid = node.pid {
                Text("PID \(String(pid))").font(.caption).foregroundStyle(.secondary).fixedSize()
            } else {
                Text(String(node.count)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }.padding(.leading, CGFloat(line.depth) * 19 * size)
    }
    var readings: some View {
        let cpu = CPUUsage(raw: node.raw)
        let share = Double(node.bytes) / max(1, Double(store.sample.total))
        return HStack(spacing: 22) {
            HStack(spacing: 9) {
                UsageBar(fraction: ready && node.hasCPU ? cpu.mac / 100 : 0, tint: .blue)
                CPUCell(raw: ready && node.hasCPU ? node.raw : nil).frame(
                    width: 76 * size, alignment: .trailing)
            }.frame(width: width)
            HStack(spacing: 9) {
                UsageBar(fraction: share, tint: .teal)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(node.hasMemory ? memoryText(node.bytes) : "—")
                    if node.hasMemory {
                        Text(share > 0 && share < 0.0005 ? "<0.1%" : String(format: "%.1f%%", share * 100))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }.frame(width: 76 * size, alignment: .trailing)
            }.frame(width: width)
        }.font(.system(size: 12.5 * size, weight: main ? .semibold : .regular)).monospacedDigit()
    }
    var body: some View {
        HStack(spacing: 8) {
            if node.children.isEmpty || searching {
                name.frame(maxWidth: .infinity).frame(minHeight: 36 * size).help(node.title)
            } else {
                Button {
                    if line.open {
                        store.options.usageExpanded.remove(line.id)
                    } else {
                        store.options.usageExpanded.insert(line.id)
                    }
                } label: {
                    name.frame(maxWidth: .infinity).frame(minHeight: 36 * size).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(node.title)
            }
            if let sid = node.sessionID {
                Button {
                    if let session = store.sample.sessions.first(where: { $0.id == sid }) {
                        store.inspect(session)
                    }
                } label: {
                    Image(systemName: "arrow.right.circle")
                }
                .buttonStyle(.borderless).help(ui("Show Details")).accessibilityLabel(ui("Show Details"))
            }
            Button {
                store.askAbout(node)
            } label: {
                Image(systemName: "text.bubble")
            }.buttonStyle(.borderless).foregroundStyle(.secondary)
                .help(bilingual("Ask about ", "질문하기 · ") + node.title)
                .accessibilityLabel(bilingual("Ask about ", "질문하기 · ") + node.title)
            readings
        }.lineLimit(1).padding(.horizontal, 20).padding(.vertical, main ? 5 : 2)
            .background(main ? Color.secondary.opacity(0.045) : .clear)
    }
}

struct SystemUsagePage: View {
    @ObservedObject var store: Store
    @State private var about = false
    var ready: Bool { !store.cpu.isEmpty }

    private func column(_ key: ProjectSort, _ name: String, _ width: CGFloat) -> some View {
        Button {
            if store.options.usageSort == key {
                store.options.usageAscending.toggle()
            } else {
                store.options.usageSort = key
                store.options.usageAscending = false
            }
        } label: {
            HStack(spacing: 4) {
                if store.options.usageSort == key {
                    Image(systemName: store.options.usageAscending ? "arrow.up" : "arrow.down")
                }
                Text(name)
            }.frame(width: width, alignment: .trailing).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .foregroundStyle(store.options.usageSort == key ? Color.accentColor : Color.secondary)
    }

    private func balance(_ tree: UsageTree, width: CGFloat) -> some View {
        let bytes = tree.memoryDifference
        let delta = tree.cpuDifference
        let negative = bytes < 0 || (ready && delta < -0.05)
        let label = negative ? bilingual("Measurement difference", "측정 차이") : bilingual("Unattributed", "미분류")
        let percent = abs(delta) < 0.05 ? "0.0%" : String(format: "%+.1f%%", delta)
        return HStack(spacing: 0) {
            Button {
                about.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(label)
                    Image(systemName: "info.circle")
                }
            }.buttonStyle(.plain).popover(isPresented: $about) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(bilingual("How totals work", "전체 사용량 계산 방법")).font(.headline)
                    Text(
                        bilingual(
                            "Each process is counted once. Active and inactive branches split sessions by activity, even within one project. Search keeps the full totals.",
                            "프로세스는 한 번만 계산합니다. 같은 프로젝트도 세션의 활동 상태에 따라 나뉩니다. 검색해도 전체 합계는 유지됩니다."))
                    Text(
                        bilingual(
                            "The difference is the Mac total minus all measured processes. It includes kernel work, inaccessible processes and sampling gaps. A dash means no reading yet.",
                            "Mac 전체 사용량에서 측정된 프로세스 합계를 뺀 값입니다. 커널 작업, 접근이 제한된 프로세스, 측정 시점 차이가 포함됩니다. 대시는 측정값이 없다는 뜻입니다."
                        ))
                    Text(
                        bilingual(
                            "App memory is footprint. macOS services show resident memory. Shared, compressed or swapped pages can make their sum higher than physical memory in use. A negative difference corrects that overlap.",
                            "앱은 메모리 사용량을, macOS 서비스는 상주 메모리를 표시합니다. 공유·압축·스왑 때문에 합계가 실제 사용량을 넘으면 차이를 음수로 표시합니다."
                        ))
                    Text(
                        bilingual(
                            "CPU uses all logical cores. The smaller raw figure counts 100% per core. Memory percentages use installed RAM.",
                            "CPU는 Mac 전체 기준이며 아래 수치는 코어 하나를 100%로 계산합니다. 메모리 비율은 전체 RAM 기준입니다."))
                }.fixedSize(horizontal: false, vertical: true).frame(width: 320, alignment: .leading).padding(
                    16)
            }
            Spacer(minLength: 0)
            Text(ready ? percent : "—").frame(width: width, alignment: .trailing)
            Text((bytes < 0 ? "−" : bytes > 0 ? "+" : "") + memoryText(bytes.magnitude)).frame(
                width: width + 22, alignment: .trailing)
        }.font(.callout).monospacedDigit().foregroundStyle(.secondary)
            .lineLimit(1).padding(.horizontal, 20).padding(.top, 5).padding(.bottom, 9)
    }

    var body: some View {
        let sample = store.sample
        let tree = store.usageTree
        let filter = store.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = tree.lines(
            expanded: store.options.usageExpanded, sort: store.options.usageSort,
            ascending: store.options.usageAscending, query: filter)
        let count = tree.measured.count
        GeometryReader { frame in
            let width = max(105, min(198, frame.size.width * 0.19))
            VStack(spacing: 0) {
                SystemTotals(sample: sample, ready: ready)
                Divider()
                HStack(spacing: 0) {
                    Text(bilingual("Processes", "프로세스")).fontWeight(.medium)
                    Text("  \(count)").foregroundStyle(.secondary).monospacedDigit()
                    if filter.isEmpty {
                        let expand = store.options.usageExpanded.isEmpty
                        Button {
                            store.options.usageExpanded = expand ? Set(tree.groups.map(\.id)) : []
                        } label: {
                            Image(
                                systemName: expand
                                    ? "arrow.up.left.and.arrow.down.right"
                                    : "arrow.down.right.and.arrow.up.left")
                        }.buttonStyle(.borderless).padding(.leading, 10)
                            .help(expand ? bilingual("Expand groups", "그룹 펼치기") : ui("Collapse All"))
                    } else {
                        Text(bilingual("  ·  Totals include all processes", "  ·  전체 프로세스 기준"))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button {
                        store.ask = AskSnapshot(sample: sample, ready: ready, groups: tree.groups)
                    } label: {
                        Label(bilingual("Ask about this Mac", "이 Mac에 질문하기"), systemImage: "text.bubble")
                    }.buttonStyle(.borderless).disabled(sample.stamp == .distantPast)
                    column(.cpu, "CPU", width)
                    column(.memory, ui("Memory"), width + 22)
                }.font(.callout).lineLimit(1).padding(.horizontal, 20).padding(.vertical, 9)
                Divider()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { line in
                            UsageRow(
                                line: line, store: store, searching: !filter.isEmpty, width: width,
                                ready: ready)
                            if line.depth == 0 && !line.open { Divider() }
                        }
                    }
                }.overlay {
                    if sample.stamp == .distantPast {
                        ProgressView()
                    } else if rows.isEmpty {
                        ContentUnavailableView(
                            bilingual("No matching processes", "일치하는 프로세스 없음"), systemImage: "magnifyingglass"
                        )
                    }
                }
                Divider()
                HStack(spacing: 0) {
                    Text(bilingual("Measured processes", "프로세스 합계"))
                    Spacer(minLength: 0)
                    let percent = tree.measured.raw / Double(CPUUsage.logicalCPUs)
                    Text(ready && tree.measured.hasCPU ? String(format: "%.1f%%", percent) : "—")
                        .frame(width: width, alignment: .trailing)
                    Text(tree.measured.hasMemory ? memoryText(tree.measured.bytes) : "—")
                        .frame(width: width + 22, alignment: .trailing)
                }.font(.callout.weight(.medium)).monospacedDigit().padding(.horizontal, 20).padding(.top, 9)
                balance(tree, width: width)
                Divider()
                HStack {
                    if store.paused {
                        Label(ui("Monitoring paused"), systemImage: "pause.circle")
                    } else if sample.systemWorkers.isEmpty {
                        Text(bilingual("System services not sampled", "시스템 서비스 측정값 없음"))
                    } else {
                        Label(bilingual("This Mac", "이 Mac"), systemImage: "desktopcomputer")
                        if sample.stamp != .distantPast {
                            Text(sample.stamp.formatted(date: .omitted, time: .standard))
                        }
                    }
                    Spacer()
                    let compressed = memoryText(sample.compressed)
                    let swap = memoryText(sample.swap)
                    Text(
                        bilingual(
                            "Compressed \(compressed)  ·  Swap \(swap)", "압축 \(compressed)  ·  스왑 \(swap)"))
                }.font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).padding(.horizontal, 20).padding(.vertical, 10)
            }
        }
    }
}
