import AppKit
import SwiftUI

struct Sidebar: View {
    @ObservedObject var store: Store
    private func item(_ p: Page, _ count: Int = 0) -> some View {
        Label {
            Text(ui(p.rawValue))
        } icon: {
            if p == .aside || p == .pickle, let logo = p == .aside ? Marks.aside : Marks.pickle {
                Image(nsImage: logo).renderingMode(.original).resizable().scaledToFit().frame(
                    width: 20, height: 20)
            } else if p == .docker {
                DockerIcon(edge: 20)
            } else if p == .codex || p == .claude, let image = p == .codex ? Marks.codex : Marks.claude {
                Image(nsImage: image).renderingMode(.original).resizable().scaledToFit().frame(
                    width: 20, height: 20)
            } else {
                Image(systemName: p.icon)
            }
        }.badge(count).tag(p)
    }
    var body: some View {
        let s = store.sample
        List(
            selection: Binding<Page?>(
                get: { store.page }, set: { if let p = $0, store.page != p { store.go(p) } })
        ) {
            item(.system)
            Section(ui("Sessions")) {
                item(
                    .sessions,
                    SessionForest(
                        s.sessions, page: .sessions, activeOnly: false, query: "", links: store.projectLinks,
                        pickle: s.pickle
                    ).projects.count)
                item(.working, s.sessions.filter { $0.active }.count)
                item(.attention, s.sessions.filter { $0.phase == .attention }.count)
            }
            Section(ui("Agents")) {
                item(.codex, s.conversations.filter { $0.provider == "Codex" }.count)
                item(.claude, s.conversations.filter { $0.provider == "Claude" }.count)
                item(.pickle)
                item(.children, s.sessions.filter { $0.isChild && $0.active }.count)
            }
            Section(ui("Development")) {
                item(.aside, store.tabData.tabs.count)
                item(.previews, s.servers.count)
                item(.docker)
                item(.jobs, store.jobs.filter { $0.running || $0.status == "Queued" }.count)
            }
            Section { item(.settings) }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Label(ui("This Mac"), systemImage: "laptopcomputer").font(.callout.weight(.medium))
                Text(
                    bilingual(
                        "\(CPUUsage.logicalCPUs) cores · \(s.total/1_073_741_824) GB RAM",
                        "\(CPUUsage.logicalCPUs)코어 · 메모리 \(s.total/1_073_741_824) GB"))
                Text(String(format: ui("%.3f TB free"), Double(s.freeDisk) / 1e12))
            }.font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .navigationSplitViewColumnWidth(min: 170, ideal: 200, max: 270)
    }
}

