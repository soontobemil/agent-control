import Foundation

// Opt-in integration test. Only random IDs in a brand new, isolated CODEX_HOME are eligible.
enum CodexDeletionTests {
    static func run() throws {
        let root = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
            "AgentControlCodex-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let container = root.appendingPathComponent(".codex")
        let stamp = ISO8601DateFormatter().string(from: Date())
        let day = stamp.prefix(10).replacingOccurrences(of: "-", with: "/")
        let folder = container.appendingPathComponent("sessions/" + day)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let ids = (0..<3).map { _ in UUID().uuidString.lowercased() }
        for (i, id) in ids.enumerated() {
            let file = folder.appendingPathComponent(
                "rollout-" + stamp.prefix(19).replacingOccurrences(of: ":", with: "-") + "-" + id + ".jsonl")
            var meta: [String: Any] = [
                "id": id, "timestamp": stamp, "cwd": root.path, "originator": "codex_cli_rs",
                "cli_version": "0.171.0", "source": "cli", "model_provider": "openai",
            ]
            if i == 1 {
                meta["source"] = [
                    "subagent": [
                        "thread_spawn": [
                            "parent_thread_id": ids[0], "depth": 1, "agent_nickname": "Test",
                            "agent_path": "/root/test",
                        ]
                    ]
                ]
                meta["thread_source"] = "subagent"
            }
            let message: [String: Any] = [
                "type": "message", "role": "user",
                "content": [["type": "input_text", "text": "Disposable test"]],
            ]
            var data = Data()
            for (kind, payload) in [("session_meta", meta), ("response_item", message)] {
                data.append(
                    try JSONSerialization.data(withJSONObject: [
                        "timestamp": stamp, "type": kind, "payload": payload,
                    ]))
                data.append(10)
            }
            try data.write(to: file)
        }
        func invoke(_ arguments: [String]) throws {
            let process = Process()
            process.executableURL = URL(
                fileURLWithPath:
                    "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex")
            process.currentDirectoryURL = root
            process.environment = [
                "HOME": root.path, "CODEX_HOME": container.path, "TMPDIR": root.path,
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            ]
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw LocalError("Could not prepare synthetic Codex history")
            }
        }
        try invoke(["archive", ids[0]])
        try invoke(["unarchive", ids[0]])
        try invoke(["migrate-rollouts", "--apply", "--thread", ids[0], "--thread", ids[1]])
        // Emulate the running provider in this newly created test home. Keep
        // SQLite's WAL sidecars available after the isolated CLI exits.
        let dbPath = container.appendingPathComponent("state_5.sqlite").path
        precondition(root != home && dbPath.hasPrefix(root.path + "/.codex/"))
        var provider: OpaquePointer?
        defer { if provider != nil { sqlite3_close(provider) } }
        guard sqlite3_open_v2(dbPath, &provider, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
            sqlite3_exec(provider, "SELECT count(*) FROM threads", nil, nil, nil) == SQLITE_OK
        else { throw LocalError("Missing synthetic provider index") }
        func records(_ n: Int) throws -> [String: SessionDeletion.Member] {
            try SessionDeletion.codexFamily(ids[n], base: root)
        }
        let family = try records(0)
        let neighbor = try records(2)
        precondition(Set(family.keys) == Set(ids.prefix(2)) && neighbor.count == 1)
        let session = Session(
            id: ids[0], title: "Test", cwd: root.path, path: family[ids[0]]!.path, phase: .ready)
        let child = Session(
            id: ids[1], title: "Test", cwd: root.path, path: family[ids[1]]!.path, parent: ids[0],
            phase: .working)
        let plan = try SessionDeletion.prepare(session, base: root)
        let sub = try SessionDeletion.prepare(child, base: root)
        precondition(plan.affected == Set(ids.prefix(2)) && sub.affected == [ids[1]])
        var sample = Sample()
        sample.sessions = [session, child]
        SessionDeletionTests.rejected { try plan.validate(sample, base: root) }
        sample.sessions[1].phase = .ready
        try plan.execute(sample, base: root)
        let after = try records(0)
        let spawned = try records(1)
        let other = try records(2)
        precondition(after.isEmpty && spawned.isEmpty && Set(other.keys) == Set(neighbor.keys))
        print(
            "PASS isolated Codex deletion through the app, active child guard, descendant cascade, identical-title neighbor preserved"
        )
    }
}
