import Foundation

@main struct AskTests {
    static func main() async throws {
        let cores = Double(CPUUsage.logicalCPUs)
        let gb: UInt64 = 1 << 30
        func worker(_ pid: Int32, _ name: String, _ share: Double, _ ram: UInt64) -> Worker {
            Worker(
                pid: pid, parent: 1, kind: 0, born: 99, ram: ram * gb, ticks: 0, port: 0, clients: 0,
                owner: "private-session-id", name: name, cwd: "/secret/path", cpu: share * cores)
        }
        let agent = worker(11, "node", 5, 1)
        let browser = worker(12, "Safari", 55, 3)
        let system = worker(13, "WindowServer", 20, 5)
        let session = Session(
            id: "private-session-id", title: "private-title", cwd: "/secret/path",
            phase: .working,
            events: [
                Event(label: "private-event", when: 0, icon: ""),
                Event(label: "Ran command", when: 0, icon: "terminal"),
            ], workers: [agent])
        var sample = Sample(
            stamp: Date(), cpu: 80, total: 16 * gb, used: 12 * gb, pressure: 1,
            systemWorkers: [system], all: [agent, browser], sessions: [session])
        let tree = UsageTree(sample)
        let snap = AskSnapshot(sample: sample, ready: true, groups: tree.groups)
        let store = Store()
        store.sample = sample
        store.cpu = [80]
        store.askAbout(session)
        let selection = store.ask!
        let prompt = snap.prompt(
            bilingual(
                "Why is Mac CPU higher than active projects?",
                "왜 Mac CPU가 활성 프로젝트보다 높은가요?"), includeTitle: false)
        sample.cpu = 12
        precondition(snap.cpu == "80.0%" && selection.cpu == "5.0%")
        precondition(snap.facts.contains { $0.contains(UsageGroup.browsers.title + " 55.0%") })
        precondition(snap.facts.contains { $0.contains("macOS 5.0 GB") })
        for input in [prompt.input, selection.prompt("Test", includeTitle: false).input] {
            precondition(!input.contains("/secret") && !input.contains("private-"))
        }
        precondition(selection.facts[0].contains(ui("Ran command")))
        let titled = selection.prompt("Test", includeTitle: true).input
        precondition(titled.contains("private-title") && !titled.contains("private-event"))
        let cold = AskSnapshot(sample: sample, ready: false, node: UsageNode(agent))
        precondition(cold.cpu == "—")
        let empty = Session(id: "test", title: "No workers", cwd: "")
        store.askAbout(empty)
        precondition(store.ask!.cpu == "—" && store.ask!.memory == "—")
        let project = tree.groups.first { $0.id == "active" }!.children[0]
        store.askAbout(project)
        precondition(!store.ask!.prompt("Test", includeTitle: false).input.contains("path"))
        let process = AskSnapshot(sample: sample, ready: true, node: UsageNode(system))
        precondition(process.prompt("Test", includeTitle: false).input.contains("WindowServer"))
        print("Snapshot, rankings, unavailable measurements and title controls passed")
        if CommandLine.arguments.contains("--apple") {
            for request in [
                prompt,
                process.prompt(bilingual("What is this process?", "이 프로세스는 무엇인가요?"), includeTitle: false),
            ] {
                let text = try await AppleAsk.answer(request)
                precondition(!text.isEmpty)
                print(text)
            }
        }
        if CommandLine.arguments.contains("--fixture") {
            let names = try await Ollama.models()
            precondition(names == ["alias", "chat", "embeddings", "redirect", "unverified"])
            for name in ["alias", "cloud:latest", "embeddings", "redirect", "unverified"] {
                do {
                    _ = try await Ollama.answer(prompt, model: name)
                    preconditionFailure("unexpected response for " + name)
                } catch is LocalError {}
            }
            let text = try await Ollama.answer(prompt, model: "chat")
            precondition(text == "local success")
            print("Ollama discovery, remote aliases, redirect refusal and local chat passed")
        }
    }
}
