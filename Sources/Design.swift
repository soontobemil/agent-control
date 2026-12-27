import Charts
import SwiftUI

extension Phase {
    var color: Color {
        switch self {
        case .working: return .green
        case .attention: return .orange
        case .stopped: return .red
        default: return .secondary
        }
    }
}
struct StatusText: View {
    let phase: Phase
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(phase.color).frame(width: 7, height: 7)
            Text(ui(phase.rawValue)).lineLimit(1).foregroundStyle(
                phase == .attention ? Color.orange : Color.primary)
        }.font(.callout)
    }
}
struct History: View {
    var values: [Double]
    var top: Double = 100
    var tint: Color
    var body: some View {
        Chart {
            ForEach(values.indices, id: \.self) { i in
                LineMark(x: .value("Sample", i), y: .value("Value", values[i]))
                    .foregroundStyle(tint).lineStyle(StrokeStyle(lineWidth: 1.4))
            }
        }
        .chartYScale(domain: 0...top)
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .frame(width: 56, height: 23)
        .accessibilityHidden(true)
    }
}
struct CPUCell: View {
    let raw: Double?
    var body: some View {
        if let raw {
            let usage = CPUUsage(raw: raw)
            VStack(alignment: .trailing, spacing: 1) {
                Text(usage.macText)
                Text(usage.rawText).font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.8).monospacedDigit()
            .help(usage.detail).accessibilityLabel(usage.detail)
        } else {
            Text("—")
        }
    }
}

