import AppKit
import Foundation

// Keep provider IDs, task names and program state independent of the display language.
enum Language: String {
    case ko, en
    static var current: Self {
        Language(rawValue: UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "")
            ?? (Locale.preferredLanguages.first?.hasPrefix("ko") == true ? .ko : .en)
    }
    static let korean = Bundle.main.url(forResource: "ko", withExtension: "lproj").flatMap { Bundle(url: $0) }
}
func ui(_ text: String) -> String {
    guard Language.current == .ko, let bundle = Language.korean else { return text }
    return bundle.localizedString(forKey: text, value: text, table: nil)
}
func bilingual(_ en: String, _ ko: String) -> String { Language.current == .ko ? ko : en }

let home = FileManager.default.homeDirectoryForCurrentUser
let fm = FileManager.default
func shortPath(_ p: String) -> String {
    p.hasPrefix(home.path + "/") ? "~" + p.dropFirst(home.path.count) : p
}
func sizeText(_ n: UInt64) -> String {
    if n == 0 { return "—" }
    if n < 1_048_576 { return "<1 MB" }
    if n < 1_073_741_824 { return "\(n / 1_048_576) MB" }
    return String(format: "%.1f GB", Double(n) / 1_073_741_824)
}
func elapsed(_ n: Double) -> String {
    if n < 1 { return bilingual("now", "방금") }
    if n < 60 { return bilingual("\(Int(n))s", "\(Int(n))초") }
    if n < 3600 { return bilingual("\(Int(n/60))m", "\(Int(n/60))분") }
    if n < 86400 { return bilingual("\(Int(n/3600))h \(Int(n/60)%60)m", "\(Int(n/3600))시간 \(Int(n/60)%60)분") }
    return bilingual("\(Int(n/86400))d \(Int(n/3600)%24)h", "\(Int(n/86400))일 \(Int(n/3600)%24)시간")
}
func cstring<T>(_ value: inout T) -> String {
    withUnsafeBytes(of: &value) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
}
struct Worker: Identifiable, Hashable {
    let pid: Int32, parent: Int32, kind: Int32, born: UInt64, ram: UInt64, ticks: UInt64, port: Int32,
        clients: Int32
    var owner: String, name: String, cwd: String, cpu: Double = 0, isDev = false, inherited = false
    var dockerVM = false, measured = true, cpuMeasured = true
    var id: String { "\(pid):\(born)" }
    var started: Double { Double(born) / 1e6 }
    var since: Double { Date().timeIntervalSince1970 - started }
    var label: String {
        switch kind {
        case 1: return "Next.js · :\(port)"
        case 2: return name == "xcodebuild" ? ui("Xcode build") : ui("Next.js build")
        case 3: return ui("Test worker")
        case 4: return ui("Virtual machine")
        case 5: return ui("Next.js launcher")
        default: return name
        }
    }
    var project: String { URL(fileURLWithPath: cwd).lastPathComponent }
    var quiet: Bool { clients == 0 && cpu < 1 && since >= 1800 && port > 0 }
}
struct Event: Hashable {
    var label: String
    var when: Double
    var icon: String
    var displayLabel: String {
        if label.hasPrefix("Edited "), let count = label.split(separator: " ").dropFirst().first,
            Int(count) != nil
        {
            return bilingual(label, "파일 \(count)개 수정")
        }
        if label.hasPrefix("Command exited with code "), let code = label.split(separator: " ").last {
            return bilingual(label, "명령 종료 코드 \(code)")
        }
        return ui(label)
    }
}
enum Phase: String, CaseIterable {
    case working = "Working"
    case attention = "Needs input"
    case ready = "Done"
    case idle = "Quiet"
    case stopped = "Stopped"
}
struct Session: Identifiable {
    var id: String, title: String, cwd: String, provider = "Codex", model = "", path = "", parent = ""
    var phase = Phase.idle, events: [Event] = [], workers: [Worker] = [], updated: Double = 0
    var desktopID = "", repeated = false, child = false
    var sourceProject: ProjectRef?
    var suggestedProject: ProjectRef?
    var agentTask = "", localName = "", desktopPath = ""
    var automaticProject: ProjectRef? { suggestedProject ?? sourceProject }
    var taskName: String {
        if !localName.isEmpty { return localName }
        if isChild && !agentTask.isEmpty { return agentTask }
        return title
    }
    var activityLine: String {
        let identity = isChild && title != taskName ? "\(provider) · \(title)" : provider
        return identity + " · " + latest
    }
    var searchText: String {
        [taskName, title, agentTask, cwd, model, id, latest, provider].joined(separator: " ")
    }
    static func taskLabel(path: String, role: String) -> String {
        let leaf = path.split(separator: "/").last.map(String.init) ?? ""
        let key = leaf.isEmpty || leaf == "root" ? role : leaf
        guard !key.isEmpty, UUID(uuidString: key) == nil else { return "" }
        let spelling = [
            "ai": "AI", "api": "API", "ios": "iOS", "ui": "UI", "ux": "UX", "qa": "QA", "js": "JS", "db": "DB",
            "seo": "SEO", "css": "CSS", "html": "HTML", "e2e": "end-to-end", "pr": "PR", "pdf": "PDF",
            "stem": "STEM", "ko": "Korean", "en": "English",
        ]
        let parts = key.split { $0 == "_" || $0 == "-" || $0 == " " }.map(String.init)
        let label = parts.enumerated().map { n, word -> String in
            if let exact = spelling[word.lowercased()] { return exact }
            return n == 0 ? word.prefix(1).uppercased() + String(word.dropFirst()) : word
        }.joined(separator: " ")
        return String(label.prefix(88))
    }
    var isChild: Bool { child || !parent.isEmpty }
    var route: URL? {
        guard UUID(uuidString: id) != nil else { return nil }
        if provider == "Codex" { return URL(string: "codex://threads/" + id) }
        guard provider == "Claude", desktopID.hasPrefix("local_"),
            UUID(uuidString: String(desktopID.dropFirst(6))) != nil
        else { return nil }
        return URL(string: "claude://claude.ai/code/" + desktopID)
    }
    var stateName: String { phase.rawValue }
    var cpu: Double { workers.reduce(0) { $0 + $1.cpu } }
    var ram: UInt64 { workers.reduce(0) { $0 + $1.ram } }
    var project: String { cwd.isEmpty ? provider : URL(fileURLWithPath: cwd).lastPathComponent }
    var latest: String { events.first?.displayLabel ?? ui("No recent activity") }
    var displayName: String { repeated ? taskName + " · " + id.suffix(6) : taskName }
    var menuName: String {
        let max = repeated ? 42 : 52
        let short = taskName.count > max ? String(taskName.prefix(max)) + "…" : taskName
        return repeated ? short + " · " + id.suffix(6) : short
    }
    var active: Bool { phase == .working || phase == .attention }
}
struct Sample {
    var stamp = Date.distantPast, cpu = 0.0, total: UInt64 = 0, used: UInt64 = 0, swap: UInt64 = 0,
        compressed: UInt64 = 0
    var pressure: Int32 = 0, freeDisk: UInt64 = 0
    var systemWorkers: [Worker] = []
    var all: [Worker] = [], sessions: [Session] = [], notice = ""
    var servers: [Worker] { all.filter { $0.kind == 1 && $0.port > 0 }.sorted { $0.ram > $1.ram } }
    var heavy: [Worker] { all.filter { $0.kind == 2 || $0.kind == 3 }.sorted { $0.cpu > $1.cpu } }
    var busyWorkers: Int { heavy.filter { $0.cpu >= 3 || $0.since < 15 }.count }
    func activeOwner(in directory: String) -> Bool {
        let ids = Set(servers.filter { $0.cwd == directory && !$0.owner.isEmpty }.map { $0.owner })
        return sessions.contains { $0.active && (ids.contains($0.id) || ids.contains($0.parent)) }
    }
    var conversations: [Session] { sessions.filter { !$0.isChild } }
    var pickle = PickleActivity()
    var working: Int { sessions.filter { $0.phase == .working }.count }
    var waiting: Int { sessions.filter { $0.phase == .attention }.count }
    var pressureLabel: String {
        switch pressure {
        case 1: return "Normal"
        case 2: return "Elevated"
        case 4: return "Critical"
        default: return "Unknown"
        }
    }
}
// System service accounts generally deny proc_pid_rusage. Only while System
// Usage is open, read macOS's public counters without command-line arguments.
// Service records never enter session matching or process controls.
struct ServiceSampler {
    private var previous = [Int32: Worker]()
    private var last = 0.0

