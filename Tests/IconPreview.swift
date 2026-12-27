import AppKit
import SwiftUI

// Small visual regression fixture with no user sessions or project names.
private struct IconSample: View {
    let codex = Session(id: "1", title: "Codex", cwd: "")
    let claude = Session(id: "2", title: "Claude", cwd: "", provider: "Claude")
    let child = Session(id: "3", title: "Subagent", cwd: "", parent: "1")
    var body: some View {
        HStack(spacing: 16) {
            VStack(spacing: 4) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 86, height: 86)
                Text("Agent Control").font(.headline)
            }.frame(width: 108)
            Divider().frame(height: 80)
            HStack(spacing: 10) {
                ForEach([codex, claude, child]) { session in
                    VStack(spacing: 9) {
                        SessionIcon(session: session, edge: 44)
                        Text(session.title).font(.callout).foregroundStyle(.secondary)
                    }.frame(width: 65)
                }
                VStack(spacing: 9) {
                    DockerIcon(edge: 44)
                    Text("Docker").font(.callout).foregroundStyle(.secondary)
                }.frame(width: 65)
                VStack(spacing: 9) {
                    HStack(spacing: 4) {
                        Image(nsImage: Marks.menu).renderingMode(.template).foregroundStyle(.white)
                        Text("3").font(.system(size: 13))
                    }.frame(height: 44)
                    Text("Menu bar").font(.callout).foregroundStyle(.secondary)
                }.frame(width: 65)
            }
        }.frame(width: 548, height: 144).background(Color(nsColor: .windowBackgroundColor))
            .preferredColorScheme(.dark)
    }
}

@main struct IconPreview {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.applicationIconImage = NSImage(contentsOfFile: ".build/AppIcon.iconset/icon_128x128@2x.png")
        let rect = NSRect(x: 0, y: 0, width: 548, height: 144)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        let view = NSHostingView(rootView: IconSample())
        window.contentView = view
        view.frame = rect
        window.orderBack(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        view.layoutSubtreeIfNeeded()
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let file = URL(fileURLWithPath: CommandLine.arguments[1])
        try bitmap.representation(using: .png, properties: [:])!.write(to: file)
        window.orderOut(nil)
        print("Codex", Marks.codex != nil, "Claude", Marks.claude != nil, "Docker", Marks.docker != nil)
    }
}
