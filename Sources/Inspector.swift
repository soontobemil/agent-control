import SwiftUI

private struct MemoryTrace: View {
    let points: [SessionMemory.Point]
    var body: some View {
        if let first = points.first, let last = points.last, last.time > first.time {
            let span = last.time.timeIntervalSince(first.time)
            let ceiling = Double(max(1, points.map(\.bytes).max() ?? 1))
            VStack(spacing: 5) {
                Canvas { ctx, size in
                    let width = max(1, size.width - 8)
                    let height = max(1, size.height - 10)
                    var path = Path()
                    var end = CGPoint.zero
                    for point in points {
                        end = CGPoint(
                            x: 4 + width * point.time.timeIntervalSince(first.time) / span,
                            y: 5 + height * (1 - Double(point.bytes) / ceiling))
                        if path.isEmpty { path.move(to: end) } else { path.addLine(to: end) }
                    }
                    var fill = path
                    fill.addLine(to: CGPoint(x: width + 4, y: size.height))
                    fill.addLine(to: CGPoint(x: 4, y: size.height))
                    fill.closeSubpath()
                    ctx.fill(
                        fill,
                        with: .linearGradient(
                            Gradient(colors: [Color.accentColor.opacity(0.22), .clear]), startPoint: .zero,
                            endPoint: CGPoint(x: 0, y: size.height)))
                    ctx.stroke(
                        path, with: .color(.accentColor), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round)
                    )
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6)),
                        with: .color(.accentColor))
                }.frame(height: 72)
                HStack {
                    Text(first.time.formatted(date: .omitted, time: .standard))
                    Spacer()
                    Text(last.time.formatted(date: .omitted, time: .standard))
                }.monospacedDigit().font(.caption).foregroundStyle(.secondary)
            }.accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    bilingual(
                        "Memory over \(elapsed(span)), \(sizeText(first.bytes)) to \(sizeText(last.bytes))",
                        "최근 \(elapsed(span)) 동안 메모리 \(sizeText(first.bytes))에서 \(sizeText(last.bytes))로 변경"))
        } else {
            Text(bilingual("Collecting memory history…", "메모리 기록 수집 중…")).font(.callout).foregroundStyle(
                .secondary)
        }
    }
}

