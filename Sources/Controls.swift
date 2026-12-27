import AppKit
import Foundation
import SwiftUI

struct Service: Identifiable {
    var id: String, name: String, image: String, port: String, state: String, age: String
    var postgres: Bool { image.split(separator: ":").first?.split(separator: "/").last == "postgres" }
    var paused: Bool { state == "paused" }
    var autoRemove = false
}
struct DiskImage: Identifiable { var id: String, name: String, size: String }
struct DockerState {
    var services: [Service] = [], spare: [DiskImage] = [], message = ui("Reading Docker Desktop…")
    var stamp = Date.distantPast
    var databases: [Service] { services.filter { $0.postgres } }
}
struct LocalError: LocalizedError {
    let note: String
    init(_ s: String) { note = s }
    var errorDescription: String? { ui(note) }
}
enum Docker {
    static let cli = "/usr/local/bin/docker"
    static func call(_ args: [String], limit: Double = 12) throws -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: cli)
        p.arguments = ["--context", "desktop-linux"] + args
        p.environment = ["HOME": home.path, "PATH": "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin"]
        p.standardInput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.standardOutput = pipe
        try p.run()
        DispatchQueue.global().asyncAfter(deadline: .now() + limit) { if p.isRunning { p.terminate() } }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw LocalError(ui("Docker couldn’t complete the check. Verify Docker Desktop and local access."))
        }
        return String(decoding: data, as: UTF8.self)
    }
    static func local() throws {
        let endpoint = try call([
            "context", "inspect", "desktop-linux", "--format", "{{.Endpoints.docker.Host}}",
        ]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard endpoint.hasPrefix("unix://") else {
            throw LocalError(ui("Only a local Docker Desktop socket is supported."))
        }
    }
    static func read() -> DockerState {
        var r = DockerState()
        do {
            try local()
            var ids = [String]()
            for row in try call([
                "ps", "-a", "--no-trunc", "--format",
                "{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.State}}\t{{.RunningFor}}",
            ]).split(separator: "\n") {
                let cols = row.components(separatedBy: "\t")
                guard cols.count == 6 else { throw LocalError(ui("Unrecognized Docker response.")) }
                ids.append(cols[0])
                if ["paused", "running"].contains(cols[4]) {
                    let port =
                        cols[3].components(separatedBy: "->").first?.split(separator: ":").last.map(String.init)
                        ?? ""
                    r.services.append(
                        Service(
                            id: cols[0], name: cols[1], image: cols[2], port: port, state: cols[4], age: cols[5]
                        ))
                }
            }
            var used = Set<String>()
            if !ids.isEmpty {
                let rows = try call(
                    ["container", "inspect", "--format", "{{.Id}}\t{{.Image}}\t{{.HostConfig.AutoRemove}}"]
                        + ids
                ).split(separator: "\n")
                guard rows.count == ids.count else {
                    throw LocalError(ui("Container list changed. Please refresh."))
                }
                for row in rows {
                    let parts = row.components(separatedBy: "\t")
                    guard parts.count == 3, ids.contains(parts[0]), parts[1].hasPrefix("sha256:") else {
                        throw LocalError(ui("Incomplete Docker inventory."))
                    }
                    used.insert(parts[1])
                    if let i = r.services.firstIndex(where: { $0.id == parts[0] }) {
                        r.services[i].autoRemove = parts[2] == "true"
                    }
                }
            }
            let images = try call([
                "image", "ls", "--no-trunc", "--format", "{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.Size}}",
            ])
            for row in images.split(separator: "\n") {
                let v = row.components(separatedBy: "\t")
                if v.count == 3 && v[0].hasPrefix("sha256:") && !used.contains(v[0])
                    && !r.spare.contains(where: { $0.id == v[0] })
                {
                    r.spare.append(DiskImage(id: v[0], name: v[1], size: v[2]))
                }
            }
            r.message = ui("Local Docker Desktop")
            r.stamp = Date()
        } catch {
            r.message = error.localizedDescription
            r.spare = []
        }
        return r
    }
    static func clients(_ s: Service) throws -> Int {
        guard s.postgres, !s.paused else { throw LocalError(ui("Choose a running PostgreSQL database.")) }
        try local()
        let sql =
            "SELECT count(*) FROM pg_stat_activity WHERE backend_type='client backend' AND pid<>pg_backend_pid()"
        let count = try call([
            "exec", "-u", "postgres", s.id, "psql", "-X", "-w", "-At", "-d", "postgres", "-c", sql,
        ])
        guard let n = Int(count.trimmingCharacters(in: .whitespacesAndNewlines)), n >= 0 else {
            throw LocalError(ui("Couldn’t count database clients."))
        }
        return n
    }
    static func act(_ s: Service) throws -> String {
        try local()
        guard s.postgres, let fresh = read().services.first(where: { $0.id == s.id }), fresh.state == s.state
        else { throw LocalError(ui("Container state changed. Refresh and try again.")) }
        if !s.paused {
            // Never stop or delete a database, including disposable --rm containers.
            guard try clients(s) == 0 else {
                throw LocalError(ui("Database has clients or could not be verified. Left it running."))
            }
        }
        _ = try call([s.paused ? "unpause" : "pause", s.id])
        return s.paused
            ? bilingual("Resumed \(s.name)", "\(s.name) 실행을 재개했습니다.")
            : bilingual("Paused \(s.name). Its data is intact.", "\(s.name) 실행을 일시 정지했습니다. 데이터는 그대로 유지됩니다.")
    }
    static func remove(_ i: DiskImage) throws -> String {
        guard read().spare.contains(where: { $0.id == i.id }) else {
            throw LocalError(ui("Image is no longer eligible. Refresh Docker."))
        }
        _ = try call(["image", "rm", "--no-prune", i.id])
        return bilingual("Removed \(i.name)", "\(i.name) 이미지를 삭제했습니다.")
    }
}
struct Job: Identifiable {
    let id = UUID()
    var path: URL, script: String
    var status = "Queued", pid: Int32 = 0
    var running: Bool { status == "Running" }
}
enum Action: Identifiable {
    case stop(Worker)
    case restart(Worker)
    case arm(Worker)
    case container(Service)
    case erase(DiskImage)
    case run(Job)
    case cancel(Job)
    var id: String { title }
    var title: String {
        switch self {
        case .stop(let w): return bilingual("Stop preview on :\(w.port)?", "포트 \(w.port)의 미리보기 서버를 중지할까요?")
        case .restart(let w):
            return bilingual("Restart :\(w.port) when idle?", "유휴 상태가 되면 포트 \(w.port)의 서버를 재시작할까요?")
        case .arm(let w): return bilingual("Watch :\(w.port) for cleanup?", "포트 \(w.port)의 서버를 자동으로 중지할까요?")
        case .container(let s):
            return s.paused
                ? bilingual("Resume \(s.name)?", "\(s.name) 실행을 재개할까요?")
                : bilingual("Pause \(s.name)?", "\(s.name) 실행을 일시 정지할까요?")
        case .erase(let i): return bilingual("Remove \(i.name)?", "\(i.name) 이미지를 삭제할까요?")
        case .run(let j): return bilingual("Queue npm run \(j.script)?", "npm run \(j.script) 명령을 대기열에 추가할까요?")
        case .cancel: return ui("Cancel this job?")
        }
    }
    var button: String {
        switch self {
        case .stop: return ui("Stop preview")
        case .restart: return ui("Watch for idle")
        case .arm: return ui("Enable")
        case .container(let s): return s.paused ? ui("Resume") : ui("Pause")
        case .erase: return ui("Remove image")
        case .run: return ui("Queue")
        case .cancel: return ui("Cancel job")
        }
    }
    var message: String {
        switch self {
        case .stop(let w):
            return
                bilingual(
                    "Send SIGTERM to PID \(w.pid) in \(shortPath(w.cwd)). The server must have no connected clients. This may interrupt other tools.",
                    "\(shortPath(w.cwd))의 프로세스 \(w.pid)에 종료 신호를 보냅니다. 연결이 없는 서버만 중지할 수 있습니다. 다른 도구의 작업이 중단될 수 있습니다."
                )
        case .restart(let w):
            return
                bilingual(
                    "Wait until all detected Next.js previews in \(shortPath(w.cwd)) have no clients, low CPU and no active matched sessions for two minutes. Then update the modification time of the Next.js config to request a reload. Contents stay unchanged. This may affect other watchers in that folder.",
                    "\(shortPath(w.cwd))의 모든 Next.js 서버에 2분간 연결과 활성 세션이 없고 CPU 사용률이 낮으면 설정 파일의 수정 시각을 갱신해 재시작을 요청합니다. 파일 내용은 변경하지 않습니다. 같은 폴더를 감시하는 다른 도구도 반응할 수 있습니다."
                )
        case .arm:
            return
                ui(
                    "Stop this one server after its matched session finishes and it has no clients and low CPU for 15 continuous minutes. This rule expires when the app exits."
                )
        case .container(let s):
            return s.paused
                ? ui("Resume this PostgreSQL container and its existing data.")
                : ui(
                    "Run a read-only PostgreSQL client-count query first. Pause only if it reports zero other clients. Pausing suspends access and retains memory and data."
                )
        case .erase(let i):
            return
                bilingual(
                    "Remove only the selected local image (\(i.size)). All containers including stopped ones are checked again. Rebuilding or downloading may be required.",
                    "중지된 컨테이너까지 다시 확인한 뒤 선택한 로컬 이미지(\(i.size))만 삭제합니다. 나중에 다시 빌드하거나 다운로드해야 할 수 있습니다.")
        case .run(let j):
            return
                bilingual(
                    "Run scripts from \(j.path.path) as your Mac user, including npm pre/post scripts. Queue only trusted projects. Output is discarded.",
                    "현재 Mac 계정으로 \(j.path.path)의 npm 사전 및 사후 스크립트까지 실행합니다. 신뢰할 수 있는 프로젝트만 추가하세요. 출력은 저장하지 않습니다."
                )
        case .cancel:
            return
                ui(
                    "Queued work is removed. For a running job this sends an interrupt to the npm task and its process group."
                )
        }
    }
}
enum Safety {
    static func stop(_ w: Worker) throws {
        guard w.kind == 1, w.clients == 0, w.port > 0, ac_stop(w.pid, w.born, w.port) != 0 else {
            throw LocalError(ui("The preview changed, has clients, or could not be stopped."))
        }
    }
    static func config(_ w: Worker) -> URL? {
        guard w.isDev, w.kind == 1, w.cwd.hasPrefix("/") else { return nil }
        for n in ["next.config.ts", "next.config.mjs", "next.config.js", "next.config.mts"] {
            let p = URL(fileURLWithPath: w.cwd).appendingPathComponent(n)
            if let attrs = try? fm.attributesOfItem(atPath: p.path),
                attrs[.type] as? FileAttributeType == .typeRegular,
                (attrs[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
                (attrs[.referenceCount] as? NSNumber)?.intValue == 1
            {
                return p
            }
        }
        return nil
    }
    static func readyToReload(_ w: Worker, among servers: [Worker]) -> Bool {
        let shared = servers.filter { $0.cwd == w.cwd }
        return w.isDev && shared.contains(where: { $0.id == w.id })
            && shared.allSatisfy { $0.clients == 0 && $0.cpu < 1 && $0.port > 0 }
    }
    static func reload(_ w: Worker) throws {
        guard let cfg = config(w), w.clients == 0, ac_verify_group(w.pid, w.born, w.port, w.cwd) != 0 else {
            throw LocalError(ui("Reload blocked. The server changed or has clients."))
        }
        try fm.setAttributes([.modificationDate: Date()], ofItemAtPath: cfg.path)
    }
    static func eligible(_ w: Worker, session: Session?) -> Bool {
        guard let s = session, !w.owner.isEmpty, w.owner == s.id, w.quiet, s.provider == "Codex",
            s.phase == .ready, let e = s.events.first, e.label == "Finished task", e.when >= w.started
        else { return false }
        return true
    }
    static func canStart(pending: Int, running: Int, heavy: Int, pressure: Int32, maxJobs: Int, hold: Bool)
        -> Bool
    {
        pending > 0 && running < maxJobs && (!hold || (pressure != 4 && heavy < maxJobs))
    }
}
