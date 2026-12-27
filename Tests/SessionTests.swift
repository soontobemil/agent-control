import Foundation

@main struct SessionTests {
    static func main() {
        let id1 = UUID().uuidString
        let id2 = UUID().uuidString
        let local = "local_" + UUID().uuidString
        let first = Session(id: id1, title: "Project", cwd: "/tmp")
        let other = Session(id: id2, title: "Project", cwd: "/tmp", provider: "Claude", desktopID: local)
        let items = Sampler.distinct([first, other, first])
        precondition(items.count == 2 && items[0].displayName != items[1].displayName)
        precondition(items[0].route?.absoluteString == "codex://threads/" + id1)
        precondition(items[1].route?.absoluteString == "claude://claude.ai/code/" + local)
        var bad = other
        bad.desktopID = "local_../new?query=value"
        precondition(bad.route == nil)
        let s = Sampler().sample()
        print(
            "Rows", s.sessions.count, "conversations", s.conversations.count, "children",
            s.sessions.filter { $0.isChild }.count)
        for provider in ["Codex", "Claude"] {
            let rows = s.conversations.filter { $0.provider == provider }
            print(
                provider, rows.count, "distinct", Set(rows.map { $0.id }).count, "desktop links",
                rows.filter { $0.route != nil }.count,
                "distinct labels", Set(rows.map { $0.displayName }).count)
            precondition(Set(rows.map { $0.id }).count == rows.count)
        }
        print("Internal review rows", s.sessions.filter { $0.title == "Guardian review" }.count)
        print("PASS exact routes and separate same-title sessions")
    }
}
