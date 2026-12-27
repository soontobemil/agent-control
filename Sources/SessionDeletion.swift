import AppKit
import SwiftUI

// The confirmation is bound to a provider UUID and an exact snapshot of the
// affected records. Never resolve by row position, title, or current selection.
struct SessionDeletion: Identifiable {
    let session: Session
    var id: String { session.id }
    var codex: [String: Member] = [:]
    var files: [LocalFile] = []
    var affected: Set<String> { Set(codex.keys).union([id]) }
    var permanent: Bool { session.provider == "Codex" }
    struct Member: Equatable {
        let changed: Int64, path: String, archived: Bool
    }
    struct LocalFile: Equatable {
        let url: URL, inode: UInt64, bytes: UInt64, changed: Date, directory: Bool
        init(_ url: URL, directory: Bool = false) throws {
            guard url.path == url.standardizedFileURL.path,
                url.path == url.resolvingSymlinksInPath().path,
                let attrs = try? fm.attributesOfItem(atPath: url.path),
                attrs[.type] as? FileAttributeType == (directory ? .typeDirectory : .typeRegular),
                let inode = attrs[.systemFileNumber] as? NSNumber,
                let size = attrs[.size] as? NSNumber, let date = attrs[.modificationDate] as? Date
            else {
                throw LocalError(
                    ui("The Claude record is missing, linked or changed. Refresh before deleting."))
            }
            self.url = url
            self.directory = directory
            self.inode = inode.uint64Value
            bytes = size.uint64Value
            changed = date
        }
    }
    static func prepare(_ s: Session, base: URL = home) throws -> Self {
        guard UUID(uuidString: s.id)?.uuidString.lowercased() == s.id else {
            throw LocalError(ui("This session has no verified UUID."))
        }
        var plan = Self(session: s)
        if s.provider == "Codex" {
            plan.codex = try codexFamily(s.id, base: base)
            guard let target = plan.codex[s.id], !target.archived, target.path == s.path else {
                throw LocalError(ui("This Codex session changed or was archived. Refresh the list."))
            }
        } else if s.provider == "Claude" {
            let root = base.appendingPathComponent(".claude/projects")
            let file = URL(fileURLWithPath: s.path)
            guard file.deletingLastPathComponent().deletingLastPathComponent().path == root.path,
                file.lastPathComponent.lowercased() == s.id + ".jsonl"
            else { throw LocalError(ui("Unexpected Claude transcript location.")) }
            let transcript = try LocalFile(file)
            let sidecar = file.deletingPathExtension()
            if fm.fileExists(atPath: sidecar.path) {
                plan.files.append(try LocalFile(sidecar, directory: true))
            }
            if !s.desktopID.isEmpty || !s.desktopPath.isEmpty {
                let folder = base.appendingPathComponent(
                    "Library/Application Support/Claude/claude-code-sessions")
                let metadata = URL(fileURLWithPath: s.desktopPath)
                let record = try LocalFile(metadata)
                guard s.desktopID.hasPrefix("local_"),
                    UUID(uuidString: String(s.desktopID.dropFirst(6))) != nil,
                    metadata.lastPathComponent == s.desktopID + ".json",
                    metadata.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                        .path == folder.path,
                    record.bytes < 4_000_000, let data = try? Data(contentsOf: metadata),
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    json["sessionId"] as? String == s.desktopID,
                    (json["cliSessionId"] as? String)?.lowercased() == s.id,
                    json["isArchived"] as? Bool == false
                else {
                    throw LocalError(
                        ui("Claude Desktop’s record does not match this session. Nothing was moved."))
                }
                plan.files.append(record)
            }
            // Move the main conversation last, after validating all related records.
            plan.files.append(transcript)
        } else {
            throw LocalError(ui("Deletion is unavailable for this provider."))
        }
        return plan
    }