struct Dashboard: View {
    @ObservedObject var store: Store
    private var searchPrompt: String {
        switch store.page {
        case .system: return bilingual("Search apps, projects or PID", "앱, 프로젝트 또는 PID 검색")
        case .aside: return ui("Search tabs")
        case .docker: return ui("Search Docker")
        case .previews: return ui("Search servers")
        default: return ui("Search sessions")
        }
    }
    @ViewBuilder private var content: some View {
        switch store.page {
        case .system: SystemUsagePage(store: store)
        case .pickle: PicklePage(store: store)
        case .aside: AsidePage(store: store)
        case .previews: Previews(store: store)
        case .docker: DockerPage(store: store)
        case .jobs: JobPage(store: store)
        case .settings: Preferences(store: store)
        default: SessionTable(store: store)
        }
    }
    @ViewBuilder private var searchableContent: some View {
        if store.page == .settings || store.page == .jobs || store.page == .pickle {
            content
        } else {
            content.searchable(text: $store.query, placement: .toolbar, prompt: Text(searchPrompt))
        }
    }
    var body: some View {
        NavigationSplitView {
            Sidebar(store: store)
        } detail: {
            VStack(spacing: 0) {
                if !store.sample.notice.isEmpty {
                    Text(ui(store.sample.notice)).foregroundStyle(.secondary).padding(8)
                }
                searchableContent.font(.system(size: 13 * store.scale)).frame(
                    maxWidth: .infinity, maxHeight: .infinity)
                if let note = store.note {
                    Divider()
                    HStack {
                        Text(note).font(.callout)
                        Spacer()
                        Button(ui("Dismiss")) { store.note = nil }.buttonStyle(.link)
                    }.padding(.horizontal, 14).padding(.vertical, 8)
                }
            }
            .navigationTitle(ui(store.page.rawValue))
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button(ui("Back"), systemImage: "chevron.left") { store.goBack() }
                        .disabled(store.backPage == nil)
                        .help(
                            store.backPage.map {
                                bilingual("Back to \($0.rawValue) (⌘[)", "뒤로 · \(ui($0.rawValue)) (⌘[)")
                            } ?? ui("Back (⌘[)"))
                    Button(ui("Forward"), systemImage: "chevron.right") { store.goForward() }
                        .disabled(store.forwardPage == nil)
                        .help(
                            store.forwardPage.map {
                                bilingual("Forward to \($0.rawValue) (⌘])", "앞으로 · \(ui($0.rawValue)) (⌘])")
                            } ?? ui("Forward (⌘])"))
                }
                ToolbarItemGroup(placement: .automatic) {
                    if store.page.isSession {
                        Picker(ui("View"), selection: $store.tree) {
                            Image(systemName: "list.bullet.indent").tag(true).help(ui("Project Tree"))
                                .accessibilityLabel(ui("Project Tree"))
                            Image(systemName: "tablecells").tag(false).help(ui("Table")).accessibilityLabel(
                                ui("Table"))
                        }.pickerStyle(.segmented).labelsHidden()
                        if store.tree {
                            let projects = store.forest.projects
                            let expand = projects.allSatisfy { !store.isExpanded($0.id, default: true) }
                            Button(
                                expand ? ui("Expand All") : ui("Collapse All"),
                                systemImage: expand
                                    ? "arrow.up.left.and.arrow.down.right"
                                    : "arrow.down.right.and.arrow.up.left"
                            ) {
                                for p in projects { store.setExpanded(p.id, expand) }
                            }.help(expand ? ui("Expand all projects") : ui("Collapse all projects")).disabled(
                                !store.query.isEmpty || projects.isEmpty)
                        }
                        if [.codex, .claude, .children].contains(store.page) {
                            Toggle(
                                ui("Active Only"),
                                isOn: $store.activeOnly
                            ).toggleStyle(.button).help(ui("Show only sessions working or waiting for input"))
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if store.page != .settings {
                        Button(
                            store.paused ? ui("Resume") : ui("Pause"),
                            systemImage: store.paused ? "play" : "pause"
                        ) {
                            store.paused.toggle()
                            if !store.paused { store.refresh() }
                        }.help(store.paused ? ui("Resume monitoring") : ui("Pause monitoring and job launches"))
                        Button(ui("Refresh"), systemImage: "arrow.clockwise") {
                            store.refresh()
                            if store.page == .docker { store.refreshDocker() }
                            if store.page == .aside || (store.page.isSession && AsideBrowser.running) {
                                store.refreshTabs()
                            }
                        }.keyboardShortcut("r").help(ui("Refresh now"))
                    }
                    if store.page.isSession {
                        Button(ui("Inspector"), systemImage: "sidebar.right") { store.showInspector.toggle() }
                            .help(ui("Show or hide session details")).keyboardShortcut(
                                "i", modifiers: [.command, .option])
                    }
                }
            }
        }
        .frame(minWidth: 900, minHeight: 560)
        .background {
            Button(ui("Zoom In")) { store.changeZoom(10) }.keyboardShortcut("+").frame(width: 0, height: 0)
                .opacity(
                    0
                ).accessibilityHidden(true)
        }
        .sheet(isPresented: Binding(get: { store.movingID != nil }, set: { if !$0 { store.movingID = nil } })) {
            if let id = store.movingID { NewProject(store: store, id: id) }
        }
        .sheet(item: $store.ask) { snapshot in AskPanel(snapshot: snapshot) }
        .sheet(item: $store.renaming) { s in TaskNameEditor(store: store, session: s) }
        .sheet(item: $store.deletion) { plan in DeleteSessionSheet(store: store, plan: plan) }
        .alert(item: $store.confirm) { item in
            Alert(
                title: Text(item.title), message: Text(item.message),
                primaryButton: .default(Text(item.button)) { store.perform(item) },
                secondaryButton: .cancel(Text(ui("Cancel"))))
        }
        .onAppear { store.start() }
    }
}