struct MacStatus: View {
    @ObservedObject var store: Store
    var body: some View {
        let s = store.sample
        let usage = CPUUsage(system: s.cpu)
        HStack(spacing: 15) {
            VStack(alignment: .leading, spacing: 3) {
                Text(
                    store.paused
                        ? ui("Monitoring paused") : bilingual("\(s.working) working", "작업 중 \(s.working)개")
                )
                .fontWeight(.medium)
                Text(bilingual("\(s.waiting) need input", "입력 필요 \(s.waiting)개")).foregroundStyle(
                    .secondary)
            }.help(ui("Includes visible and hidden subagents across projects."))
            History(
                values: store.concurrency, top: max(3, (store.concurrency.max() ?? 0) + 1), tint: .green)
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(store.cpu.isEmpty ? "CPU —" : "CPU \(usage.macText)").fontWeight(.medium)
                    if !store.cpu.isEmpty {
                        Text(usage.rawText).foregroundStyle(.secondary).font(.caption)
                    }
                }.help(store.cpu.isEmpty ? "CPU" : usage.detail)
                Text(bilingual("\(s.busyWorkers) busy workers", "프로세스 \(s.busyWorkers)개 작업 중"))
                    .foregroundStyle(
                        .secondary)
            }
            History(values: store.cpu, tint: .accentColor)
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text(bilingual("Memory \(sizeText(s.used))", "메모리 \(sizeText(s.used))")).fontWeight(.medium)
                Text(bilingual("\(s.pressureLabel) pressure", "메모리 압력 \(ui(s.pressureLabel))"))
                    .foregroundStyle(
                        .secondary)
            }
            History(values: store.memory, tint: s.pressure > 1 ? .orange : .green)
            Spacer(minLength: 0)
            Button(ui("System Usage"), systemImage: "gauge.with.dots.needle.67percent") {
                store.go(.system)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).help(ui("System Usage") + " (⌘6)")
            if store.zoom != 100 {
                Button("\(store.zoom)%") { store.changeZoom(0) }.help(ui("Reset zoom")).controlSize(.small)
            }
            if s.stamp != .distantPast {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(
                        bilingual(
                            "Swap \(s.swap == 0 ? "0 MB":sizeText(s.swap))",
                            "스왑 \(s.swap == 0 ? "0 MB":sizeText(s.swap))"))
                    Text(s.stamp.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
                }
            }
        }
        .font(.callout).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
        .padding(.horizontal, 16).padding(.vertical, 10).fixedSize(horizontal: false, vertical: true)
    }
}
struct ProjectFilters: View {
    @ObservedObject var store: Store
    @State private var thresholds = false
    private var advanced: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Toggle(store.projectFilter.cpuLabel, isOn: $store.options.projectFilter.cpu)
                Spacer()
                Picker(ui("Minimum CPU"), selection: $store.options.projectFilter.cpuMinimum) {
                    ForEach([0.1, 1, 5, 10, 25, 50, 100], id: \.self) { n in
                        Text(String(format: "%g%%", n)).tag(n)
                    }
                }.labelsHidden().fixedSize().onChange(of: store.projectFilter.cpuMinimum) {
                    store.options.projectFilter.cpu = true
                }
            }
            HStack {
                Toggle(store.projectFilter.memoryLabel, isOn: $store.options.projectFilter.memory)
                Spacer()
                Picker(ui("Minimum Memory"), selection: $store.options.projectFilter.memoryMB) {
                    ForEach([0, 100, 256, 512, 1024, 2048, 4096, 8192], id: \.self) { n in
                        Text(n == 0 ? ui("Any usage") : sizeText(UInt64(n) * 1_048_576)).tag(n)
                    }
                }.labelsHidden().fixedSize().onChange(of: store.projectFilter.memoryMB) {
                    store.options.projectFilter.memory = true
                }
            }
            Picker(ui("Match"), selection: $store.options.projectFilter.requireAll) {
                Text(ui("Match Any")).tag(false)
                Text(ui("Match All")).tag(true)
            }.pickerStyle(.segmented).labelsHidden().disabled(
                !store.projectFilter.cpu || !store.projectFilter.memory)
            if store.tree {
                Picker(ui("Sort"), selection: $store.options.projectFilter.sort) {
                    ForEach(ProjectSort.allCases, id: \.self) { mode in Text(ui(mode.rawValue)).tag(mode) }
                }.onChange(of: store.projectFilter.sort) { store.options.projectFilter.ascending = false }
            }
            HStack {
                Button(ui("Clear Filters")) {
                    clear()
                    thresholds = false
                }
                Spacer()
                Button(ui("Done")) { thresholds = false }.keyboardShortcut(.defaultAction)
            }
        }.toggleStyle(.checkbox).padding(16).frame(width: 290)
    }
    func clear() {
        store.options.projectFilter.cpu = false
        store.options.projectFilter.memory = false
    }
    var body: some View {
        let filter = store.projectFilter
        let scope = Binding(get: { store.projectFilter.scope }, set: store.setScope)
        let counts = store.scopeCounts
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Picker(ui("Status"), selection: scope) {
                    ForEach(ProjectScope.allCases, id: \.self) { mode in
                        Text(
                            "\(mode == .all ? bilingual("All","전체") : ui(mode.rawValue))  \(counts[mode,default:0])"
                        ).tag(mode)
                    }
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer()
                Button(ui("Thresholds"), systemImage: "slider.horizontal.3") { thresholds.toggle() }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .help(ui("Set CPU and memory thresholds")).popover(isPresented: $thresholds) { advanced }
            }
            if filter.cpu || filter.memory {
                HStack {
                    Text(
                        [filter.cpu ? filter.cpuLabel : nil, filter.memory ? filter.memoryLabel : nil]
                            .compactMap { $0 }
                            .joined(
                                separator: filter.requireAll
                                    ? bilingual(" and ", " 및 ") : bilingual(" or ", " 또는 ")
                            )
                    )
                    .foregroundStyle(.secondary)
                    Button(ui("Clear")) { clear() }.buttonStyle(.link)
                }.font(.callout)
            }
        }.padding(.horizontal, 16).padding(.vertical, 10)
    }
}
struct FilterEmpty: View {
    @ObservedObject var store: Store
    var body: some View {
        ContentUnavailableView {
            Label(ui("No Matching Sessions"), systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            Text(
                store.query.isEmpty
                    ? ui("No sessions currently meet these conditions.")
                    : ui("Try changing the filters or search text."))
        } actions: {
            Button(ui("Clear Filters")) {
                store.options.projectFilter = ProjectFilter(sort: .memory)
                store.query = ""
            }
        }
    }
}
struct SessionTable: View {
    @ObservedObject var store: Store
    private var order: [KeyPathComparator<Session>] { store.options.sessionOrder }
    private var rows: [Session] {
        let filtered = store.visible
        return order.isEmpty ? filtered : filtered.sorted(using: order)
    }
    // Row selection stays local. Only an explicit Open action activates the provider.
    private func cell<V: View>(
        _ s: Session, alignment: Alignment = .leading, @ViewBuilder content: () -> V
    )
        -> some View
    {
        Button {
            store.inspect(s)
        } label: {
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment).contentShape(
                Rectangle())
        }
        .buttonStyle(.plain)
        .help(ui("Show Details"))
        .contextMenu {
            Button(bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")) { store.open(s) }
            Button(ui("Show Details")) { store.inspect(s) }
            Button(bilingual("Ask about this session…", "이 세션에 질문하기…")) { store.askAbout(s) }
            Button(ui("Edit Task Name…")) { store.renaming = s }
            if let route = s.route { Button(ui("Copy Session Link")) { store.copyLink(route) } }
            Button(ui("Copy Session ID")) { store.copyID(s) }
            if !s.isChild { ProjectMenu(store: store, id: s.id) }
            Divider()
            DeleteSessionButton(store: store, session: s)
        }
    }
    private func name(_ s: Session) -> some View {
        cell(s) {
            HStack(spacing: 9) {
                SessionIcon(session: s, edge: 30 * store.scale)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.displayName).font(.system(size: 13 * store.scale, weight: .medium)).lineLimit(1)
                        .truncationMode(
                            s.repeated ? .middle : .tail)
                    Text(s.activityLine).font(.system(size: 11 * store.scale)).foregroundStyle(.secondary)
                        .lineLimit(
                            1)
                }
            }.padding(.vertical, 4)
        }
    }
    private var table: some View {
        let current = rows
        return Table(current, selection: $store.selection, sortOrder: $store.options.sessionOrder) {
            TableColumn(ui("Task"), value: \.taskName) { s in name(s) }.width(min: 192, ideal: 340)
            TableColumn(ui("Status"), value: \.stateName) { s in
                cell(s) { StatusText(phase: s.phase) }
            }.width(min: 90, ideal: 104, max: 125)
            TableColumn("CPU", value: \.cpu) { s in
                cell(s, alignment: .trailing) {
                    CPUCell(raw: s.workers.isEmpty ? nil : s.cpu)
                }
            }.width(min: 70, ideal: 80, max: 96)
            TableColumn(ui("Memory"), value: \.ram) { s in
                cell(s, alignment: .trailing) {
                    Text(sizeText(s.ram)).monospacedDigit().fontWeight(
                        s.ram > 4_294_967_296 ? .semibold : .regular)
                }
            }.width(min: 70, ideal: 86, max: 107)
            TableColumn(ui("Updated"), value: \.updated) { s in
                cell(s, alignment: .trailing) {
                    Text(elapsed(Date().timeIntervalSince1970 - s.updated)).monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }.width(min: 64, ideal: 84, max: 98)
            TableColumn("") { s in
                Button(
                    bilingual("Open in \(s.provider)", "\(s.provider)에서 열기"), systemImage: "arrow.up.right"
                ) { store.open(s) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
            }.width(26)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .contextMenu(forSelectionType: String.self) { ids in
            if let s = current.first(where: { ids.contains($0.id) }) {
                Button(bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")) { store.open(s) }
                Button(ui("Show Details")) { store.inspect(s) }
                Button(bilingual("Ask about this session…", "이 세션에 질문하기…")) { store.askAbout(s) }
                Button(ui("Edit Task Name…")) { store.renaming = s }
                if let route = s.route { Button(ui("Copy Session Link")) { store.copyLink(route) } }
                Button(ui("Copy Session ID")) { store.copyID(s) }
                if !s.isChild { ProjectMenu(store: store, id: s.id) }
                Divider()
                DeleteSessionButton(store: store, session: s)
            }
        } primaryAction: { ids in
            if let s = current.first(where: { ids.contains($0.id) }) { store.open(s) }
        }
        .overlay {
            if current.isEmpty {
                if store.sample.stamp == .distantPast {
                    ProgressView(ui("Reading sessions…"))
                } else if store.projectFilter.enabled {
                    FilterEmpty(store: store)
                } else if !store.query.isEmpty {
                    ContentUnavailableView.search(text: store.query)
                } else {
                    ContentUnavailableView(
                        store.page == .attention ? ui("No sessions need input") : ui("No sessions here"),
                        systemImage: store.page.icon)
                }
            }
        }
    }
    private var list: some View {
        VStack(spacing: 0) {
            if store.page == .sessions { ProjectFilters(store: store) }
            if store.tree { SessionTree(store: store) } else { table }
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { frame in
                let compact = frame.size.width < (store.tree ? 758 : 900)
                let selected = store.showInspector ? store.selected : nil
                let detail = selected != nil && (!compact || store.selection != nil)
                HStack(spacing: 0) {
                    if !compact || !detail { list }
                    if detail, let selected {
                        if !compact { Divider() }
                        VStack(spacing: 0) {
                            if compact {
                                Button(ui("Back"), systemImage: "chevron.left") {
                                    store.showInspector = false
                                }
                                .buttonStyle(.link).frame(maxWidth: .infinity, alignment: .leading).padding(
                                    12)
                            }
                            Inspector(store: store, s: selected).id(selected.id)
                        }.frame(width: compact ? nil : min(336, max(256, frame.size.width * 0.30)))
                            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                    }
                }.frame(width: frame.size.width, height: frame.size.height)
            }
            Divider()
            if let top = store.sample.servers.first(where: { $0.owner.isEmpty }), top.ram > 4_294_967_296 {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(
                        bilingual(
                            "Unassigned server on port \(String(top.port)) is using \(sizeText(top.ram)).",
                            "포트 \(top.port)의 미지정 서버가 메모리 \(sizeText(top.ram))를 사용 중입니다.")
                    ).lineLimit(1)
                    Spacer()
                    Button(bilingual("Review server", "서버 확인")) { store.review(top) }.controlSize(.small)
                }.font(.callout).padding(.vertical, 7).padding(.horizontal, 16)
                Divider()
            }
            MacStatus(store: store)
        }
    }
}
