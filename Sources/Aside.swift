import AppKit
import SwiftUI

struct BrowserTab: Decodable, Identifiable {
    let id: String, title: String, site: String
    let window: Int
    let active: Bool
    var sessionID: String?
}

enum AsideBrowser {
    static var running: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "at.studio.AsideBrowser").isEmpty
    }
    private static var executable: URL {
        home.appendingPathComponent(".local/bin/aside")
    }
    // A one-shot local metadata query. Never return page URLs, content, history or cookies.
    private static func run(_ code: String) throws -> String {
        guard running else {
            throw LocalError("Open Aside first, then refresh.")
        }
        let p = Process()
        let pipe = Pipe()
        p.executableURL = executable
        p.arguments = [
            "repl", "--host", "local", "--agent", "chatgpt", "--title", "Agent Control · Tabs", code,
        ]
        p.standardOutput = pipe
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.currentDirectoryURL = home
        try p.run()
        DispatchQueue.global().asyncAfter(deadline: .now() + 12) { if p.isRunning { p.terminate() } }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0,
            let line = String(decoding: data, as: UTF8.self).split(separator: "\n").first(where: {
                $0.hasPrefix("ACTABS ")
            })
        else { throw LocalError("Aside didn’t respond. Check the local browser connection and refresh.") }
        return String(line.dropFirst(7))
    }
    static func list() throws -> [BrowserTab] {
        let json = try run(
            #"""
            const items=(await listBrowserTabs()).filter(t=>!t.incognito && /^[a-f0-9]{32}$/i.test(t.targetId)).map(t=>{
                let site="Browser",sessionID=null;
                try { const u=new URL(t.url); if(/^https?:$/.test(u.protocol)) site=u.hostname;
                    if(["chatgpt.com","claude.ai","www.claude.ai"].includes(site)){
                        const m=u.pathname.match(/^\/(?:c|chat|code|epitaxy|threads)\/((?:local_)?[a-f0-9-]{36})(?:\/|$)/i);
                        if(m) sessionID=m[1].toLowerCase();
                    } } catch {}
                const label=(t.title||"").trim();
                return {id:t.targetId,sessionID,window:t.windowId,active:!!t.active,site,title:(!label || label===t.url || /^https?:\/\//i.test(label)) ? site:label.slice(0,160)};
            });
            console.log("ACTABS "+JSON.stringify(items))
            """#)
        return try JSONDecoder().decode([BrowserTab].self, from: Data(json.utf8))
    }
    static func focus(_ id: String) throws {
        guard id.utf8.count == 32,
            id.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) })
        else { throw LocalError("Invalid tab identifier.") }
        let result = try run(
            #"""
            const id="\#(id)";
            if((await listBrowserTabs()).some(t=>t.targetId===id&&!t.incognito)){
                const target=await attachBrowserTab(id);
                try {await focusTab(target); console.log("ACTABS focused");}
                finally {await closeTab(target);}
            } else console.log("ACTABS missing");
            """#)
        guard result == "focused" else {
            throw LocalError("This tab is no longer open. Refresh to update the list.")
        }
    }
}

struct AsideSnapshot {
    var tabs: [BrowserTab] = []
    var detected: [String: String] = [:]
    var stamp = Date.distantPast
    // Only match exact IDs. Tab lists, page titles and shared localhost hosts are not ownership evidence.
    static func match(_ tabs: [BrowserTab], _ sessions: [Session]) -> [String: String] {
        var candidates = [String: Set<String>]()
        let ids = Set(tabs.map { $0.id.uppercased() })
        for tab in tabs {
            if let link = tab.sessionID,
                let s = sessions.first(where: { $0.id == link || $0.desktopID == link })
            {
                candidates[tab.id.uppercased(), default: []].insert(s.id)
            }
        }
        guard !ids.isEmpty,
            let regex = try? NSRegularExpression(
                pattern: #"(?:attachBrowserTab|getTabByTargetId)\s*\(\s*["']([a-fA-F0-9]{32})["']\s*\)"#)
        else { return [:] }
        for s in sessions {
            let root =
                home.appendingPathComponent(s.provider == "Codex" ? ".codex/sessions" : ".claude/projects")
                .resolvingSymlinksInPath().path + "/"
            guard URL(fileURLWithPath: s.path).resolvingSymlinksInPath().path.hasPrefix(root),
                let input = FileHandle(forReadingAtPath: s.path)
            else { continue }
            defer { try? input.close() }
            let length = (try? input.seekToEnd()) ?? 0
            try? input.seek(toOffset: length > 65536 ? length - 65536 : 0)
            for line in input.readData(ofLength: 65536).split(separator: 10) {
                guard
                    line.range(of: Data("BrowserTab".utf8)) != nil
                        || line.range(of: Data("TabByTargetId".utf8)) != nil,
                    let row = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any]
                else { continue }
                let block = (row["payload"] as? [String: Any]) ?? row
                var sources = [String]()
                if let kind = block["type"] as? String, ["function_call", "custom_tool_call"].contains(kind),
                    let code = (block["input"] ?? block["arguments"]) as? String
                {
                    sources = [code]
                } else if s.provider == "Claude", let message = row["message"] as? [String: Any],
                    message["role"] as? String == "assistant",
                    let content = message["content"] as? [[String: Any]]
                {
                    for tool in content where tool["type"] as? String == "tool_use" {
                        if let input = tool["input"] as? [String: Any],
                            let code = (input["command"] ?? input["code"]) as? String
                        {
                            sources.append(code)
                        }
                    }
                }
                for code in sources {
                    let text = code.replacingOccurrences(of: "\\\"", with: "\"") as NSString
                    for hit in regex.matches(
                        in: text as String, range: NSRange(location: 0, length: text.length))
                    {
                        let id = text.substring(with: hit.range(at: 1)).uppercased()
                        if ids.contains(id) { candidates[id, default: []].insert(s.id) }
                    }
                }
            }
        }
        var result = [String: String]()
        for tab in tabs {
            if let owners = candidates[tab.id.uppercased()], owners.count == 1 { result[tab.id] = owners.first }
        }
        return result
    }
}
extension Store {
    func tabOwner(_ tab: BrowserTab) -> String? {
        assigned[tab.id] ?? tabData.detected[tab.id]
    }
    func tabs(_ session: Session) -> [BrowserTab] {
        tabData.tabs.filter { tabOwner($0) == session.id }
    }
    func refreshTabs(focus id: String? = nil) {
        guard !tabBusy else { return }
        tabBusy = true
        tabMessage = ""
        let records = sample.sessions
        DispatchQueue.global(qos: .utility).async {
            let result = Result { () throws -> AsideSnapshot in
                if let id { try AsideBrowser.focus(id) }
                let tabs = try AsideBrowser.list()
                return AsideSnapshot(tabs: tabs, detected: AsideSnapshot.match(tabs, records), stamp: Date())
            }
            DispatchQueue.main.async {
                self.tabBusy = false
                switch result {
                case .success(let data):
                    self.tabData = data
                    let open = Set(data.tabs.map(\.id))
                    let kept = self.assigned.filter { open.contains($0.key) }
                    if kept != self.assigned { self.assigned = kept }
                case .failure(let error):
                    self.tabMessage = error.localizedDescription
                    if id != nil { self.toast(self.tabMessage) }
                }
            }
        }
    }
    func assign(_ ids: Set<String>, to session: String?) {
        var next = assigned
        for id in ids { next[id] = session }
        assigned = next
    }
}

struct AssignmentMenu: View {
    @ObservedObject var store: Store
    let ids: Set<String>
    var body: some View {
        let active = store.sample.sessions.filter { $0.active }
        if !active.isEmpty {
            Section(ui("Active")) {
                ForEach(active) { s in Button(s.menuName) { store.assign(ids, to: s.id) } }
            }
        }
        ForEach(["Codex", "Claude", "Subagents"], id: \.self) { p in
            let items = store.sample.sessions.filter {
                p == "Subagents" ? $0.isChild : $0.provider == p && !$0.isChild
            }
            if !items.isEmpty {
                Menu(ui(p)) { ForEach(items) { s in Button(s.menuName) { store.assign(ids, to: s.id) } } }
            }
        }
        Divider()
        Button(ui("Unassign")) { store.assign(ids, to: "") }
        Button(ui("Use Detected Session")) { store.assign(ids, to: nil) }
    }
}
struct AsidePage: View {
    @ObservedObject var store: Store
    private var visible: [BrowserTab] {
        store.tabData.tabs.filter { t in
            let owner = store.sample.sessions.first { $0.id == store.tabOwner(t) }
            return (!store.options.asideActive || owner?.active == true)
                && (store.query.isEmpty
                    || [t.title, t.site, owner?.searchText ?? ""].joined(separator: " ")
                        .localizedCaseInsensitiveContains(store.query))
        }
    }
    private func row(_ t: BrowserTab) -> some View {
        HStack {
            Image(systemName: t.active ? "macwindow.on.rectangle" : "macwindow").foregroundStyle(.secondary)
            Text(t.title).lineLimit(1)
            Spacer()
            Text(t.site).foregroundStyle(.secondary).lineLimit(1)
            Button(ui("Focus Tab"), systemImage: "arrow.up.right") { store.refreshTabs(focus: t.id) }
                .labelStyle(.iconOnly).buttonStyle(.borderless).help(ui("Focus this tab in Aside"))
        }.padding(.vertical, 4).tag(t.id)
    }
    private func section(_ s: Session?, items: [BrowserTab]) -> some View {
        let key = s?.id ?? "unassigned"
        return Section(
            isExpanded: Binding(
                get: { !store.options.asideCollapsed.contains(key) },
                set: {
                    if $0 {
                        store.options.asideCollapsed.remove(key)
                    } else {
                        store.options.asideCollapsed.insert(key)
                    }
                })
        ) {
            ForEach(items) { t in row(t) }
        } header: {
            HStack {
                if let s { SessionIcon(session: s, edge: 20) } else { Image(systemName: "tray") }
                Text(s?.displayName ?? ui("Unassigned")).lineLimit(1)
                Text("\(items.count)").foregroundStyle(.secondary)
            }
        }
    }
    var body: some View {
        let filtered = visible
        let index = Dictionary(grouping: filtered, by: { store.tabOwner($0) ?? "" })
        let matches = store.sample.sessions.filter { index[$0.id] != nil }
        let known = Set(matches.map(\.id))
        let loose = filtered.filter { !known.contains(store.tabOwner($0) ?? "") }
        let targets = store.options.asideSelection.intersection(filtered.map(\.id))
        VStack(spacing: 0) {
            HStack {
                Text(
                    bilingual(
                        "\(filtered.count) tabs · \(matches.count) sessions",
                        "탭 \(filtered.count)개 · 세션 \(matches.count)개")
                ).foregroundStyle(.secondary)
                if store.tabBusy { ProgressView().controlSize(.small) }
                Spacer()
                Toggle(ui("Active sessions only"), isOn: $store.options.asideActive).toggleStyle(.checkbox)
                Menu(ui("Assign to Session")) { AssignmentMenu(store: store, ids: targets) }.disabled(
                    targets.isEmpty
                ).fixedSize()
            }.padding(12)
            if !store.tabMessage.isEmpty {
                ContentUnavailableView(store.tabMessage, systemImage: "macwindow")
            } else {
                List(selection: $store.options.asideSelection) {
                    ForEach(matches) { s in section(s, items: index[s.id] ?? []) }
                    if !loose.isEmpty { section(nil, items: loose) }
                }.listStyle(.inset)
                    .contextMenu(forSelectionType: String.self) { ids in
                        if let id = ids.first, ids.count == 1 {
                            Button(ui("Focus Tab")) { store.refreshTabs(focus: id) }
                        }
                        if !ids.isEmpty {
                            Menu(ui("Assign to Session")) { AssignmentMenu(store: store, ids: ids) }
                        }
                    } primaryAction: { ids in
                        if let id = ids.first, ids.count == 1 { store.refreshTabs(focus: id) }
                    }.overlay {
                        if !store.tabBusy && filtered.isEmpty {
                            ContentUnavailableView(ui("No Matching Tabs"), systemImage: "macwindow")
                        }
                    }
            }
            Divider()
            HStack {
                Text(
                    targets.isEmpty
                        ? ui("Select tabs to group them. Double-click a tab to bring it forward.")
                        : bilingual("\(targets.count) selected", "\(targets.count)개 선택"))
                Spacer()
                if store.tabData.stamp != .distantPast {
                    Text(store.tabData.stamp.formatted(date: .omitted, time: .standard))
                }
            }.font(.callout).foregroundStyle(.secondary).padding(12)
        }
    }
}
