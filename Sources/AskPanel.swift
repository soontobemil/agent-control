import SwiftUI

struct AskPanel: View {
    let snapshot: AskSnapshot
    @Environment(\.dismiss) private var dismiss
    @AppStorage("askUseOllama") private var useOllama = false
    @AppStorage("askModel") private var model = ""
    @State private var models: [String] = []
    @State private var refresh = UUID()
    @State private var loading = false
    @State private var modelError: String?
    @State private var showInput = false
    @State private var includeTitle = false
    @State private var question = ""
    @State private var result = ""
    @State private var error: String?
    @State private var job: Task<Void, Never>?

    private var suggested: String {
        snapshot.wholeMac
            ? bilingual("What’s using the most CPU and memory?", "CPU와 메모리를 가장 많이 사용하는 항목은 무엇인가요?")
            : bilingual("What is this and what is it doing?", "이 항목은 무엇이고 어떤 일을 하나요?")
    }
    private var input: AskPrompt {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        return snapshot.prompt(text.isEmpty ? suggested : text, includeTitle: includeTitle)
    }
    private var unavailable: String? { useOllama ? modelError : AppleAsk.unavailable }
    private var busy: Bool { job != nil }
    private var modelReady: Bool { !useOllama || (!loading && models.contains(model)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "text.bubble").font(.title).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot.title).font(.title3.bold()).lineLimit(1).truncationMode(.middle)
                    Text(
                        "CPU \(snapshot.cpu)   ·   \(ui("Memory")) \(snapshot.memory)   ·   \(snapshot.stamp.formatted(date: .omitted, time: .standard))"
                    )
                    .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Button(bilingual("Model input", "모델 입력")) { showInput = true }
                    .popover(isPresented: $showInput, arrowEdge: .bottom) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(bilingual("Instructions", "지침")).bold()
                                Text(verbatim: input.instructions)
                                Divider()
                                Text(bilingual("Snapshot and question", "사용량과 질문")).bold()
                                Text(verbatim: input.input)
                            }.textSelection(.enabled).padding().frame(
                                maxWidth: .infinity, alignment: .leading)
                        }.frame(width: 420, height: 340)
                    }
            }
            if !snapshot.highlights.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(snapshot.highlights, id: \.self) { line in
                        Text(verbatim: line).lineLimit(1).truncationMode(.middle).help(line)
                    }
                }.font(.callout).monospacedDigit()
            }
            Divider()
            HStack {
                Picker(bilingual("Model", "모델"), selection: $useOllama) {
                    Text(bilingual("Apple · On device", "Apple · 온디바이스")).tag(false)
                    Text("Ollama").tag(true)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
                if useOllama {
                    if !models.isEmpty {
                        Picker(bilingual("Local model", "로컬 모델"), selection: $model) {
                            ForEach(models, id: \.self) { name in Text(verbatim: name).tag(name) }
                        }.labelsHidden()
                    }
                    Spacer(minLength: 0)
                    if loading {
                        ProgressView().controlSize(.small)
                    } else {
                        Button {
                            clear()
                            refresh = UUID()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help(bilingual("Reload local models", "로컬 모델 새로고침"))
                        .accessibilityLabel(bilingual("Reload local models", "로컬 모델 새로고침"))
                    }
                }
            }.disabled(busy)
            if snapshot.optionalTitle != nil {
                Toggle(bilingual("Include the display name", "표시 이름 포함"), isOn: $includeTitle)
                    .disabled(busy)
            }
            VStack(alignment: .leading, spacing: 8) {
                TextField(suggested, text: $question, axis: .vertical)
                    .textFieldStyle(.roundedBorder).lineLimit(1...3)
                    .onChange(of: question) { _, new in
                        if new.count > 400 { question = String(new.prefix(400)) }
                        clear()
                    }
                HStack {
                    preset(bilingual("Overview", "요약"), suggested)
                    preset(
                        bilingual("CPU", "CPU"),
                        snapshot.wholeMac
                            ? bilingual(
                                "Why can Mac CPU be higher than Active projects?",
                                "활성 프로젝트보다 Mac 전체 CPU가 높은 이유는 뭔가요?")
                            : bilingual(
                                "How should I interpret this CPU reading?",
                                "이 항목의 CPU 사용량을 어떻게 해석하면 되나요?"))
                    preset(
                        ui("Memory"),
                        bilingual("What do the memory figures and pressure mean?", "메모리 수치와 압력은 어떤 의미인가요?"))
                    preset(
                        bilingual("Next check", "확인 방법"),
                        bilingual("What should I check next, and why?", "다음으로 무엇을 왜 확인하면 좋을까요?"))
                }.controlSize(.small)
            }.disabled(busy)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if busy {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text(bilingual("Reading the snapshot…", "사용량을 살펴보는 중…"))
                        }
                    } else if let note = error ?? unavailable {
                        Label(note, systemImage: "exclamationmark.circle").foregroundStyle(.secondary)
                    } else if !result.isEmpty {
                        Text(verbatim: result).textSelection(.enabled).lineSpacing(3)
                        Text(
                            bilingual(
                                "AI can make mistakes. Check the measured values above.",
                                "AI가 틀릴 수 있습니다. 위 측정값도 확인하세요.")
                        ).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text(bilingual("Ask about this snapshot", "현재 사용량에 질문하기")).fontWeight(.semibold)
                        Text(
                            useOllama
                                ? bilingual(
                                    "Your question and snapshot go to local Ollama on 127.0.0.1. Use a server you trust.",
                                    "질문과 사용량을 127.0.0.1의 Ollama로 보냅니다. 신뢰하는 로컬 서버를 사용하세요.")
                                : bilingual(
                                    "Apple’s model runs on this Mac. You can review the exact question and measurements in Model input.",
                                    "Apple 모델은 이 Mac에서 실행됩니다. 모델 입력에서 질문과 측정값을 미리 볼 수 있어요.")
                        )
                        .foregroundStyle(.secondary)
                        Text(
                            bilingual(
                                "No chat history, commands or file paths are collected for Ask.",
                                "질문을 위해 대화 기록, 명령어, 파일 경로를 수집하지 않습니다.")
                        )
                        .font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                if !result.isEmpty {
                    Button(bilingual("Copy answer", "답변 복사")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(result, forType: .string)
                    }
                }
                Spacer()
                Button(ui("Close")) {
                    stop()
                    dismiss()
                }.keyboardShortcut(.cancelAction)
                if busy {
                    Button(ui("Cancel")) { stop() }
                } else {
                    Button(bilingual("Ask", "질문하기")) { submit() }.keyboardShortcut(.defaultAction)
                        .disabled(!modelReady || unavailable != nil)
                }
            }
        }
        .padding(20).frame(width: 548, height: 466)
        .onDisappear { stop() }
        .onChange(of: useOllama) { _, _ in
            clear()
            models = []
            modelError = nil
            refresh = UUID()
        }
        .onChange(of: model) { _, _ in clear() }
        .onChange(of: includeTitle) { _, _ in clear() }
        .task(id: refresh) {
            guard useOllama else { return }
            loading = true
            modelError = nil
            do {
                let names = try await Ollama.models()
                try Task.checkCancellation()
                models = names
                if !models.contains(model) { model = models.first ?? "" }
                if names.isEmpty {
                    modelError = bilingual(
                        "Install a local chat model in Ollama, then refresh. For example, run ollama pull qwen3:4b in Terminal.",
                        "Ollama에 로컬 채팅 모델을 설치한 후 새로고침하세요. 예를 들어 터미널에서 ollama pull qwen3:4b를 실행하세요.")
                }
            } catch {
                guard !Task.isCancelled else { return }
                models = []
                modelError = bilingual(
                    "Start Ollama on 127.0.0.1:11434 and refresh, or choose Apple. No model will be downloaded automatically.",
                    "127.0.0.1:11434에서 Ollama를 실행하고 새로고침하거나 Apple을 선택하세요. 모델은 자동으로 다운로드되지 않습니다.")
            }
            loading = false
        }
    }

    private func preset(_ name: String, _ prompt: String) -> some View {
        Button(name) { question = prompt }
    }
    private func clear() {
        result = ""
        error = nil
    }
    private func stop() {
        job?.cancel()
        job = nil
    }

    private func submit() {
        guard !busy && modelReady && unavailable == nil else { return }
        clear()
        let prompt = input
        let local = useOllama
        let name = model
        job = Task { @MainActor in
            defer { if !Task.isCancelled { job = nil } }
            do {
                let answer = try await (local ? Ollama.answer(prompt, model: name) : AppleAsk.answer(prompt))
                try Task.checkCancellation()
                result = answer.trimmingCharacters(in: .whitespacesAndNewlines)
                if result.isEmpty {
                    throw LocalError(
                        bilingual("No answer. Try a shorter question.", "응답이 없습니다. 더 짧게 질문해 보세요."))
                }
            } catch {
                guard !Task.isCancelled else { return }
                self.error =
                    (error as? LocalError)?.note
                    ?? (local
                        ? bilingual(
                            "Ollama didn’t respond. Check the server and retry.", "Ollama 서버를 확인한 후 다시 시도하세요."
                        )
                        : bilingual(
                            "Apple couldn’t answer. Try rephrasing or choose Ollama.",
                            "Apple이 답변하지 못했습니다. 질문을 바꾸거나 Ollama를 선택하세요."))
            }
        }
    }
}
