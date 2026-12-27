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
            Text(ui(phase.rawValue)).lineLimit(1)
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
struct MacStatus: View {
    @ObservedObject var store: Store
    var body: some View {
        let s = store.sample
        HStack(spacing: 15) {
            VStack(alignment: .leading, spacing: 3) {
                Text(
                    store.paused
                        ? ui("Monitoring paused") : bilingual("\(s.working) working", "작업 중 \(s.working)개")
                )
                .fontWeight(.medium)
                Text(bilingual("\(s.waiting) need input", "입력 필요 \(s.waiting)개")).foregroundStyle(.secondary)
            }.help(ui("Includes visible and hidden subagents across projects."))
            History(values: store.concurrency, top: max(3, (store.concurrency.max() ?? 0) + 1), tint: .green)
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text(store.cpu.isEmpty ? "CPU —" : String(format: "CPU %.0f%%", s.cpu)).fontWeight(.medium)
                Text(bilingual("\(s.busyWorkers) busy workers", "프로세스 \(s.busyWorkers)개 작업 중")).foregroundStyle(
                    .secondary)
            }
            History(values: store.cpu, tint: .accentColor)
            Divider()
            VStack(alignment: .leading, spacing: 3) {
                Text(bilingual("Memory \(sizeText(s.used))", "메모리 \(sizeText(s.used))")).fontWeight(.medium)
                Text(bilingual("\(s.pressureLabel) pressure", "메모리 압력 \(ui(s.pressureLabel))")).foregroundStyle(
                    .secondary)
            }
            History(values: store.memory, tint: s.pressure > 1 ? .orange : .green)
            Spacer(minLength: 0)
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
    private var controls: some View {
        HStack(spacing: 16) {
            Toggle(ui("Active"), isOn: $store.options.projectFilter.active)
                .help(ui("Working or waiting for input, even without a measured process"))
            Toggle(store.projectFilter.cpuLabel, isOn: $store.options.projectFilter.cpu)
                .help(ui("Show sessions using at least this much CPU across their processes"))
            Toggle(store.projectFilter.memoryLabel, isOn: $store.options.projectFilter.memory)
                .help(ui("Include sessions holding memory, even after the agent finishes"))
        }.toggleStyle(.checkbox).fixedSize()
    }
    private var actions: some View {
        HStack(spacing: 10) {
            Picker(ui("Match"), selection: $store.options.projectFilter.requireAll) {
                Text(ui("Match Any")).tag(false)
                Text(ui("Match All")).tag(true)
            }.labelsHidden().pickerStyle(.menu).fixedSize().disabled(store.projectFilter.count < 2)
                .help(
                    ui(
                        "Match Any includes a session if one checked condition is true. Match All requires every checked condition."
                    )
                )
            Menu(ui("Thresholds"), systemImage: "slider.horizontal.3") {
                Picker(ui("Minimum CPU"), selection: $store.options.projectFilter.cpuMinimum) {
                    ForEach([0.1, 1, 5, 10, 25, 50, 100], id: \.self) { n in
                        Text(String(format: "%g%%", n)).tag(n)
                    }
                }
                Picker(ui("Minimum Memory"), selection: $store.options.projectFilter.memoryMB) {
                    ForEach([0, 100, 256, 512, 1024, 2048, 4096, 8192], id: \.self) { n in
                        Text(n == 0 ? ui("Any usage") : sizeText(UInt64(n) * 1_048_576)).tag(n)
                    }
                }
                Divider()
                Button(ui("Reset Thresholds")) {
                    store.options.projectFilter.cpuMinimum = 0.1
                    store.options.projectFilter.memoryMB = 0
                }
            }.labelStyle(.iconOnly).menuIndicator(.hidden).fixedSize().help(ui("Set CPU and memory thresholds"))
            Button(ui("Clear")) { store.options.projectFilter = ProjectFilter() }
                .buttonStyle(.link).disabled(store.projectFilter == ProjectFilter()).help(
                    ui("Reset project filters and tree order"))
            Spacer(minLength: 6)
            if store.tree {
                Picker(ui("Sort"), selection: $store.options.projectFilter.sort) {
                    ForEach(ProjectSort.allCases, id: \.self) { mode in Text(ui(mode.rawValue)).tag(mode) }
                }.labelsHidden().pickerStyle(.menu).fixedSize().help(
                    ui("Sort project folders and sessions by combined usage, including subagents"))
            }
        }
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                controls
                actions
            }
            VStack(alignment: .leading, spacing: 8) {
                controls
                actions
            }
        }.font(.callout).controlSize(.regular).padding(.horizontal, 16).padding(.vertical, 9)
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
            Button(ui("Clear Filters")) { store.options.projectFilter = ProjectFilter() }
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
    // A click opens exactly the immutable row the user saw. Selection changes from a
    // search, a keyboard arrow, or a data refresh must never activate another app.
    private func cell<V: View>(_ s: Session, alignment: Alignment = .leading, @ViewBuilder content: () -> V)
        -> some View
    {
        Button {
            store.open(s)
        } label: {
            content().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment).contentShape(
                Rectangle())
        }
        .buttonStyle(.plain)
        .help(bilingual("Open \(s.displayName) in \(s.provider)", "\(s.provider)에서 \(s.displayName) 열기"))
        .contextMenu {
            Button(bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")) { store.open(s) }
            Button(ui("Show Details")) { store.inspect(s) }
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
                    Text(s.workers.isEmpty ? "—" : String(format: "%.1f%%", s.cpu)).monospacedDigit()
                }
            }.width(min: 58, ideal: 72, max: 92)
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
                HStack(spacing: 10) {
                    Button(ui("Show Details"), systemImage: "info.circle") { store.inspect(s) }.help(
                        bilingual("Inspect \(s.taskName)", "\(s.taskName) 세부 정보"))
                    DeleteSessionButton(store: store, session: s)
                }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }.width(55)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .contextMenu(forSelectionType: String.self) { ids in
            if let s = current.first(where: { ids.contains($0.id) }) {
                Button(bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")) { store.open(s) }
                Button(ui("Show Details")) { store.inspect(s) }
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
    var body: some View {
        VStack(spacing: 0) {
            if store.page == .sessions {
                ProjectFilters(store: store)
                Divider()
            }
            if store.tree { SessionTree(store: store) } else { table }
            Divider()
            if let top = store.sample.servers.first, top.ram > 4_294_967_296 {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(
                        bilingual(
                            "Preview on port \(String(top.port)) is using \(sizeText(top.ram)).",
                            "포트 \(top.port)의 미리보기 서버가 메모리 \(sizeText(top.ram))를 사용 중입니다.")
                    ).lineLimit(1)
                    Spacer()
                    Button(ui("Inspect Preview")) { store.review(top) }.controlSize(.small)
                }.font(.callout).padding(.vertical, 7).padding(.horizontal, 16)
                Divider()
            }
            MacStatus(store: store)
        }
        .inspector(isPresented: $store.showInspector) {
            Group {
                if let session = store.selected {
                    Inspector(store: store, s: session).id(session.id)
                } else {
                    ContentUnavailableView(ui("Select a Session"), systemImage: "sidebar.right")
                }
            }.inspectorColumnWidth(min: 268, ideal: 308, max: 450)
        }
    }
}
