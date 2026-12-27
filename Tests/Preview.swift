import AppKit
import SwiftUI

// Render the production Projects view with synthetic data. Do not start monitoring.
@main struct Preview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .darkAqua)
        let store = Store()
        store.tree = !CommandLine.arguments.contains("--table")
        let now = Date()
        let mb: UInt64 = 1_048_576
        var state = Sample(stamp: now, cpu: 38, total: 32768 * mb, used: 17200 * mb, pressure: 1)
        func add(
            _ project: String, _ id: String, _ title: String, _ provider: String, _ phase: Phase,
            _ activity: String, _ cpu: Double, _ ram: UInt64, _ age: Double, parent: String = "",
            port: Int32 = 0
        ) {
            let folder = "/demo/" + project
            let worker = Worker(
                pid: Int32(state.sessions.count + 10), parent: 0, kind: port == 0 ? 0 : 1,
                born: 0, ram: ram * mb, ticks: 0, port: port, clients: 0, owner: id,
                name: "node", cwd: folder, cpu: cpu)
            let event = Event(label: activity, when: now.timeIntervalSince1970 - age, icon: "bolt")
            let session = Session(
                id: id, title: title, cwd: folder, provider: provider, parent: parent,
                phase: phase, events: [event], workers: [worker], updated: event.when,
                sourceProject: ProjectRef(id: folder, name: project))
            state.sessions.append(session)
            state.all.append(worker)
        }
        add(
            "Riverbank", "checkout", "Build checkout page", "Codex", .ready, "Finished task", 1.7, 8294,
            1080, port: 3000)
        add(
            "Riverbank", "a11y", "Check keyboard navigation", "Codex", .working, "Running command", 14.8, 347,
            9, parent: "checkout")
        add(
            "Riverbank", "unit", "Test the order summary", "Codex", .ready, "Finished task", 0, 62, 152,
            parent: "checkout")
        add(
            "Riverbank", "copy", "Review the confirmation email", "Claude", .attention, "Requested input",
            0.2,
            118, 75)
        add(
            "Forest Notes", "sync", "Resolve offline sync conflicts", "Claude", .working, "Edited files",
            12.6,
            480, 22)
        add(
            "Forest Notes", "index", "Rebuild the search index", "Codex", .working, "Running command", 120.1,
            970, 15)
        for (index, mbUsed) in [
            300, 420, 398, 832, 1732, 2198, 2340, 2100, 3128, 4087, 4270, 5213, 5100, 5721, 6010, 7199, 7400,
            7610, 8070, 8122, 8294,
        ].enumerated() {
            var frame = state
            frame.stamp = now.addingTimeInterval(Double(index - 20) * 90)
            frame.sessions[0].workers = [
                Worker(
                    pid: 10, parent: 0, kind: 1, born: 0, ram: UInt64(mbUsed) * mb,
                    ticks: 0, port: 3000, clients: 0, owner: "checkout", name: "node", cwd: "/demo/Riverbank")
            ]
            store.sessionMemory.record(frame)
        }
        store.sample = state
        store.selection = "checkout"
        store.setExpanded("checkout", true)
        store.options.projectFilter.sort = .memory
        store.cpu = [20, 24, 21, 30, 23, 51, 52, 27, 29, 38]
        store.concurrency = [1, 1, 2, 3, 2, 3, 3, 4, 4, 4]
        store.memory = [44, 45, 42, 43, 48, 50, 52, 51, 54, 52]
        let rect = NSRect(x: 0, y: 0, width: 1010, height: 600)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.colorSpace = .sRGB
        let view = NSHostingView(
            rootView: SessionTable(store: store).background(Color(nsColor: .windowBackgroundColor))
                .preferredColorScheme(.dark))
        window.contentView = view
        view.frame = rect
        window.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        window.orderOut(nil)
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        // Export in standard sRGB rather than embedding the screen’s display profile.
        guard let output = bitmap.converting(to: .sRGB, renderingIntent: .default),
            let png = output.representation(using: .png, properties: [:])
        else { throw LocalError("Unable to render sRGB preview.") }
        try png.write(to: file)
    }
}
