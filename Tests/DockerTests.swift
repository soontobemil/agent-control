import Foundation

@main struct DockerTests {
    static func main() throws {
        guard Docker.cli.hasPrefix("/private/tmp/agent-control-fake."),
            Docker.cli.hasSuffix("/fake-docker")
        else { fatalError("Use Tests/docker.sh") }

        let data = Docker.read()
        assert(data.databases.count == 3)
        assert(data.spare.map { $0.id } == ["sha256:ok"])
        let idle = data.databases.first { $0.name == "idle" }!
        assert(idle.autoRemove && idle.port == "5433")
        let busy = data.databases.first { $0.name == "busy" }!
        let clients = try Docker.clients(busy)
        assert(clients == 2)
        do {
            _ = try Docker.act(busy)
            fatalError("Pause allowed with connected clients")
        } catch let error as LocalError {
            assert(error.note.contains("clients"))
        }
        _ = try Docker.act(idle)
        _ = try Docker.act(data.databases.first { $0.paused }!)
        do {
            _ = try Docker.remove(DiskImage(id: "sha256:old", name: "old", size: "1GB"))
            fatalError("Image still referenced by a stopped container")
        } catch let error as LocalError {
            assert(error.note.contains("eligible"))
        }
        _ = try Docker.remove(data.spare[0])
    }
}