struct AppMenu: View {
    @ObservedObject var store: Store
    @Environment(\.openWindow) private var openWindow
    func show(_ page: Page) {
        store.go(page)
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
    }
    var body: some View {
        let sample = store.sample
        Button(ui("Show Agent Control")) { show(.sessions) }
        Text(
            store.paused
                ? ui("Paused")
                : bilingual(
                    "\(sample.working) working · \(sample.waiting) need input",
                    "작업 중 \(sample.working)개 · 입력 필요 \(sample.waiting)개"))
        let cpu = store.cpu.isEmpty ? "—" : CPUUsage(system: sample.cpu).summary
        Text(String(format: ui("CPU %@ · %@ in use"), cpu, sizeText(sample.used)))
        Divider()
        ForEach(sample.conversations.prefix(8)) { session in
            Button {
                store.open(session)
            } label: {
                Label {
                    Text(session.menuName)
                } icon: {
                    if let image = session.provider == "Claude" ? Marks.claude : Marks.codex {
                        Image(nsImage: image).renderingMode(.original).resizable().frame(width: 16, height: 16)
                    }
                }
            }
        }
        Divider()
        Button(ui("System Usage")) { show(.system) }
        Button(ui("Active Sessions")) { show(.working) }
        Button(ui("Open Pickle")) { store.openPickle() }
        Button(ui("Aside Tabs")) { show(.aside) }
        Button(ui("Previews")) { show(.previews) }
        Button(ui("Settings…")) { show(.settings) }
        Button(ui("Quit Agent Control")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

@main
struct AgentControl: App {
    @StateObject private var store = Store()
    var body: some Scene {
        Window("Agent Control", id: "main") {
            Dashboard(store: store)
                .environment(\.locale, Locale(identifier: store.language.rawValue))
                .id(store.language)
        }
        .defaultSize(width: 1200, height: 760)
        .commands {
            SidebarCommands()
            CommandMenu(ui("Sessions")) {
                Button(ui("Back")) { store.goBack() }.keyboardShortcut("[").disabled(store.backPage == nil)
                Button(ui("Forward")) { store.goForward() }.keyboardShortcut("]").disabled(
                    store.forwardPage == nil)
                Divider()
                Button(ui("Active Sessions")) { store.go(.working) }.keyboardShortcut(
                    "a", modifiers: [.command, .shift])
                Button(ui("Projects")) { store.go(.sessions) }.keyboardShortcut("1")
                Button(ui("Project Tree")) {
                    if !store.page.isSession { store.go(.sessions) }
                    store.tree = true
                }.keyboardShortcut("2")
                Button(ui("Table")) {
                    if !store.page.isSession { store.go(.sessions) }
                    store.tree = false
                }.keyboardShortcut("3")
                Button(ui("Aside Tabs")) { store.go(.aside) }.keyboardShortcut("4")
                Button("Pickle") { store.go(.pickle) }.keyboardShortcut("5")
                Button(ui("System Usage")) { store.go(.system) }.keyboardShortcut("6")
            }
            CommandGroup(after: .toolbar) {
                Button(ui("Zoom In")) { store.changeZoom(10) }.keyboardShortcut("=").disabled(store.zoom >= 150)
                Button(ui("Zoom Out")) { store.changeZoom(-10) }.keyboardShortcut("-").disabled(
                    store.zoom <= 80)
                Button(ui("Actual Size")) { store.changeZoom(0) }.keyboardShortcut("0")
            }
            CommandGroup(replacing: .appSettings) {
                Button(ui("Settings…")) { store.go(.settings) }.keyboardShortcut(",")
            }
        }
        MenuBarExtra {
            AppMenu(store: store)
                .environment(\.locale, Locale(identifier: store.language.rawValue))
                .id(store.language)
        } label: {
            Image(nsImage: Marks.menu).renderingMode(.template)
            Text(store.paused ? "–" : String(store.sample.working))
        }.menuBarExtraStyle(.menu)
    }
}
