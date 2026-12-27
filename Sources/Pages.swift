import SwiftUI

struct DockerPage: View {
    @ObservedObject var store: Store
    private func matches(_ text: String) -> Bool {
        store.query.isEmpty || text.localizedCaseInsensitiveContains(store.query)
    }
    var body: some View {
        let d = store.dock
        VStack(spacing: 0) {
            HStack {
                Picker(ui("Show"), selection: $store.options.dockerCategory) {
                    Text("PostgreSQL (\(d.databases.count))").tag(0)
                    Text(bilingual("Containers (\(d.services.count))", "컨테이너 (\(d.services.count))")).tag(1)
                    Text(bilingual("Unused Images (\(d.spare.count))", "미사용 이미지 (\(d.spare.count))")).tag(2)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                Spacer()
                if store.dockerBusy {
                    ProgressView().controlSize(.small)
                } else if d.stamp != .distantPast {
                    Text(ui(d.message)).font(.callout).foregroundStyle(.secondary)
                }
            }.padding(.horizontal, 16).padding(.vertical, 10)
            if d.stamp == .distantPast {
                ContentUnavailableView(ui(d.message), systemImage: "shippingbox")
            } else if store.options.dockerCategory == 2 {
                images
            } else {
                services
            }
        }
    }
    var services: some View {
        let list = (store.options.dockerCategory == 0 ? store.dock.databases : store.dock.services).filter {
            matches("\($0.name) \($0.image) \($0.port)")
        }
        return VStack(spacing: 0) {
            Table(list, selection: $store.options.dockerContainer) {
                TableColumn(ui("Name"), value: \.name).width(min: 130, ideal: 215)
                TableColumn(ui("Image"), value: \.image).width(min: 80, ideal: 146)
                TableColumn(ui("Port")) { s in Text(s.port.isEmpty ? "—" : s.port) }.width(64)
                TableColumn(ui("State")) { s in Text(s.paused ? ui("Paused") : ui("Running")) }.width(78)
                TableColumn(ui("Created"), value: \.age).width(min: 85, ideal: 120)
                TableColumn(ui("Auto-remove")) { s in Text(s.autoRemove ? ui("Yes") : ui("No")) }.width(95)
                TableColumn(ui("Clients")) { s in
                    if !s.paused, let (n, stamp) = store.databaseChecks[s.id],
                        Date().timeIntervalSince(stamp) < 60
                    {
                        Text("\(n)")
                    } else {
                        Text("—").foregroundStyle(.secondary)
                    }
                }.width(60)
            }.tableStyle(.inset(alternatesRowBackgrounds: true))
                .overlay {
                    if list.isEmpty {
                        ContentUnavailableView(ui("No Matching Containers"), systemImage: "shippingbox")
                    }
                }
            Divider()
            HStack {
                if let selected = list.first(where: { $0.id == store.options.dockerContainer }) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(selected.name).fontWeight(.medium).lineLimit(1)
                        Text(
                            selected.autoRemove
                                ? ui("Docker removes this container when it stops.")
                                : ui("Created ") + selected.age
                        ).font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if selected.postgres {
                        if !selected.paused {
                            Button(ui("Check Clients")) { store.checkClients(selected) }.disabled(
                                store.dockerBusy)
                        }
                        Button(selected.paused ? ui("Resume…") : ui("Pause…")) {
                            store.confirm = .container(selected)
                        }
                        .disabled(store.dockerBusy)
                    }
                } else {
                    Text(ui("Select a PostgreSQL container to check clients or pause it.")).foregroundStyle(
                        .secondary)
                    Spacer()
                }
            }.padding(14)
        }
    }
    var images: some View {
        let list = store.dock.spare.filter { matches("\($0.name) \($0.id)") }
        let image = list.first { $0.id == store.options.dockerImage }
        return VStack(spacing: 0) {
            Table(list, selection: $store.options.dockerImage) {
                TableColumn(ui("Image")) { item in
                    Text(item.name == "<none>:<none>" ? ui("Untagged") : item.name)
                }
                TableColumn(ui("Image ID")) { item in Text(String(item.id.prefix(23))).monospaced() }
                TableColumn(ui("Size"), value: \.size).width(106)
            }.tableStyle(.inset(alternatesRowBackgrounds: true))
                .overlay {
                    if list.isEmpty {
                        ContentUnavailableView(ui("No Unused Images"), systemImage: "shippingbox")
                    }
                }
            Divider()
            HStack {
                Text(
                    ui("Excludes images used by stopped containers. Shared layers can reduce space recovered.")
                )
                .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(ui("Remove Image…"), role: .destructive) {
                    if let image { store.confirm = .erase(image) }
                }
                .disabled(image == nil || store.dockerBusy)
            }.padding(14)
        }
    }
}

