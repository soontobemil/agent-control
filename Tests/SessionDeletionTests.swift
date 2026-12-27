import Foundation

enum SessionDeletionTests {
    static func rejected(_ run: () throws -> Void) {
        do {
            try run()
            preconditionFailure("Expected the operation to be blocked")
        } catch {}
    }
    static func run() throws {
        let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
            "AgentControlTests-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: base) }
        let id = UUID().uuidString.lowercased()
        let desktop = "local_" + UUID().uuidString.lowercased()
        let folder = base.appendingPathComponent(".claude/projects/demo")
        let metadata = base.appendingPathComponent(
            "Library/Application Support/Claude/claude-code-sessions/account/group/\(desktop).json")
        let transcript = folder.appendingPathComponent(id + ".jsonl")
        let sidecar = transcript.deletingPathExtension()
        let unrelated = folder.appendingPathComponent(UUID().uuidString.lowercased() + ".jsonl")
        try fm.createDirectory(at: sidecar, withIntermediateDirectories: true)
        try fm.createDirectory(at: metadata.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture".utf8).write(to: transcript)
        try Data("unrelated".utf8).write(to: unrelated)
        func link(_ key: String) throws {
            try JSONSerialization.data(withJSONObject: [
                "sessionId": desktop, "cliSessionId": key, "isArchived": false,
            ]).write(to: metadata)
        }
        let session = Session(
            id: id, title: "Sample", cwd: base.path, provider: "Claude", path: transcript.path,
            desktopID: desktop, desktopPath: metadata.path)
        var wrong = session
        wrong.path = unrelated.path
        rejected { _ = try SessionDeletion.prepare(wrong, base: base) }
        wrong.path = base.appendingPathComponent(id + ".jsonl").path
        try fm.createSymbolicLink(atPath: wrong.path, withDestinationPath: transcript.path)
        rejected { _ = try SessionDeletion.prepare(wrong, base: base) }
        try link(UUID().uuidString)
        rejected { _ = try SessionDeletion.prepare(session, base: base) }
        try link(id)
        let plan = try SessionDeletion.prepare(session, base: base)
        precondition(plan.files.count == 3)
        var sample = Sample()
        sample.sessions = [session]
        try plan.validate(sample, base: base)
        sample.sessions[0].phase = .working
        rejected { try plan.validate(sample, base: base) }
        sample.sessions[0].phase = .attention
        rejected { try plan.validate(sample, base: base) }
        sample.sessions = [session]
        func move(_ url: URL) throws -> URL {
            let dst = base.appendingPathComponent("trash-" + url.lastPathComponent)
            try fm.moveItem(at: url, to: dst)
            return dst
        }
        rejected {
            try plan.trashFiles { url in
                if url == metadata { throw LocalError("Injected move failure") }
                return try move(url)
            }
        }
        try plan.validate(sample, base: base)
        try Data("changed".utf8).write(to: transcript)
        rejected { try plan.validate(sample, base: base) }
        let current = try SessionDeletion.prepare(session, base: base)
        if CommandLine.arguments.contains("--trash-fixture") {
            var items = [(URL, URL)]()
            try current.trashFiles { url in
                precondition(url.path.hasPrefix(base.path + "/"))
                let destination = try SessionDeletion.moveToTrash(url)
                items.append((destination, url))
                return destination
            }
            precondition(items.count == 3 && items.allSatisfy { !fm.fileExists(atPath: $0.1.path) })
            for (src, dst) in items { try fm.moveItem(at: src, to: dst) }
            print("PASS macOS Trash and restore of three generated records")
        }
        let refreshed = try SessionDeletion.prepare(session, base: base)
        try refreshed.trashFiles(move: move)
        precondition(current.files.allSatisfy { !fm.fileExists(atPath: $0.url.path) })
        precondition(fm.fileExists(atPath: unrelated.path))
        print("PASS Claude transcript, metadata, folder, rollback, wrong IDs, active and stale session guards")
    }
}