    // The CLI cascades to spawned sessions, including those outside the recent list.
    static func codexFamily(_ id: String, base: URL) throws -> [String: Member] {
        // A freshly migrated index can be temporarily unavailable. Retry only
        // the read on this background queue. Never repeat a delete command.
        do { return try readFamily(id, base: base) } catch {
            Thread.sleep(forTimeInterval: 0.2)
            return try readFamily(id, base: base)
        }
    }
    private static func readFamily(_ id: String, base: URL) throws -> [String: Member] {
        guard let uuid = UUID(uuidString: id) else { throw LocalError(ui("Missing session ID.")) }
        let failure = LocalError(ui("Couldn’t verify the Codex session and its subagents."))
        var db: OpaquePointer?
        defer { if db != nil { sqlite3_close(db) } }
        let path = base.appendingPathComponent(".codex/state_5.sqlite").path
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            throw failure
        }
        sqlite3_busy_timeout(db, 500)
        let query = """
            WITH RECURSIVE branch(id) AS (
              SELECT id FROM threads WHERE id = '\(uuid.uuidString.lowercased())'
              UNION SELECT child_thread_id FROM thread_spawn_edges JOIN branch ON parent_thread_id=branch.id
            )
            SELECT t.id,t.updated_at_ms,t.rollout_path,t.archived FROM branch JOIN threads t ON branch.id=t.id
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, query, -1, &st, nil) == SQLITE_OK else { throw failure }
        defer { sqlite3_finalize(st) }
        var rows = [String: Member]()
        var status = sqlite3_step(st)
        while status == SQLITE_ROW {
            guard let key = sqlite3_column_text(st, 0), let file = sqlite3_column_text(st, 2) else {
                throw failure
            }
            rows[String(cString: key)] = Member(
                changed: sqlite3_column_int64(st, 1), path: String(cString: file),
                archived: sqlite3_column_int(st, 3) != 0)
            status = sqlite3_step(st)
        }
        guard status == SQLITE_DONE else { throw failure }
        return rows
    }

    func hasActiveWork(_ sample: Sample) -> Bool {
        let keys = affected
        return sample.sessions.contains { $0.provider == session.provider && keys.contains($0.id) && $0.active }
    }
    func validate(_ sample: Sample, base: URL = home) throws {
        guard !hasActiveWork(sample) else {
            throw LocalError(ui("Finish the active session and its subagents first."))
        }
        let matches = sample.sessions.filter { $0.id == id && $0.provider == session.provider }
        guard matches.count == 1, let current = matches.first, current.path == session.path,
            current.updated == session.updated, current.desktopID == session.desktopID,
            current.desktopPath == session.desktopPath
        else {
            throw LocalError(ui("The session changed. Review it again before deleting."))
        }
        // Check recent activity in descendants omitted by the dashboard's row limit, too.
        if permanent {
            let visible = Set(sample.sessions.filter { $0.provider == "Codex" }.map(\.id))
            let reader = Sampler()
            for (key, member) in codex where !member.archived && !visible.contains(key) {
                var hidden = Session(id: key, title: "", cwd: "", path: member.path)
                reader.update(&hidden)
                if hidden.active { throw LocalError(ui("Finish the active session and its subagents first.")) }
            }
        }
        let fresh = try Self.prepare(current, base: base)
        guard codex == fresh.codex, files == fresh.files else {
            throw LocalError(
                ui("The conversation or linked records changed. Review them again before deleting."))
        }
    }
    func execute(_ sample: Sample, base: URL = home) throws {
        try validate(sample, base: base)
        if permanent {
            let locations = [
                "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
                "/Applications/Codex.app/Contents/Resources/codex", "/opt/homebrew/bin/codex",
                "/usr/local/bin/codex",
            ]
            guard let path = locations.first(where: fm.isExecutableFile(atPath:)) else {
                throw LocalError(ui("Couldn’t find the Codex CLI."))
            }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: path)
            proc.arguments = ["delete", id, "--force"]
            proc.currentDirectoryURL = base
            proc.environment = [
                "HOME": base.path, "CODEX_HOME": base.appendingPathComponent(".codex").path,
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin",
            ]
            proc.standardInput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            proc.standardOutput = FileHandle.nullDevice
            try proc.run()
            DispatchQueue.global().asyncAfter(deadline: .now() + 30) { if proc.isRunning { proc.terminate() } }
            proc.waitUntilExit()
            guard proc.terminationStatus == 0, try Self.codexFamily(id, base: base).isEmpty else {
                throw LocalError(
                    ui("Codex did not confirm deletion. Check the original session before trying again."))
            }
        } else {
            try trashFiles(move: Self.moveToTrash)
        }
    }
    static func moveToTrash(_ url: URL) throws -> URL {
        var result: NSURL?
        try fm.trashItem(at: url, resultingItemURL: &result)
        guard let result else { throw LocalError(ui("Check the moved record in Finder’s Trash.")) }
        return result as URL
    }
    func trashFiles(move: (URL) throws -> URL) throws {
        var moved = [(URL, URL)]()
        do {
            for file in files {
                guard try LocalFile(file.url, directory: file.directory) == file else {
                    throw LocalError(ui("A Claude file changed."))
                }
                moved.append((try move(file.url), file.url))
            }
        } catch {
            var restored = true
            for (src, dst) in moved.reversed() {
                do { try fm.moveItem(at: src, to: dst) } catch { restored = false }
            }
            throw LocalError(
                restored
                    ? ui(
                        "Couldn’t move the Claude session to Trash. Check that its files are accessible and try again."
                    )
                    : ui("Some Claude records are in Trash. Restore them in Finder before trying again."))
        }
    }
}

struct DeleteSessionButton: View {
    @ObservedObject var store: Store
    let session: Session
    var body: some View {
        Button(ui("Delete Session…"), systemImage: "trash", role: .destructive) { store.requestDelete(session) }
            .disabled(store.deletionBusy).help(
                bilingual("Delete the original \(session.provider) session…", "\(session.provider) 원본 세션 삭제…"))
    }
}
struct DeleteSessionSheet: View {
    @ObservedObject var store: Store
    let plan: SessionDeletion
    var body: some View {
        let s = plan.session
        let busy = plan.hasActiveWork(store.sample)
        let keys = plan.affected
        let servers = store.sample.servers.filter { keys.contains($0.owner) }
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SessionIcon(session: s, edge: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.permanent ? ui("Delete from Codex?") : ui("Move Claude Code session to Trash?"))
                        .font(
                            .headline)
                    Text(s.displayName).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(store.project(of: s).name).fontWeight(.medium)
                if s.title != s.taskName { Text(s.title).lineLimit(2) }
                Text(s.id).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            }.foregroundStyle(.secondary)
            if plan.permanent {
                Text(ui("This permanently deletes the original Codex conversation. You can’t undo it."))
                if keys.count > 1 {
                    Text(
                        bilingual(
                            "Codex will also delete \(keys.count-1) linked subagent \(keys.count==2 ? "record":"records"), including any outside this list.",
                            "이 목록에 보이지 않는 기록을 포함해 연결된 하위 에이전트 기록 \(keys.count-1)개도 함께 영구 삭제됩니다.")
                    ).fontWeight(.medium)
                }
            } else {
                Text(
                    bilingual(
                        "Moves the original transcript\(s.desktopID.isEmpty ? "" : ", its Claude Desktop record")\(plan.files.contains(where:{$0.directory}) ? " and its session folder" : "") to this Mac’s Trash. Synced copies and shared history may remain.",
                        "원본 대화 파일\(s.desktopID.isEmpty ? "" : ", Claude 데스크톱 기록")\(plan.files.contains(where:{$0.directory}) ? ", 세션 폴더" : "")을 이 Mac의 휴지통으로 옮깁니다. 동기화된 복사본과 공유 기록은 남을 수 있습니다."
                    )
                )
            }
            Text(ui("Your project files stay in place. Running processes and preview servers keep running."))
                .foregroundStyle(.secondary)
            if !servers.isEmpty {
                Label(
                    bilingual(
                        "\(servers.count) running \(servers.count==1 ? "preview":"previews") · \(sizeText(servers.reduce(UInt64(0)){$0+$1.ram}))",
                        "미리보기 서버 \(servers.count)개 실행 중 · \(sizeText(servers.reduce(UInt64(0)){$0+$1.ram}))"),
                    systemImage: "server.rack"
                ).font(.callout)
            }
            if busy {
                Label(ui("Finish the active session or subagent before deleting."), systemImage: "hand.raised")
                    .foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button(ui("Cancel")) { store.deletion = nil }.keyboardShortcut(.cancelAction)
                Button(plan.permanent ? ui("Delete Permanently") : ui("Move to Trash"), role: .destructive) {
                    store.deleteConfirmed(plan)
                }
                .disabled(busy || store.deletionBusy)
            }
        }.padding(22).frame(width: 452).fixedSize(horizontal: false, vertical: true)
    }
}