    mutating func sample(at uptime: Double) -> [Worker] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Aco", "uid=,pid=,ppid=,lstart=,time=,rss=,comm="]
        process.environment = ["LC_ALL": "C"]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = pipe
        do { try process.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return [] }
        return read(String(decoding: data, as: UTF8.self), at: uptime)
    }

    mutating func read(_ text: String, at uptime: Double) -> [Worker] {
        var current = [Int32: Worker]()
        for line in text.split(separator: "\n") {
            let fields = line.split(maxSplits: 10, whereSeparator: \.isWhitespace)
            guard fields.count == 11, let uid = UInt32(fields[0]), uid < 500, uid != getuid(),
                  let pid = Int32(fields[1]), pid > 0, let parent = Int32(fields[2]),
                  let rss = UInt64(fields[9]) else { continue }
            // Darwin ps formats cumulative CPU time as minutes:seconds.hundredths.
            let clock = fields[8].split(separator: ":")
            guard clock.count == 2, let minutes = UInt64(clock[0]),
                  let seconds = Double(clock[1]), seconds >= 0, seconds < 60 else { continue }
            let ticks = minutes * 60_000_000_000 + UInt64((seconds * 1e9).rounded())
            let born = UInt64(bitPattern: Int64(fields[3...7].joined(separator: " ").hashValue))
            var w = Worker(pid: pid, parent: parent, kind: 0, born: born, ram: rss * 1024,
                ticks: ticks, port: 0, clients: 0, owner: "", name: String(fields[10]), cwd: "",
                cpuMeasured: false)
            if let old = previous[pid], old.born == born, old.name == w.name,
               ticks >= old.ticks, uptime > last {
                w.cpu = Double(ticks - old.ticks) / 1e7 / (uptime - last)
                w.cpuMeasured = true
            }
            current[pid] = w
        }
        previous = current
        last = uptime
        return Array(current.values)
    }
}

