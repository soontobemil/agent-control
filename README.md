<img align="right" src="docs/agent-control.png" width="96" height="96" alt="">

# Agent Control — Codex and Claude Code session monitor for macOS

**Agent Control** is a free, open-source Mac menu bar app that groups OpenAI Codex and Anthropic Claude Code sessions by project. See which coding agents need input, trace CPU and memory use to matched processes, and find Next.js preview servers that keep running after a task ends.

[Website](https://soontobemil.github.io/agent-control/) · [Download for Mac](https://github.com/soontobemil/agent-control/releases/download/v1.11/Agent-Control-1.11-universal.dmg) · [Build from source](#build-from-source) · [User guide](docs/Guide.md) · [Data and privacy](https://soontobemil.github.io/agent-control/privacy/) · [한국어](https://soontobemil.github.io/agent-control/ko/)

![Two example projects in Agent Control. An expanded Codex session shows two subagents and a Next.js server on port 3000. A Claude Code session needs input.](docs/Projects.png)

*Example sessions. Riverbank’s 1.9 GB includes the preview process once, even though it appears under the checkout task.*

## Quick start

[Download Agent Control 1.11 for Mac](https://github.com/soontobemil/agent-control/releases/download/v1.11/Agent-Control-1.11-universal.dmg) · [SHA-256 checksum](https://github.com/soontobemil/agent-control/releases/download/v1.11/Agent-Control-1.11-universal.dmg.sha256) · [Release notes](https://github.com/soontobemil/agent-control/releases/tag/v1.11)

Open the disk image, drag **Agent Control** into **Applications**, and launch it from there. The universal build supports Apple silicon and Intel Macs on **macOS 14 Sonoma or later**. No Xcode required.

The download is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. Only proceed if you trust the source and have verified the file. [Apple’s first-open guidance](https://support.apple.com/en-us/102445)

## Build from source

Install Xcode and its command line tools, then run these commands in Terminal.

```sh
git clone https://github.com/soontobemil/agent-control.git
cd agent-control
./build.sh
open ".build/Agent Control.app"
```

The [build script](build.sh) creates an ad hoc signed app using Swift, SwiftUI, C and system SQLite. You can copy it into Applications. No package install or API key is required to build the monitor. To see sessions, run Codex or Claude Code locally with the same macOS user.

## What can I monitor?

| Question | Where to look |
| --- | --- |
| Which AI coding agents are working or waiting for me? | Open **Active** with **⇧⌘A** or select **Needs Input**. |
| Which project is using the most RAM? | In **Projects**, select **All** and sort by **Memory**. Select a session for its local memory history and use **Review server** to check a running Next.js process. |
| Which task started a development server? | In **Previews**, search by port or PID. Select a Next.js server and follow its owner link when available. |
| How do I get back to the exact conversation? | Select the session for local details, then choose **Open in Codex** or **Open in Claude** to open the exact conversation by ID. |
| Where are my subagents? | Expand a session in the project tree with **⌘2**. Switch to the sortable table with **⌘3**. |

CPU shows the share of your whole Mac first. The smaller raw reading counts 100% per logical core. On an 18-core Mac, 120.1% raw is 6.7% of total CPU capacity. The Projects filter uses the whole-Mac percentage.

**Where is the rest of my CPU or memory going?** Press **⌘6** for [System Usage](https://soontobemil.github.io/agent-control/monitoring/#system-usage). Expand projects, browsers, Docker, apps and macOS services down to individual PIDs. The tree counts each process once. A separate row shows the difference from the whole Mac.

[Walk through CPU, memory and port attribution](https://soontobemil.github.io/agent-control/monitoring/) · [Filter settings and thresholds](docs/Guide.md#filter-projects-by-activity-or-usage)

### Can I ask a local model what a process is doing?

Open **System Usage → Ask about this Mac**, click the speech bubble on a row, or ask from a project or session. Choose a suggested question or write your own in English or Korean. Agent Control shows a frozen snapshot and computes the CPU and memory leaders before calling the model.

Apple’s on-device model is the default on supported Macs with macOS 26 or later and Apple Intelligence ready. Optional Ollama support works with installed local text models. Review **Model input** before asking. Display names are opt-in and answers cannot take actions. [Setup and examples](https://soontobemil.github.io/agent-control/monitoring/#ask) · [What the model receives](https://soontobemil.github.io/agent-control/privacy/#ask)

### Supported integrations and limits

- **Codex** reads the local thread index and recent events, including parent and subagent relationships. **Claude Code** reads local session logs and links to Claude Desktop when matching metadata is available. Opening a conversation depends on the installed client and sign-in state.
- **Next.js** previews show listening ports and observed client counts. **Docker Desktop** supports PostgreSQL client checks, pause and resume, and reviewing unused images. The **npm** build queue limits jobs started through Agent Control.
- **Aside Browser** supports tab grouping with its local CLI. **Pickle** reports app and process activity only. Individual Pickle conversations are unavailable.

### Why is a finished agent still using memory?

A coding task can finish while a server it started stays alive. A session row shows usage by matched **local processes**. Cloud model compute, tokens and billing are outside these measurements. A dash means the app has no measurement. [See how process matching works](https://soontobemil.github.io/agent-control/monitoring/#attribution).

### What changes on my Mac?

Monitoring reads local session records and process metadata. The app saves preferences, names and assignments. It has no analytics or hosted backend. Local session records may contain private text. [Data access and sampling limits](https://soontobemil.github.io/agent-control/privacy/#sources)

**Deleting a Codex session permanently deletes the original and its linked subagents.** Claude Code deletion moves the local transcript and associated records to the Mac’s Trash. Synced copies may remain. Deleting a session leaves servers and project files in place.

Server controls, Docker actions and queued npm scripts can affect running work. Use only trusted projects. Review the [confirmation and automation rules](docs/Guide.md#what-needs-confirmation) before enabling them.

## Development

```sh
bash Tests/sessions.sh
bash Tests/ask.sh
bash Tests/docker.sh
python3 Tests/site.py
```

These tests use generated records, a simulated Docker CLI and local documentation files. The [build and test guide](docs/Guide.md#build-and-test) covers optional integration tests and the example screenshot.

Issues and pull requests are welcome. Include your macOS version, the steps to reproduce the problem and the expected behavior. Please use synthetic examples and remove private paths, session IDs, transcripts and credentials from reports.

## 한국어

**Agent Control은 Codex와 Claude Code 세션을 프로젝트별로 보여 주는 오픈소스 macOS 메뉴 막대 앱입니다.** CPU와 메모리 사용량, 하위 에이전트, 입력이 필요한 작업을 한 화면에서 확인하세요. 세션이 끝난 뒤에도 메모리를 사용하는 Next.js 서버는 **미리보기 서버**에서 찾을 수 있습니다.

**⌘6 → 이 Mac에 질문하기**에서 Apple 온디바이스 모델이나 로컬 Ollama에 CPU와 메모리 사용량을 물어보세요. 말풍선을 누르면 해당 항목만 살펴볼 수 있습니다.

[Mac용 다운로드](https://github.com/soontobemil/agent-control/releases/download/v1.11/Agent-Control-1.11-universal.dmg) · [한국어 설치 및 사용 안내](https://soontobemil.github.io/agent-control/ko/) · [세션 삭제 시 주의사항](https://soontobemil.github.io/agent-control/ko/#deletion)

## Reference

[Documentation index](https://soontobemil.github.io/agent-control/llms.txt) · [Session discovery and status](Sources/Sampler.swift) · [Process attribution](Sources/Host.c) · [Project totals](Sources/Hierarchy.swift) · [Deletion safeguards](Sources/SessionDeletion.swift)

## License

[MIT](LICENSE). Agent Control is an independent community project. Product names and logos belong to their respective owners.
