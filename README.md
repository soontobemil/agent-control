# Agent Control

A native macOS dashboard for Codex and Claude Code. See which project each agent is working on, which sessions need your input, and what’s still using memory after a task finishes.

[Quick start](#quick-start) · [User guide](Docs/Guide.md) · [한국어](#한국어) · [MIT license](LICENSE)

![Projects view showing example Codex and Claude Code sessions, subagents, a Next.js preview and their CPU and memory use](Docs/Projects.png)

*The Projects view with fictional sessions and sample resource readings.*

## Quick start

Use macOS 14 or later with Xcode and its command line tools installed. Agent Control builds from Swift, SwiftUI and C with system frameworks and SQLite.

```sh
git clone https://github.com/soontobemil/agent-control.git
cd agent-control
./build.sh
open ".build/Agent Control.app"
```

The build creates an ad hoc signed app for local use. You can copy it to your Applications folder. No dependency download is needed for the app build.

## Find a session

- **Projects** groups conversations, subagents, local Next.js preview servers and linked Aside tabs. Click a session to open it in its original app. Click **ⓘ** to inspect it locally.
- **Active**, **CPU** and **Memory** combine with **Match Any** or **Match All**. Choose **Most memory** to find completed tasks with processes still running.
- **Previews** shows local Next.js servers, their ports and observed client counts. Click the owner to return to its project. Use **⌘[** and **⌘]** to go back and forward.
- **Settings → Language** switches between English and 한국어. Use **⌘+**, **⌘−** and **⌘0** to adjust the dashboard.

Codex and Claude Code integrations read local session data. Available sessions and deep links depend on your installed clients. The optional tools support Docker Desktop, npm build and test queues, Aside Browser, and app-level process monitoring for Pickle. Provider icons come from installed apps at runtime.

## What changes on your Mac

Monitoring reads local metadata, recent activity, process information and resource counters. Session activity is inferred and can lag. Agent Control saves preferences and local assignments. It has no telemetry or hosted backend. See [Data and accuracy](Docs/Guide.md#data-and-accuracy) for the sampling limits.

**Deleting a Codex session permanently deletes the original and its linked subagents.** Claude Code deletion moves the local transcript and associated records to the Mac’s Trash. Synced copies may remain. Review the provider, ID and affected records before confirming. Deleting a session leaves servers and project files in place.

Server controls, Docker actions and queued npm scripts can affect running work. Use only trusted projects. Review [the confirmation and automation rules](Docs/Guide.md#what-needs-confirmation) before enabling them.

## Development

```sh
bash Tests/sessions.sh
bash Tests/docker.sh
```

These tests use generated records and a simulated Docker CLI. [Build and test](Docs/Guide.md#build-and-test) covers optional integration tests and the example screenshot.

Issues and pull requests are welcome. Include your macOS version, the steps to reproduce the problem and the expected behavior. Please use synthetic examples and remove private paths, session IDs, transcripts and credentials from reports.

## 한국어

Agent Control은 Codex와 Claude Code의 세션, 하위 에이전트, CPU와 메모리 사용량을 프로젝트별로 보여 주는 macOS 앱입니다. 위의 [빌드 명령](#quick-start)으로 실행한 뒤 **설정 → 언어**에서 한국어를 선택하세요.

**미리보기 서버**는 이 Mac에서 웹사이트를 확인하기 위해 실행한 Next.js 서버입니다. 세션이 끝나도 메모리를 사용할 수 있습니다. **프로젝트 → 메모리 높은 순**으로 정렬하면 해당 작업을 찾기 쉽습니다.

**Codex 원본을 삭제하면 연결된 하위 에이전트 기록도 영구 삭제됩니다.** Claude Code의 로컬 기록은 이 Mac의 휴지통으로 이동합니다. 세션을 삭제해도 서버는 계속 실행됩니다.

## License

[MIT](LICENSE). Agent Control is an independent project. Product names and logos belong to their respective owners.
