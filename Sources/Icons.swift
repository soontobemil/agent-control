import AppKit
import SwiftUI

// Use installed art at runtime so a provider can update its own logo.
enum Marks {
    private static func app(_ name: String) -> NSImage? {
        for base in ["/Applications", home.appendingPathComponent("Applications").path] {
            let path = base + "/" + name + ".app"
            if FileManager.default.fileExists(atPath: path) {
                return NSWorkspace.shared.icon(forFile: path)
            }
        }
        return nil
    }
    static let codex: NSImage? = {
        // The combined ChatGPT client includes a separate Codex icon.
        let base = "/Applications/ChatGPT.app/Contents/Resources/"
        return NSImage(contentsOfFile: base + "icon-codex-dark-color.png")
            ?? NSImage(contentsOfFile: base + "icon-codex-light.png") ?? app("Codex")
    }()
    static let claude = app("Claude")
    static let pickle = app("Pickle")
    static let docker = app("Docker")
    static let aside = app("Aside")

    static let menu = NSImage(systemSymbolName: "rectangle.stack", accessibilityDescription: "Agent Control")!
}

struct SessionIcon: View {
    let session: Session
    var edge: CGFloat = 38

    var body: some View {
        let claude = session.provider == "Claude"
        Group {
            if let logo = claude ? Marks.claude : Marks.codex {
                Image(nsImage: logo).renderingMode(.original).resizable().interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: claude ? "sun.max.fill" : "terminal.fill")
                    .font(.system(size: edge * 0.48, weight: .medium))
                    .foregroundStyle(claude ? Color.orange : Color.blue)
                    .frame(width: edge * 0.88, height: edge * 0.88)
                    .background(
                        (claude ? Color.orange : Color.blue).opacity(0.13),
                        in: RoundedRectangle(cornerRadius: edge * 0.23))
            }
        }
        .frame(width: edge, height: edge)
        .overlay(alignment: .bottomTrailing) {
            if session.isChild && edge >= 25 {
                Image(systemName: "arrow.triangle.branch")
                    .font(.system(size: edge * 0.23, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: edge * 0.43, height: edge * 0.43)
                    .background(Color.accentColor, in: Circle())
                    .overlay(Circle().stroke(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
            }
        }
        .accessibilityLabel(session.provider + (session.isChild ? bilingual(" subagent", " 하위 에이전트") : ""))
        .help(session.provider + (session.isChild ? bilingual(" · Subagent", " · 하위 에이전트") : ""))
    }
}

struct DockerIcon: View {
    var edge: CGFloat = 24
    var body: some View {
        Group {
            if let icon = Marks.docker {
                Image(nsImage: icon).renderingMode(.original).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: "shippingbox").foregroundStyle(Color.blue)
            }
        }.frame(width: edge, height: edge).accessibilityHidden(true)
    }
}