struct JobPage: View {
    @ObservedObject var store: Store
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker(ui("Concurrent jobs"), selection: $store.limit) {
                    ForEach(1...4, id: \.self) { n in Text("\(n)").tag(n) }
                }.pickerStyle(.segmented).frame(width: 236)
                Spacer()
                Button(ui("Add Test…")) { store.choose("test") }
                Button(ui("Add Build…")) { store.choose("build") }
            }.padding(16)
            Toggle(ui("Wait while workers are busy or memory pressure is critical"), isOn: $store.hold)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 10)
            if let reason = store.queueHold { Text(reason).foregroundStyle(.secondary).padding(.bottom, 8) }
            VSplitView {
                Table(store.jobs) {
                    TableColumn(ui("Project")) { j in Text(j.path.lastPathComponent).help(j.path.path) }
                    TableColumn(ui("Command")) { j in Text("npm run " + j.script).monospaced() }
                    TableColumn(ui("Status")) { j in Text(ui(j.status)) }
                    TableColumn("") { j in
                        if j.running || j.status == "Queued" {
                            Button(ui("Cancel…")) { store.confirm = .cancel(j) }.controlSize(.small)
                        }
                    }.width(96)
                }.tableStyle(.inset(alternatesRowBackgrounds: true))
                    .overlay {
                        if store.jobs.isEmpty {
                            ContentUnavailableView(
                                ui("No Queued Jobs"), systemImage: "tray",
                                description: Text(ui("Add a build or test from a trusted npm project.")))
                        }
                    }.frame(minHeight: 170)
                VStack(alignment: .leading, spacing: 0) {
                    Text(ui("Build and Test Workers")).font(.headline).padding(12)
                    Table(store.sample.heavy) {
                        TableColumn(ui("Worker"), value: \.label)
                        TableColumn(ui("Project"), value: \.project)
                        TableColumn("PID") { w in Text(String(w.pid)) }.width(70)
                        TableColumn("CPU") { w in CPUCell(raw: w.cpu) }.width(80)
                        TableColumn(ui("Memory")) { w in Text(sizeText(w.ram)) }.width(90)
                    }.tableStyle(.inset(alternatesRowBackgrounds: true))
                        .overlay {
                            if store.sample.heavy.isEmpty {
                                Text(ui("No workers detected")).foregroundStyle(.secondary)
                            }
                        }
                }.frame(minHeight: 130)
            }
            Divider()
            Text(ui("The limit applies to jobs added here. Other builds and tests keep running.")).font(
                .callout
            )
            .foregroundStyle(.secondary).padding(10)
        }
    }
}
struct Preferences: View {
    @ObservedObject var store: Store
    var body: some View {
        Form {
            Section {
                Picker(ui("Language"), selection: $store.language) {
                    Text("한국어").tag(Language.ko)
                    Text("English").tag(Language.en)
                }.pickerStyle(.segmented).fixedSize()
            }
            Section(ui("Monitoring")) {
                Stepper(
                    bilingual("Content zoom \(store.zoom)%", "화면 배율 \(store.zoom)%"), value: $store.zoom,
                    in: 80...150, step: 10)
                Picker(ui("Refresh interval"), selection: $store.interval) {
                    ForEach([4, 8, 15, 30], id: \.self) { n in Text(bilingual("\(n) seconds", "\(n)초")).tag(n) }
                }
                Toggle(
                    ui("Notify when a session finishes or needs input"),
                    isOn: Binding(get: { store.alerts }, set: { store.notifications($0) }))
                Text(
                    ui(
                        "Notification previews may include session names. Background refresh runs every 10 seconds or slower."
                    )
                ).foregroundStyle(.secondary).font(.callout)
            }
            Section(ui("Session Activity")) {
                LabeledContent(
                    ui("Codex conversations"),
                    value: String(store.sample.conversations.filter { $0.provider == "Codex" }.count))
                LabeledContent(
                    ui("Claude Code sessions"),
                    value: String(store.sample.conversations.filter { $0.provider == "Claude" }.count))
                Text(
                    ui(
                        "Activity comes from local events and may lag. Process totals include only matched workers. CPU shows the share of the whole Mac first. The raw value counts 100% per logical core."
                    )
                ).foregroundStyle(.secondary)
                Text(
                    ui(
                        "Project and Aside assignments are saved locally. Internal reviews and archived conversations are hidden."
                    )
                ).foregroundStyle(.secondary)
            }
            Section(ui("Preview Rules")) {
                LabeledContent(ui("Scheduled restarts"), value: String(store.scheduled.count))
                LabeledContent(ui("Auto-stop rules"), value: String(store.rules.count))
                Text(ui("Rules apply only to individual previews and expire on quit.")).foregroundStyle(
                    .secondary)
            }
            Section {
                LabeledContent(
                    "Agent Control",
                    value: ui("Version ")
                        + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                            ?? "1.4"))
            }
        }.formStyle(.grouped)
    }
}