final class Sampler {
    private var previous: [Int32: Worker] = [:]
    private var lastTime: Double = 0
    private var gauge = ACGauge()
    private var cached: [String: (UInt64, Double, [Event], Phase)] = [:]
    private let iso = ISO8601DateFormatter()
    private let simple = ISO8601DateFormatter()
    init() { iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds] }

    private var serviceSampler = ServiceSampler()
    func sample(includeServices: Bool = false) -> Sample {
        var s = Sample()
        let g = ac_gauge()
        let up = ProcessInfo.processInfo.systemUptime
        let total = (g.active &- gauge.active) &+ (g.idle &- gauge.idle)
        if lastTime > 0 && total > 0 {
            s.cpu = min(100, 100 * Double(g.active &- gauge.active) / Double(total))
        }
        s.pressure = g.pressure
        s.swap = g.swap
        s.used = g.used
        s.total = g.total
        s.compressed = g.compressed
        s.freeDisk =
            (try? fm.attributesOfFileSystem(forPath: home.path)[.systemFreeSize] as? NSNumber)?.uint64Value ?? 0
        gauge = g
        var rows = Array(repeating: ACRow(), count: 4096)
        let count = Int(ac_rows(&rows, Int32(rows.count)))
        var result = [Int32: Worker]()
        for i in 0..<count {
            var a = rows[i]
            var w = Worker(
                pid: a.pid, parent: a.parent, kind: a.kind, born: a.born, ram: a.bytes, ticks: a.ns,
                port: a.port, clients: a.clients, owner: cstring(&a.ident).lowercased(), name: cstring(&a.name),
                cwd: cstring(&a.cwd), dockerVM: a.dockerVM != 0,
                measured: a.measured != 0, cpuMeasured: false)
            if w.measured, let old = previous[w.pid], old.measured, old.born == w.born, w.ticks >= old.ticks {
                w.cpuMeasured = true
                w.cpu = Double(w.ticks - old.ticks) / 1e7 / max(0.1, up - lastTime)
            }
            result[w.pid] = w
        }
        lastTime = up
        previous = result
        var grouped = [String: [Worker]]()
        for var w in result.values {
            var a = w.parent
            w.isDev = result[a]?.kind == 5
            for _ in 0..<18 {
                guard w.owner.isEmpty, let parent = result[a], parent.born <= w.born else { break }
                if !parent.owner.isEmpty {
                    w.owner = parent.owner
                    w.inherited = true
                    break
                }
                a = parent.parent
            }
            if !w.owner.isEmpty { grouped[w.owner, default: []].append(w) }
            s.all.append(w)
        }
        if includeServices {
            s.systemWorkers = serviceSampler.sample(at: up)
        } else {
            serviceSampler = ServiceSampler()
        }
        s.pickle = PickleActivity.read(s.all)
        s.sessions = Self.distinct(codex(Set(grouped.keys), notice: &s.notice) + claude())
        let assignments = codexProjects()
        let knownProjects = Set(assignments.values)
        var folders = [String: ProjectRef]()
        for i in s.sessions.indices {
            let row = s.sessions[i]
            if row.provider == "Codex", let saved = assignments[row.id] {
                s.sessions[i].sourceProject = saved
            } else {
                let ref = folders[row.cwd] ?? ProjectRef.folder(row.cwd)
                folders[row.cwd] = ref
                s.sessions[i].sourceProject = ref
            }
            s.sessions[i].suggestedProject = ProjectRef.recognized(
                title: row.title, cwd: row.cwd, among: knownProjects)
            s.sessions[i].workers = (grouped[s.sessions[i].id] ?? []).sorted { $0.ram > $1.ram }
            update(&s.sessions[i])
        }
        let rank: [Phase: Int] = [.attention: 0, .working: 1, .ready: 2, .idle: 3, .stopped: 4]
        s.sessions.sort {
            if $0.active != $1.active { return $0.active }
            if $0.active && $0.phase != $1.phase { return rank[$0.phase]! < rank[$1.phase]! }
            return $0.updated > $1.updated
        }
        s.stamp = Date()
        if cached.count > 400 { cached = cached.filter { key, _ in s.sessions.contains { $0.id == key } } }
        return s
    }

    private var projectCache = [String: ProjectRef]()
    private var projectRead = Date.distantPast
    // Read only the project dictionary and membership keys. Do not load the rest of the preferences.
    private func codexProjects() -> [String: ProjectRef] {
        if Date().timeIntervalSince(projectRead) < 20 { return projectCache }
        projectRead = Date()
        let path = home.appendingPathComponent(".codex/.codex-global-state.sqlite").path
        var db: OpaquePointer?
        defer { if db != nil { sqlite3_close(db) } }
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            return projectCache
        }
        sqlite3_busy_timeout(db, 100)
        var st: OpaquePointer?
        let sql = "SELECT key,value FROM settings WHERE key IN ('thread-project-assignments','local-projects')"
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return projectCache }
        defer { sqlite3_finalize(st) }
        var info = [String: [String: Any]]()
        var status = sqlite3_step(st)
        while status == SQLITE_ROW {
            if let key = sqlite3_column_text(st, 0), let value = sqlite3_column_text(st, 1),
                let json = try? JSONSerialization.jsonObject(
                    with: Data(bytes: value, count: Int(sqlite3_column_bytes(st, 1)))) as? [String: Any]
            {
                info[String(cString: key)] = json
            }
            status = sqlite3_step(st)
        }
        guard status == SQLITE_DONE, let projects = info["local-projects"],
            let links = info["thread-project-assignments"]
        else { return projectCache }
        var result = [String: ProjectRef]()
        for (id, value) in links {
            guard let link = value as? [String: Any], link["projectKind"] as? String == "local",
                let pid = link["projectId"] as? String, let p = projects[pid] as? [String: Any],
                let name = p["name"] as? String, !name.isEmpty
            else { continue }
            result[id.lowercased()] = ProjectRef(id: "codex:" + pid, name: name)
        }
        projectCache = result
        return result
    }

    // Distinct conversations can share the same title. Identity always comes from the provider.
    static func distinct(_ rows: [Session]) -> [Session] {
        var seen = Set<String>()
        var ids = Set<String>()
        var result = rows.filter {
            let key = $0.provider + ":" + $0.id.lowercased()
            return seen.insert(key).inserted && ids.insert($0.route?.absoluteString ?? key).inserted
        }
        markRepeats(&result)
        return result
    }

    static func markRepeats(_ rows: inout [Session]) {
        let counts = Dictionary(grouping: rows, by: { $0.taskName.lowercased() })
        for i in rows.indices { rows[i].repeated = (counts[rows[i].taskName.lowercased()]?.count ?? 0) > 1 }
    }
    private func codex(_ ids: Set<String>, notice: inout String) -> [Session] {
        var db: OpaquePointer?
        let p = home.appendingPathComponent(".codex/state_5.sqlite").path
        let opened = sqlite3_open_v2(p, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        defer { if db != nil { sqlite3_close(db) } }
        guard opened == SQLITE_OK else {
            notice = "Couldn’t read the local Codex index."
            return []
        }
        sqlite3_busy_timeout(db, 200)
        let keys = ids.filter { UUID(uuidString: $0) != nil }.prefix(150).map { "'\($0)'" }.joined(
            separator: ",")
        var probe: OpaquePointer?
        let taskFields =
            sqlite3_prepare_v2(db, "SELECT agent_path, agent_role FROM threads LIMIT 0", -1, &probe, nil)
                == SQLITE_OK ? "t.agent_path,t.agent_role" : "'',''"
        sqlite3_finalize(probe)
        let sql = """
            SELECT t.id,coalesce(nullif(trim(t.name),''),nullif(t.agent_nickname,''),t.title),t.cwd,t.rollout_path,t.updated_at,t.model,
              (SELECT parent_thread_id FROM thread_spawn_edges WHERE child_thread_id=t.id LIMIT 1),t.thread_source,\(taskFields)
            FROM threads t WHERE t.archived=0 AND coalesce(t.thread_source,'user') <> 'guardian_review'
            AND (t.id IN (\(keys)) OR t.id IN
              (SELECT id FROM threads WHERE archived=0 AND coalesce(thread_source,'user')='user' ORDER BY updated_at_ms DESC LIMIT 100)
              OR t.id IN (SELECT id FROM threads WHERE archived=0 AND thread_source='subagent' ORDER BY updated_at_ms DESC LIMIT 75))
            ORDER BY t.updated_at_ms DESC
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else {
            notice = "Codex index format changed. Process view is still available."
            return []
        }
        defer { sqlite3_finalize(st) }
        func val(_ i: Int32) -> String { sqlite3_column_text(st, i).map { String(cString: $0) } ?? "" }
        var sessions = [Session]()
        while sqlite3_step(st) == SQLITE_ROW {
            let title = String(val(1).split(separator: "\n").first?.prefix(100) ?? "Codex session")
            let id = val(0).lowercased()
            if UUID(uuidString: id) == nil { continue }
            sessions.append(
                Session(
                    id: id, title: title, cwd: val(2), model: val(5), path: val(3), parent: val(6),
                    updated: sqlite3_column_double(st, 4), child: val(7) == "subagent",
                    agentTask: Session.taskLabel(path: val(8), role: val(9))))
        }
        return sessions
    }
    private struct DesktopRecord: Decodable {
        var sessionId: String, cliSessionId: String, isArchived: Bool
        var cwd: String?, title: String?, model: String?
        var fileLocation = ""
        enum CodingKeys: String, CodingKey { case sessionId, cliSessionId, isArchived, cwd, title, model }
    }
    private var records = [String: (Date, DesktopRecord)]()
    private var claudeList: [Session] = [], claudeLast = Date.distantPast

    private func desktopRecords() -> [String: DesktopRecord] {
        let root = home.appendingPathComponent("Library/Application Support/Claude/claude-code-sessions")
        var next = [String: (Date, DesktopRecord)]()
        func children(_ dir: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.isSymbolicLinkKey],
                options: .skipsHiddenFiles)) ?? []).filter {
                    (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false
                }
        }
        for account in children(root) {
            for group in children(account) {
                for url in children(group)
                where url.lastPathComponent.hasPrefix("local_") && url.pathExtension == "json" {
                    guard
                        let meta = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]
                        ),
                        let date = meta.contentModificationDate, (meta.fileSize ?? Int.max) < 4_000_000
                    else { continue }
                    if let entry = records[url.path], entry.0 == date {
                        next[url.path] = entry
                    } else if let data = try? Data(contentsOf: url),
                        var entry = try? JSONDecoder().decode(DesktopRecord.self, from: data),
                        entry.sessionId == url.deletingPathExtension().lastPathComponent,
                        UUID(uuidString: String(entry.sessionId.dropFirst(6))) != nil,
                        UUID(uuidString: entry.cliSessionId) != nil
                    {
                        entry.fileLocation = url.path
                        next[url.path] = (date, entry)
                    }
                }
            }
        }
        records = next
        return Dictionary(
            next.values.sorted { $0.0 > $1.0 }.map { ($0.1.cliSessionId.lowercased(), $0.1) },
            uniquingKeysWith: { first, _ in first })
    }

    private func cliMetadata(_ file: URL) -> (String, String) {
        guard let input = FileHandle(forReadingAtPath: file.path) else { return ("", "") }
        defer { try? input.close() }
        let head = input.readData(ofLength: 65_536)
        let length = (try? input.seekToEnd()) ?? 0
        try? input.seek(toOffset: length > 65536 ? length - 65536 : 0)
        var name = ""
        var path = ""
        for line in (head + Data([10]) + input.readData(ofLength: 65_536)).split(separator: 10) {
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else {
                continue
            }
            if let title = entry["customTitle"] as? String { name = title }
            if path.isEmpty, let cwd = entry["cwd"] as? String, cwd.hasPrefix("/") { path = cwd }
        }
        return (name, path)
    }
    func invalidateSessions() {
        cached.removeAll()
        claudeLast = .distantPast
        records.removeAll()
    }
    private func claude() -> [Session] {
        if Date().timeIntervalSince(claudeLast) < 20 { return claudeList }
        claudeLast = Date()
        let index = desktopRecords()
        let dir = home.appendingPathComponent(".claude/projects")
        var files = [(URL, Date)]()
        for project in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
            guard
                project.resolvingSymlinksInPath().deletingLastPathComponent().path
                    == dir.resolvingSymlinksInPath().path
            else { continue }
            for file
                in (try? fm.contentsOfDirectory(
                    at: project, includingPropertiesForKeys: [.contentModificationDateKey, .isSymbolicLinkKey],
                    options: .skipsHiddenFiles)) ?? [] where file.pathExtension == "jsonl"
            {
                let id = file.deletingPathExtension().lastPathComponent.lowercased()
                guard UUID(uuidString: id) != nil, index[id]?.isArchived != true,
                    let meta = try? file.resourceValues(forKeys: [
                        .contentModificationDateKey, .isSymbolicLinkKey,
                    ]),
                    meta.isSymbolicLink == false, let date = meta.contentModificationDate,
                    Date().timeIntervalSince(date) < 604800
                else { continue }
                files.append((file, date))
            }
        }
        claudeList = files.sorted { $0.1 > $1.1 }.prefix(40).map { file, date in
            let id = file.deletingPathExtension().lastPathComponent.lowercased()
            let record = index[id]
            let (title, path) = record == nil ? cliMetadata(file) : (record?.title ?? "", record?.cwd ?? "")
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return Session(
                id: id, title: name.isEmpty ? "Claude Code · " + id.suffix(6) : String(name.prefix(120)),
                cwd: path, provider: "Claude", model: record?.model ?? "", path: file.path,
                updated: date.timeIntervalSince1970, desktopID: record?.sessionId ?? "",
                desktopPath: record?.fileLocation ?? "")
        }
        return claudeList
    }
    // Parse only a bounded tail of changed logs. Do not retain prompt text, arguments, or command output.
    func update(_ s: inout Session) {
        let root =
            home.appendingPathComponent(s.provider == "Codex" ? ".codex/sessions" : ".claude/projects")
            .resolvingSymlinksInPath().path + "/"
        guard URL(fileURLWithPath: s.path).resolvingSymlinksInPath().path.hasPrefix(root),
            let a = try? fm.attributesOfItem(atPath: s.path), let len = (a[.size] as? NSNumber)?.uint64Value,
            let when = (a[.modificationDate] as? Date)?.timeIntervalSince1970
        else { return }
        s.updated = when
        if let c = cached[s.id], c.0 == len, c.1 == when {
            s.events = c.2
            s.phase = c.3
        } else if let f = FileHandle(forReadingAtPath: s.path) {
            defer { try? f.close() }
            let offset = len > 262144 ? len - 262144 : 0
            try? f.seek(toOffset: offset)
            let data = f.readData(ofLength: 262144)
            var events = [Event]()
            var phase: Phase?
            for line in data.split(separator: 10).reversed().prefix(160) {
                guard line.count < 110000,
                    let j = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any]
                else { continue }
                let pl = (j["payload"] as? [String: Any]) ?? j
                let ty = pl["type"] as? String ?? ""
                let it = pl["item"] as? [String: Any]
                var state: Phase = .working
                var label = ""
                var symbol = "bolt.horizontal"
                switch ty {
                case "task_started", "turn_started":
                    label = "Started task"
                    symbol = "play"
                case "task_complete", "turn_completed":
                    label = "Finished task"
                    state = .ready
                    symbol = "checkmark"
                case "turn_aborted", "task_cancelled", "turn_failed":
                    label = "Task stopped"
                    state = .stopped
                    symbol = "stop"
                case "request_user_input", "exec_approval_request", "apply_patch_approval_request":
                    label = "Requested approval"
                    symbol = "hand.raised"
                    state = .attention
                case "item_completed", "item_started":
                    switch it?["type"] as? String ?? "" {
                    case "CommandExecution":
                        symbol = "terminal"
                        let action = (it?["parsed_cmd"] as? [[String: Any]])?.first?["type"] as? String
                        if ty == "item_started" {
                            label = "Running command"
                        } else if let exit = it?["exit_code"] as? Int, exit != 0 {
                            label = "Command exited with code \(exit)"
                        } else {
                            switch action {
                            case "read":
                                label = "Read file"
                                symbol = "doc.text"
                            case "list_files":
                                label = "Listed files"
                                symbol = "folder"
                            case "search":
                                label = "Searched files"
                                symbol = "magnifyingglass"
                            default: label = "Ran command"
                            }
                        }
                    case "SubAgentActivity":
                        label = "Subagent activity"
                        symbol = "person.2"
                    case "FileChange":
                        let count =
                            (it?["changes"] as? [String: Any])?.count ?? (it?["changes"] as? [Any])?.count ?? 0
                        label =
                            count == 0
                            ? "Edited files" : count == 1 ? "Edited one file" : "Edited \(count) files"
                        symbol = "doc.badge.gearshape"
                    case "WebSearch":
                        label = "Searched the web"
                        symbol = "globe"
                    case "McpToolCall":
                        label = "Used connected tool"
                        symbol = "wrench.and.screwdriver"
                    case "AgentMessage":
                        label = "Sent an update"
                        symbol = "text.bubble"
                    case "ImageView":
                        label = "Reviewed image"
                        symbol = "photo"
                    default: continue
                    }
                case "function_call", "custom_tool_call":
                    switch pl["name"] as? String ?? "" {
                    case "wait":
                        label = "Waiting on a tool"
                        symbol = "clock"
                    case "exec", "exec_command":
                        label = "Running a tool"
                        symbol = "terminal"
                    case "request_user_input", "request_user_input_async":
                        label = "Requested input"
                        state = .attention
                        symbol = "questionmark.bubble"
                    case "spawn_agent":
                        label = "Started subagent"
                        symbol = "person.2"
                    default:
                        label = "Calling tool"
                        symbol = "wrench"
                    }
                case "exec_command_end", "exec_command_begin":
                    label = ty.hasSuffix("end") ? "Ran command" : "Running command"
                    symbol = "terminal"
                case "agent_message":
                    label = "Sent an update"
                    symbol = "text.bubble"
                case "user", "assistant":
                    guard s.provider == "Claude" else { continue }
                    let msg = j["message"] as? [String: Any]
                    if msg?["stop_reason"] as? String == "end_turn" {
                        state = .ready
                        label = "Finished response"
                        symbol = "checkmark"
                    } else {
                        label = ty == "user" ? "Received input" : "Assistant activity"
                    }
                default: continue
                }
                let time = j["timestamp"] as? String ?? ""
                let ts = (iso.date(from: time) ?? simple.date(from: time))?.timeIntervalSince1970 ?? when
                if phase == nil { phase = state }
                if events.last?.label != label { events.append(Event(label: label, when: ts, icon: symbol)) }
                if events.count >= 12 { break }
            }
            s.phase = phase ?? (when > Date().timeIntervalSince1970 - 50 ? .working : .idle)
            s.events = events
            cached[s.id] = (len, when, s.events, s.phase)
        }
        if s.phase == .working && Date().timeIntervalSince1970 - when > 150 { s.phase = .idle }
        if s.phase == .attention && Date().timeIntervalSince1970 - when > 7200 { s.phase = .idle }
    }
}

struct ProjectRef: Hashable, Identifiable, Codable {
    let id: String, name: String
    static let unassigned = ProjectRef(id: "other", name: "Unassigned")
    // Use names from this Mac. Ambiguous matches keep their existing assignment.
    static func recognized(title: String, cwd: String, among projects: Set<Self>) -> Self? {
        func words(_ value: String) -> String {
            value.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
        }
        let subject = " " + words(title) + " "
        let parts = cwd.split(separator: "/").map { words(String($0)) }
        var match: Self?
        for project in projects {
            let name = words(project.name)
            guard name.count >= 4, project != .unassigned else { continue }
            guard
                subject.contains(" " + name + " ")
                    || parts.contains(where: { $0 == name || $0.hasPrefix(name + " ") })
            else { continue }
            if match != nil { return nil }
            match = project
        }
        return match
    }
    static func folder(_ path: String) -> Self {
        guard path.hasPrefix("/"), path != "/", path != home.path, path != "/private/tmp", path != "/tmp" else {
            return .unassigned
        }
        let start = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        var dir = start
        var root = start
        while dir.path != "/" && dir.path != home.path {
            let git = dir.appendingPathComponent(".git")
            if let info = try? git.resourceValues(forKeys: [
                .isDirectoryKey, .isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey,
            ]), info.isSymbolicLink != true {
                root = dir
                // Git worktree links point to the common repository's .git/worktrees/<name>.
                if info.isRegularFile == true, (info.fileSize ?? 4097) <= 4096,
                    let value = try? String(contentsOf: git, encoding: .utf8), value.hasPrefix("gitdir: ")
                {
                    let admin = URL(
                        fileURLWithPath: String(value.dropFirst(8)).trimmingCharacters(
                            in: .whitespacesAndNewlines), isDirectory: true, relativeTo: dir
                    ).standardizedFileURL.deletingLastPathComponent()
                    if admin.lastPathComponent == "worktrees"
                        && admin.deletingLastPathComponent().lastPathComponent == ".git"
                    {
                        root = admin.deletingLastPathComponent().deletingLastPathComponent()
                    }
                }
                break
            }
            dir = dir.deletingLastPathComponent()
        }
        return ProjectRef(id: root.path, name: root.lastPathComponent)
    }
}

// An application record is never a conversation or evidence of a running task.
struct PickleActivity {
    static let bundleID = "com.pickle.desktop"
    var installed = false
    var running = false
    var processes: [Worker] = []
    var cpu: Double { processes.reduce(0) { $0 + $1.cpu } }
    var ram: UInt64 { processes.reduce(0) { $0 + $1.ram } }
    var status: String { running ? "Running" : (installed ? "Not running" : "Not installed") }
    static func read(_ all: [Worker]) -> Self {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter {
            !$0.isTerminated
        }
        let installed =
            !apps.isEmpty || fm.fileExists(atPath: "/Applications/Pickle.app")
            || fm.fileExists(atPath: home.appendingPathComponent("Applications/Pickle.app").path)
        let pids = Set(apps.map(\.processIdentifier))
        return Self(installed: installed, running: !pids.isEmpty, processes: related(all, pids))
    }
    static func related(_ all: [Worker], _ pids: Set<Int32>) -> [Worker] {
        guard !pids.isEmpty else { return [] }
        let children = Dictionary(grouping: all, by: \.parent)
        var rows = all.filter { pids.contains($0.pid) }
        var known = pids
        var i = 0
        while i < rows.count {
            let parent = rows[i]
            for w in children[parent.pid] ?? [] where w.born >= parent.born && known.insert(w.pid).inserted {
                rows.append(w)
            }
            i += 1
        }
        return rows
    }
}
