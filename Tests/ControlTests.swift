import AppKit
import Foundation

@main struct Test {
    static func main() throws {
        let base = URL(fileURLWithPath: CommandLine.arguments[1])
        guard base.path.hasPrefix("/private/tmp/agent-control-test."), let id = Int32(CommandLine.arguments[2])
        else { fatalError("Use test.sh") }
        let state = Store()
        let s = Sampler()
        let initial = s.sample()
        print(
            "Live sample", initial.sessions.count, "sessions", initial.servers.count, "servers",
            initial.servers.filter { !$0.owner.isEmpty }.count, "attributed")
        guard let w = initial.servers.first(where: { $0.parent == id && $0.cwd == base.path }), w.isDev,
            w.clients == 0
        else {
            print(
                "Fixture not ready", base.path, id,
                initial.servers.filter { $0.parent == id }.map { ($0.cwd, $0.port, $0.clients, $0.isDev) })
            exit(3)
        }
        assert(ac_verify(w.pid, w.born + 1, w.port, 0) == 0)
        assert(ac_verify(w.pid, w.born, w.port + 1, 0) == 0)
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(w.port).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let ok = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        assert(ok == 0)
        Thread.sleep(forTimeInterval: 0.35)
        assert(ac_verify(w.pid, w.born, w.port, 0) == 0)
        let connected = s.sample().servers.first { $0.id == w.id }!
        assert(connected.clients > 0)
        assert(!Safety.readyToReload(w, among: [w, connected]))
        assert(ac_verify_group(w.pid, w.born, w.port, w.cwd) == 0)
        var busy = w
        busy.cpu = 2
        assert(!Safety.readyToReload(w, among: [busy]))
        assert(Safety.readyToReload(w, among: [w]))
        let complete = Session(
            id: "owner", title: "Fixture", cwd: w.cwd, phase: .ready,
            events: [Event(label: "Finished task", when: w.started + 100, icon: "checkmark")])
        let old = Worker(
            pid: 0, parent: 0, kind: 1, born: 1, ram: 0, ticks: 0, port: 1234, clients: 0, owner: "owner",
            name: "test", cwd: w.cwd)
        assert(Safety.eligible(old, session: complete))
        var active = complete
        active.phase = .working
        assert(!Safety.eligible(old, session: active))
        var testSample = Sample()
        testSample.all = [old]
        testSample.sessions = [active]
        assert(testSample.activeOwner(in: w.cwd))
        testSample.sessions = [complete]
        assert(!testSample.activeOwner(in: w.cwd))
        var watcher = Worker(
            pid: 0, parent: 0, kind: 3, born: 1, ram: 0, ticks: 0, port: 0, clients: 0, owner: "",
            name: "vitest", cwd: w.cwd)
        testSample.all = [watcher]
        assert(testSample.busyWorkers == 0)
        watcher.cpu = 5
        testSample.all = [watcher]
        assert(testSample.busyWorkers == 1)
        do {
            try Safety.stop(connected)
            fatalError("unsafe stop")
        } catch {}
        do {
            try Safety.reload(connected)
            fatalError("unsafe restart")
        } catch {}
        close(fd)
        Thread.sleep(forTimeInterval: 1)
        assert(!Safety.eligible(w, session: nil))
        assert(!Safety.canStart(pending: 1, running: 1, heavy: 0, pressure: 1, maxJobs: 1, hold: true))
        assert(!Safety.canStart(pending: 1, running: 0, heavy: 2, pressure: 1, maxJobs: 1, hold: true))
        assert(!Safety.canStart(pending: 1, running: 0, heavy: 0, pressure: 4, maxJobs: 1, hold: true))
        assert(Safety.canStart(pending: 1, running: 0, heavy: 0, pressure: 1, maxJobs: 1, hold: true))
        print("PASS identity, connected clients, missing owner, launch limits")
        let cfg = Safety.config(w)!
        let bytes = try Data(contentsOf: cfg)
        try Safety.reload(w)
        var respawn: Worker?
        for _ in 0..<24 {
            Thread.sleep(forTimeInterval: 0.9)
            if let n = s.sample().servers.first(where: {
                $0.parent == id && $0.cwd == base.path && $0.port == w.port && $0.born != w.born
                    && $0.clients == 0
            }) {
                respawn = n
                break
            }
        }
        let bytesAfter = try Data(contentsOf: cfg)
        guard let n = respawn, bytes == bytesAfter else {
            print("Reload failed")
            exit(4)
        }
        print("PASS restart", w.pid, "→", n.pid, "config contents identical")
        try Safety.stop(n)
        Thread.sleep(forTimeInterval: 1)
        assert(ac_verify(n.pid, n.born, n.port, 1) == 0)
        print("PASS stopped test server")
        state.paused = true
        state.jobs = [Job(path: base, script: "test"), Job(path: base, script: "build")]
        state.sample = Sample()
        state.startNext()
        guard state.jobs.first?.status == "Running", state.jobs.last?.status == "Queued" else { exit(5) }
        RunLoop.current.run(until: Date().addingTimeInterval(5))
        print("Sample jobs", state.jobs.map { $0.status })
        if state.jobs[0].status != "Passed" { exit(6) }
        print("PASS queued npm test")
    }
}