struct Inspector: View {
    @ObservedObject var store: Store
    let s: Session
    @State private var expanded = false
    private var servers: [Worker] {
        s.workers.filter { $0.kind == 1 && $0.port > 0 }.sorted { $0.ram > $1.ram }
    }
    private var summary: String {
        let age = elapsed(max(0, store.sample.stamp.timeIntervalSince1970 - s.updated))
        if s.phase == .attention {
            return bilingual(
                "\(s.provider) needs your input. Open this conversation to review the request.",
                "\(s.provider)가 응답을 기다리고 있어요. 대화에서 요청을 확인하세요.")
        }
        if let w = servers.first, !s.active {
            let task =
                s.phase == .ready ? bilingual("The task finished.", "작업이 끝났어요.") : ui(s.phase.rawValue) + "."
            return task
                + bilingual(
                    " Its Next.js server on port \(String(w.port)) is still using \(sizeText(w.ram)).",
                    " 포트 \(String(w.port))의 Next.js 서버가 여전히 \(sizeText(w.ram))를 사용 중이에요.")
        }
        if s.workers.isEmpty && !s.active { return ui("No processes matched this session.") }
        return s.latest + (s.updated > 0 ? " · " + age : "")
    }
    var body: some View {
        let primary = servers.first
        let openTitle = bilingual("Open in \(s.provider)", "\(s.provider)에서 열기")
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 10) {
                        SessionIcon(session: s, edge: 42)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.displayName).font(
                                .system(size: 16 * min(1.2, store.scale), weight: .semibold)
                            )
                            .lineLimit(4).textSelection(.enabled).help(s.displayName)
                            Text(s.provider + " · " + store.project(of: s).name).font(.callout)
                                .foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Menu {
                            Button(ui("Edit Task Name…")) { store.renaming = s }
                            if !s.isChild { ProjectMenu(store: store, id: s.id) }
                            if let url = s.route { Button(ui("Copy Session Link")) { store.copyLink(url) } }
                            Button(ui("Copy Session ID")) { store.copyID(s) }
                            Divider()
                            DeleteSessionButton(store: store, session: s)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .accessibilityLabel(bilingual("Session actions", "세션 작업"))
                    }
                    Button {
                        store.askAbout(s)
                    } label: {
                        Label(bilingual("Ask about this session", "이 세션에 질문하기"), systemImage: "text.bubble")
                    }.buttonStyle(.borderless)
                    Text(summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if !s.workers.isEmpty {
                        Divider()
                        HStack(alignment: .firstTextBaseline) {
                            Text(ui("Memory")).foregroundStyle(.secondary)
                            Spacer()
                            Text(sizeText(s.ram)).font(.title2.weight(.semibold)).monospacedDigit()
                        }
                        MemoryTrace(points: store.sessionMemory.points[s.id] ?? [])
                        Divider()
                        ForEach(servers) { w in
                            Button {
                                store.review(w, from: s.id)
                            } label: {
                                HStack {
                                    Label("Next.js · \(String(w.port))", systemImage: "server.rack")
                                    Spacer()
                                    Text(sizeText(w.ram)).monospacedDigit()
                                    Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(
                                        .secondary)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                        let usage = CPUUsage(raw: s.cpu)
                        LabeledContent("CPU", value: usage.summary).monospacedDigit().help(usage.detail)
                        DisclosureGroup(
                            bilingual("Processes (\(s.workers.count))", "프로세스 (\(s.workers.count))"),
                            isExpanded: $expanded
                        ) {
                            ForEach(s.workers) { w in
                                HStack {
                                    Text(w.label).lineLimit(1)
                                    Spacer()
                                    CPUCell(raw: w.cpu)
                                    Text(sizeText(w.ram))
                                }.font(.caption).monospacedDigit().padding(.vertical, 3)
                                    .help(
                                        "PID \(w.pid) · "
                                            + (w.inherited ? ui("Process tree") : ui("Session ID")))
                            }
                        }
                    }
                    Divider()
                    DisclosureGroup(ui("Recent Activity")) { activity }
                    DisclosureGroup(bilingual("Session details", "세션 세부 정보")) { metadata }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            VStack(spacing: 8) {
                if let w = primary {
                    Button {
                        store.review(w, from: s.id)
                    } label: {
                        Text(bilingual("Review server", "서버 확인")).frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                    Button(openTitle, systemImage: "arrow.up.right") { store.open(s) }.buttonStyle(.link)
                } else {
                    Button {
                        store.open(s)
                    } label: {
                        Label(openTitle, systemImage: "arrow.up.right").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }
            }.padding(14)
        }
    }
    private var metadata: some View {
        VStack(alignment: .leading, spacing: 12) {
            TaskContext(store: store, s: s)
            if !s.model.isEmpty {
                Text(s.model).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if !s.cwd.isEmpty {
                Button {
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: s.cwd)
                } label: {
                    Label(shortPath(s.cwd), systemImage: "folder").truncationMode(.middle).lineLimit(1)
                }.buttonStyle(.link).help(s.cwd)
            }
            HStack {
                Text(String(s.id.suffix(12))).font(.system(.caption, design: .monospaced)).help(s.id)
                Button(ui("Copy Session ID"), systemImage: "doc.on.doc") { store.copyID(s) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help(ui("Copy full session ID"))
            }.foregroundStyle(.secondary)
            if let parent = store.sample.sessions.first(where: { $0.id == s.parent }) {
                Button {
                    store.inspect(parent)
                } label: {
                    Label(parent.displayName, systemImage: "arrow.turn.up.left").lineLimit(1)
                }.buttonStyle(.link)
            }
            let children = store.sample.sessions.filter { $0.parent == s.id }
            if !children.isEmpty {
                DisclosureGroup(bilingual("Subagents (\(children.count))", "하위 에이전트 (\(children.count))")) {
                    ForEach(children) { child in
                        Button {
                            store.inspect(child)
                        } label: {
                            Label(child.displayName, systemImage: "arrow.triangle.branch").lineLimit(1)
                        }.buttonStyle(.link)
                    }
                }
            }
        }.padding(.top, 8)
    }
    private var activity: some View {
        VStack(alignment: .leading, spacing: 9) {
            if s.events.isEmpty { Text(ui("No recent events")).foregroundStyle(.secondary) }
            ForEach(Array(s.events.enumerated()), id: \.offset) { _, event in
                HStack(spacing: 7) {
                    Image(systemName: event.icon).frame(width: 15).foregroundStyle(.secondary)
                    Text(event.displayLabel).lineLimit(2)
                    Spacer()
                    Text(Date(timeIntervalSince1970: event.when).formatted(date: .omitted, time: .standard))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }.font(.callout)
            }
        }.padding(.top, 8)
    }
}
struct TaskContext: View {
    @ObservedObject var store: Store
    let s: Session
    var body: some View {
        let root = store.root(of: s)
        VStack(alignment: .leading, spacing: 8) {
            if s.isChild {
                Text(ui("Delegated subtask")).font(.callout.weight(.medium))
                if s.title != s.taskName { LabeledContent(ui("Nickname"), value: s.title) }
                if !s.agentTask.isEmpty && s.agentTask != s.taskName {
                    LabeledContent(ui("Task"), value: s.agentTask)
                }
            } else if s.title != s.taskName {
                Text(ui("Original session")).font(.caption).foregroundStyle(.secondary)
                Text(s.title).font(.callout).textSelection(.enabled).fixedSize(
                    horizontal: false, vertical: true)
            }
            HStack {
                Text(ui("Project")).foregroundStyle(.secondary)
                Spacer()
                Text(store.project(of: s).name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            }
            if root.id != s.id {
                Text(ui("Grouped with its parent session.")).foregroundStyle(.secondary)
            } else if let source = s.sourceProject, source.id != store.project(of: s).id,
                source != .unassigned
            {
                Text(ui("Original group · ") + source.name).foregroundStyle(.secondary)
            }
            HStack {
                Button(ui("Edit Task Name…")) { store.renaming = s }
                Spacer()
                if !s.isChild { ProjectMenu(store: store, id: s.id, menuTitle: ui("Move…")).fixedSize() }
            }.controlSize(.small)
        }.font(.callout)
    }
}
struct Previews: View {
    @ObservedObject var store: Store
    var rows: [Worker] {
        store.sample.servers.filter { w in
            (!store.onlyQuiet || w.quiet)
                && (store.query.isEmpty
                    || "\(w.cwd) \(w.port) \(w.pid)".localizedCaseInsensitiveContains(store.query))
        }.sorted(using: store.options.previewOrder)
    }
    func owner(_ w: Worker) -> Session? { store.sample.sessions.first { $0.id == w.owner } }
    var body: some View {
        let list = rows
        VStack(spacing: 0) {
            HStack {
                Text(bilingual("\(list.count) Next.js servers", "Next.js 서버 \(list.count)개")).foregroundStyle(
                    .secondary)
                Spacer()
                Toggle(ui("Idle candidates"), isOn: $store.onlyQuiet).toggleStyle(.checkbox)
                    .help(ui("Over 30 minutes old, under 1% raw CPU and no observed clients"))
            }.padding(.horizontal, 16).padding(.vertical, 10)
            Text(
                ui(
                    "Local Next.js servers let you preview websites on this Mac. They can keep using memory after a session ends."
                )
            )
            .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.bottom, 10)
            Table(list, selection: $store.previewID, sortOrder: $store.options.previewOrder) {
                TableColumn(ui("Project"), value: \.project) { w in
                    HStack {
                        if let s = owner(w) {
                            SessionIcon(session: s, edge: 26)
                        } else {
                            Image(systemName: "server.rack").frame(width: 26).foregroundStyle(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.project).lineLimit(1)
                            Text(owner(w)?.displayName ?? shortPath(w.cwd)).font(.caption).lineLimit(1)
                                .truncationMode(.middle).foregroundStyle(.secondary)
                        }
                        if store.rules[w.id] != nil || store.scheduled[w.id] != nil {
                            Image(systemName: "timer").help(ui("Rule active"))
                        }
                    }.padding(.vertical, 4)
                }.width(min: 164, ideal: 310)
                TableColumn(ui("Port"), value: \.port) { w in Text(String(w.port)).monospacedDigit() }.width(
                    68)
                TableColumn(ui("Clients"), value: \.clients) { w in
                    Text(w.clients < 0 ? ui("Unknown") : String(w.clients))
                }.width(70)
                TableColumn("CPU", value: \.cpu) { w in
                    CPUCell(raw: w.cpu)
                }.width(72)
                TableColumn(ui("Memory"), value: \.ram) { w in
                    Text(sizeText(w.ram)).monospacedDigit().fontWeight(
                        w.ram > 4_294_967_296 ? .semibold : .regular)
                }.width(85)
                TableColumn(ui("Uptime"), value: \.since) { w in Text(elapsed(w.since)) }.width(76)
            }.tableStyle(.inset(alternatesRowBackgrounds: true))
                .overlay {
                    if list.isEmpty {
                        ContentUnavailableView(ui("No Matching Servers"), systemImage: "server.rack")
                    }
                }
            Divider()
            if let w = list.first(where: { $0.id == store.previewID }) {
                PreviewActions(store: store, w: w, owner: owner(w))
            } else if !list.isEmpty {
                Text(ui("Select a preview to see its details.")).foregroundStyle(.secondary).padding()
            }
        }
    }
}
struct PreviewActions: View {
    @ObservedObject var store: Store
    var w: Worker
    var owner: Session?
    var body: some View {
        let scheduled = store.scheduled[w.id] != nil
        let armed = store.rules[w.id] != nil
        let canReload = Safety.config(w) != nil
        let shared = store.sample.servers.filter { $0.cwd == w.cwd }
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(bilingual("Port \(String(w.port))", "포트 \(w.port)")).font(.headline)
                Text("PID \(String(w.pid))").foregroundStyle(.secondary)
                if let s = owner {
                    Button {
                        store.inspect(s)
                    } label: {
                        Label(s.displayName, systemImage: "folder").lineLimit(1)
                    }.buttonStyle(.link).help(
                        bilingual(
                            "Show this session in \(store.project(of:s).name)",
                            "\(store.project(of:s).name)에서 이 세션 보기"))
                    Button(
                        bilingual("Open in \(s.provider)", "\(s.provider)에서 열기"),
                        systemImage: "arrow.up.right.square"
                    ) { store.open(s) }
                    .buttonStyle(.borderless).labelStyle(.iconOnly).help(
                        bilingual("Open in \(s.provider)", "\(s.provider)에서 열기"))
                }
            }
            Text(shortPath(w.cwd)).lineLimit(1).truncationMode(.middle).textSelection(.enabled).font(.callout)
                .foregroundStyle(.secondary)
            if scheduled {
                let since = store.scheduled[w.id] ?? Date.distantFuture
                Text(
                    since == .distantFuture
                        ? bilingual(
                            "Waiting for the session and all \(shared.count) servers in this folder to go idle.",
                            "이 폴더의 서버 \(shared.count)개와 세션이 모두 유휴 상태가 되기를 기다립니다.")
                        : bilingual(
                            "Idle for \(Int(Date().timeIntervalSince(since))) of 120 seconds.",
                            "유휴 상태 \(Int(Date().timeIntervalSince(since)))초 / 120초"))
            } else if armed {
                Text(ui("Auto-stop is enabled for this preview.")).font(.callout)
            } else if w.clients != 0 {
                Text(
                    w.clients < 0
                        ? ui("Client count unavailable. Stop is disabled.")
                        : bilingual(
                            "Disconnect the \(w.clients) connected clients before stopping this preview.",
                            "이 서버를 중지하려면 먼저 연결 \(w.clients)개를 끊으세요.")
                ).font(.callout)
            } else if w.quiet {
                Text(ui("No clients detected. Check that other work has finished before stopping.")).font(
                    .callout)
            }
            HStack {
                Button(ui("Open Preview")) {
                    if let url = URL(string: "http://localhost:\(w.port)") { NSWorkspace.shared.open(url) }
                }
                Spacer()
                if scheduled {
                    Button(ui("Cancel Restart")) { store.scheduled[w.id] = nil }
                } else if armed {
                    Button(ui("Disarm")) { store.rules[w.id] = nil }
                } else if owner?.provider == "Codex" {
                    Button(ui("Auto-Stop…")) { store.confirm = .arm(w) }
                }
                if !scheduled && canReload {
                    Button(ui("Restart When Idle…")) { store.confirm = .restart(w) }.disabled(w.clients < 0)
                }
                Button(ui("Stop…"), role: .destructive) { store.confirm = .stop(w) }.disabled(w.clients != 0)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
    }
}
