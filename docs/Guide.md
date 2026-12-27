# Agent Control user guide

A local menu bar utility for macOS 14 and later. Open **Agent Control** from your Applications folder. The number beside the terminal face in the menu bar shows how many sessions and subagents appear to be working. Click the face to open a recent session, show the main window or quit. Closing the dashboard keeps the menu bar monitor running.

[Download for Mac](https://github.com/soontobemil/agent-control/releases/download/v1.11/Agent-Control-1.11-universal.dmg) · [Installation](https://soontobemil.github.io/agent-control/#install) · [Trace CPU and memory](https://soontobemil.github.io/agent-control/monitoring/) · [Data and privacy](https://soontobemil.github.io/agent-control/privacy/) · [한국어](https://soontobemil.github.io/agent-control/ko/)

## 언어와 미리보기 서버

**설정 → 언어**에서 한국어와 English를 선택합니다. 처음 실행하면 Mac의 기본 언어에 따라 한국어 또는 영어가 선택됩니다. 선택한 언어는 다음 실행에도 유지됩니다. 프로젝트명, 세션 제목, 파일 경로는 그대로 표시합니다.

**미리보기 서버**는 웹사이트를 이 Mac에서 확인할 수 있도록 실행한 Next.js 서버입니다. 세션이 끝나도 서버는 메모리를 쓸 수 있습니다. 서버를 선택하고 **미리보기 열기**로 화면을 확인하거나 세션 이름을 눌러 연결된 작업을 찾으세요. 서버가 필요한 브라우저 탭이나 작업이 없는지 먼저 확인하세요.

**프로젝트**의 **전체**, **활성**, **입력 필요**로 세션을 필터링하고, **CPU** 또는 **메모리** 열을 클릭해 정렬하세요. 슬라이더 버튼에서 최소 사용량을 지정할 수 있습니다. 세션을 선택하면 최근 최대 30분간 수집한 메모리 기록이 표시됩니다. **서버 확인**에서 포트와 연결을 확인하세요. 원래 대화로 돌아가려면 **Codex에서 열기** 또는 **Claude에서 열기**를 선택하세요.

## Delete a session / 세션 삭제

**프로젝트**에서 세션을 우클릭하거나 세부 정보 창의 **…** 메뉴를 열고 **세션 삭제…**를 선택하세요. 원본 앱, 세션 이름, ID와 하위 기록 수를 확인하세요. Esc로 취소할 수 있습니다.

- **Codex**에서 **영구 삭제**를 선택하면 원본과 연결된 하위 에이전트 기록이 삭제됩니다. 복구할 수 없습니다. 하위 세션만 삭제할 때는 해당 하위 행에서 시작하세요.
- **Claude Code**에서 **휴지통으로 이동**을 선택하면 이 Mac의 대화 파일과 해당 세션 폴더, 확인된 데스크톱 기록을 휴지통으로 옮깁니다. 동기화된 복사본과 공유 기록은 남을 수 있습니다.
- 작업 중이거나 입력을 기다리는 것으로 감지된 세션은 삭제가 차단됩니다. 삭제해도 프로젝트 파일, 브라우저 탭과 실행 중인 서버는 유지됩니다.

Choose **Settings → Language → English** to switch languages. Right-click a session or open the inspector’s **…** menu and choose **Delete Session** to review its original provider, name and ID. The app checks again for changed records and detected active work when you confirm. The Codex CLI permanently deletes that session and its descendants, even those outside the recent list. Claude Code moves the local transcript, associated session directory and verified Desktop metadata to this Mac’s Trash. Shared history and synced copies can remain. Deletion leaves project files and running processes alone.

## Back and Forward

Use the **‹** and **›** toolbar buttons, **⌘[** and **⌘]**, or **Sessions → Back / Forward**. When you visit **Previews** from a session, Back restores your previous filters, search, expanded branches, layout and inspector. Forward returns to the selected preview. Visiting a different page after going back starts a new path. Agent Control keeps the last 50 visits in memory until quit.

In **Previews**, click the session name beside the folder icon to reveal its project and details inside Agent Control. The **↗** icon opens the original conversation in its provider app. Back and Forward stay within Agent Control. They never restart or stop servers. When a selected server disappears, select a current server before taking action.

## System Usage

Press **⌘6**, select **System Usage**, or use the gauge beside the CPU and memory graphs. **⌘[** returns to the previous view. The two top bars show total CPU usage and physical memory in use. Idle CPU and available RAM are shown separately. Compressed memory and swap are shown for context, so do not add them to RAM usage.

Expand a group to see its processes and PIDs. Open a project, then a session, to see the workers assigned to it. The arrow beside a session opens its details in Projects. Sessions with a matched process appear under Active or Inactive according to their activity, so one project can appear in both. Each process contributes to just one branch. A group already includes its children.

Click **CPU** or **Memory** to sort each level. Click again to reverse. Search by app, project, session, process name or PID. Search reveals matching branches while keeping the group totals for context. Pause freezes the current readings.

App memory uses process footprint. System services use resident memory. Shared, compressed or swapped pages can make the sum exceed the Mac total. **Unattributed** includes unmeasured activity such as kernel work and processes that start or stop between samples. **Measurement difference** is shown if a correction is negative. Click the information button for details. A dash means a counter is unavailable or needs another sample. CPU uses all logical cores first and the raw per-core value underneath. Memory percentages use installed RAM.

## Ask about CPU, memory or a session

Press **⌘6** and choose **Ask about this Mac**. Use a row’s speech bubble to focus on a process or group. In Projects, right-click a project or select a session and choose **Ask about this session**. Pick a shortcut or enter a question in English or Korean, then choose **Ask**. Try “Why is Mac CPU higher than Active projects?” or “What does WindowServer do?”

Each question uses the same readings from the time you opened the panel. Close and reopen it to take a new snapshot. Compare the explanation with the measured figures. A single sample cannot prove the cause of a spike or whether a job is safe to stop. Answers are plain text. Ask cannot run commands, stop processes or delete sessions.

- **Apple** uses the on-device model on compatible Apple silicon Macs with macOS 26 or later and Apple Intelligence ready. Source builds need a Swift SDK with Foundation Models to enable this option.
- **Ollama** is optional. Start [Ollama](https://ollama.com/) and install a local text model of your choice. For example, run `ollama pull qwen3:4b` once in Terminal. Select **Ollama**, refresh and choose the model. Agent Control uses `127.0.0.1:11434` and checks for local weights before sending the question. It never downloads models automatically. Use a trusted local server and check its logging settings.
- **Model input** shows the instructions, measurements, relevant group or process names, and your question. Project and session names are optional. Ask excludes transcript history, command arguments, environment variables and working directories. Review any text you type or opt into sharing. Agent Control remembers the provider and local model choice and keeps no Ask history.

**한국어** · **⌘6 → 이 Mac에 질문하기**를 선택하거나 각 행의 말풍선을 누르세요. 프로젝트를 우클릭하거나 세션 상세 화면에서도 질문할 수 있습니다. **모델 입력**에서 전달할 내용을 확인하세요. 표시 이름은 선택 사항입니다. 최신 수치가 필요하면 창을 닫았다가 다시 여세요.

## Filter Projects by activity or usage

Choose **All** to include finished tasks that still have running processes. **Active** shows working agents and sessions waiting for input. **Needs input** narrows that list to requests for a response or approval. Counts include matching subagents. The Pickle app has no individual sessions.

Select **CPU** or **Memory** to sort projects and their branches by combined usage. Click again to reverse the order. Unmeasured rows sort last. The tree starts with the highest memory usage first. For a stable activity and name order, choose **Default order** in the sliders menu.

The first CPU percentage is the share of the whole Mac. The smaller raw number counts 100% per logical core. For example, 120.1% raw means about 1.2 cores, or 6.7% of an 18-core Mac. Hover over CPU for the core count.

The sliders button opens optional minimum CPU and memory filters. The CPU minimum uses the displayed Mac percentage. **Match Any** accepts either resource threshold. **Match All** requires both. The selected activity filter always applies. A parent shown for context contributes no extra usage to a filtered total.

Select a session to see its local processes and memory trend. Each point represents a measured sample, grouped into ten-second intervals. Up to 30 minutes of history stays in memory while the session has a matched process. Pausing monitoring stops sampling. Quit clears the history. Choose **Review server** to check the port, folder and connections. Stopping a server and deleting a conversation are separate actions.

## Project tree

Open **Projects** with **⌘1**. Click a folder or its disclosure arrow to expand it. A row is one conversation or delegated task. The first line names the task. The second identifies the agent and flags running servers. Open **Recent Activity** in the detail pane for the latest events. Each session has a single place in the tree. Its subagents, preview servers and assigned Aside tabs appear below it. Active branches open automatically. Large groups collect inactive conversations without measured processes in **Other Sessions**. Use the toolbar arrows to collapse or expand all project folders.

- The **Active** sidebar shortcut is **⇧⌘A**. On a provider or subagent page, use **Active Only** to narrow the list.
- **⌘2** shows the project tree. **⌘3** opens the sortable session table.
- **⌘F** searches by title, project, provider or ID. **⌘+** and **⌘−** change the content size from 80% to 150%. **⌘0** restores 100%. The zoom animation follows Reduce Motion.
- **Move to Project** appears when you right-click a main session or Pickle. Choose **New Project…** or an existing destination. **Automatic** restores the original grouping. Changes stay in Agent Control. Files, Git worktrees and the provider’s own projects are unchanged.

**Task names** come from a local label, the delegated Codex task name, or the original session title. Right-click a row and choose **Edit Task Name…** to set a local label or reset it. The inspector **ⓘ** shows the original title or nickname, project, parent and working folder when available. Original names and local labels are both searchable. A label describes the task’s purpose. **Working** reflects recent activity, **Needs input** indicates a request, **Done** indicates a completion event and **Quiet** means recent activity could not be confirmed.

**Project grouping** uses a manual assignment first. A single saved Codex project name of four or more characters in a task title or directory can suggest a group. Ambiguous matches keep the original assignment. For Codex sessions the original assignment comes from the provider when available. The fallback is the enclosing Git repository, including linked worktrees, or the working directory. Sessions without a useful path go under **Unassigned**. Subagents inherit the parent’s placement. Two conversations with similar titles may belong to one actual project if the provider places both there.

## Agents and tabs

- Select a session to inspect it locally. **Open in Codex** or **Open in Claude** opens the original conversation by ID when available. Expand **Session details** for project assignment, parent and child navigation and metadata. Press **⌥⌘I** to toggle the inspector. Right-click for the session ID or an available link.
- Identity comes from provider IDs. Repeated titles get an ID suffix. Internal Guardian reviews and archived sessions are omitted. These filters never delete history. Codex uses its thread link. Claude Desktop uses the saved local session ID associated with each CLI UUID. For CLI-only logs the app tries [Claude’s Desktop resume command](https://code.claude.com/docs/en/desktop) with that UUID. Connectivity, sign-in or a busy session can prevent loading. The local Claude inspector remains available.
- **Pickle** opens with **⌘5**. Click **Open Pickle** to launch or focus the installed app. Agent Control shows whether Pickle is running and the measured CPU and memory of its process tree. **Change…** assigns it to a project. It starts under **Unassigned**. App activity is separate from conversation activity and is excluded from the active session count. Pickle chat data and individual tasks are unavailable.
- **Aside** opens with **⌘4**. Select one tab or use ⌘-click for multiple tabs, then choose **Assign to Session**. Click the arrow next to a tab, or double-click the tab to focus it in Aside. **Use Detected Session** removes a manual override. **⌘R** refreshes. Groups live in Agent Control and do not move browser tabs.
- Automatic Aside matches use an exact session link or an unambiguous tab ID from a supported tool call in the latest 64 KiB of a session log. Unmatched tabs stay under **Unassigned**. Similar titles never establish ownership. The app calls the installed Aside CLI locally and keeps manual tab and session ID pairs until the tab disappears from a successful refresh.

## System tools

- **System usage** appears below the tree and table. Click **Inspect Preview** when the memory warning appears to review the largest server. The menu bar and graph count working sessions including subagents.
- **Previews** lists detected Next.js listeners in order of memory use. Search by port or PID. **Idle candidates** means no observed clients, less than 1% raw CPU and a process age of at least 30 minutes. Review the project and owner before stopping a preview. A disconnected browser or another task may still need it.
- **Docker** lists running and paused containers and finds local images with no container references. The view uses Docker Desktop’s local Unix socket. Select a container and click **Check Clients** to count other PostgreSQL clients with a read-only query. A count is a point-in-time observation. No database contents are displayed.
- **Build Queue** runs `npm run build` and `npm run test` from trusted project folders in CI mode, including their npm lifecycle scripts. One job runs at a time by default. The optional pressure check holds launches when macOS reports critical memory pressure or the number of busy build and test workers reaches the selected limit. Workers are treated as busy during their first 15 seconds or when using at least 3% of a core. Work launched by other apps is observed only. An individual job can spawn multiple workers. The queue displays exit status and discards output.
- **Settings** controls refresh speed and optional macOS notifications. Notification titles can include a session name. The dashboard refreshes every four seconds by default and samples at most every ten seconds in the background. Use **⌘R** for a manual refresh.

## What needs confirmation

Monitoring starts with all cleanup and restart rules off. Rules and queued jobs are kept in memory. Leave the app running until jobs finish. Pausing monitoring also pauses automatic actions and queue launches. Jobs already running continue.

**Restart when idle** applies to recognized Next.js development servers with a supported, user-owned config file. The app waits for two minutes of low CPU, no active matched sessions and zero observed clients on all detected Next.js listeners sharing the directory. It verifies the process identity and connections again and updates only the modification time of the config. Other watchers in that folder may react. A replacement process on the original port confirms the restart. If no replacement is detected within 40 seconds, check the terminal. Use **Cancel restart** before it triggers to disarm it.

**Stop** sends SIGTERM to one preview after rechecking its process ID, start time, listener and connections. **Auto-stop** is opt-in per preview. It requires an identified Codex session with a completion event since that server started, no detected active child session, and at least 15 minutes of sampled idle eligibility. Use **Disarm** to cancel. The app cannot guarantee that a new client will not connect between checks.

**Pause** suspends a PostgreSQL container after a fresh zero-client check. **Resume** restores it. Pausing can interrupt future connections and retains RAM. Containers marked **Auto-removes on stop** may lose data when stopped elsewhere. The app never stops, merges or deletes databases. Sharing a PostgreSQL instance across projects requires checking the schemas, credentials, version, persistence requirements and test isolation first.

**Remove Image** in **Unused Images** rechecks the image against all containers including stopped ones, then asks Docker to remove just the selected image without force or parent pruning. Shared layers mean the space recovered may be smaller than the image size. Images may need to be downloaded or rebuilt. No volume or VM cleanup is performed.

## Data and accuracy

The app reads the local Codex SQLite index, the project names and membership settings in Codex, Claude Desktop’s session metadata and up to 256 KiB from the tail of changed event logs. When Desktop metadata is unavailable it also checks the first and last 64 KiB of a Claude log for its title and project. It considers up to 100 recent main Codex sessions, 75 recent Codex subagents, indexed sessions linked to running processes and up to 40 unarchived Claude Code logs from the past week. Session names may include user text. The app keeps activity categories in memory and saves only preferences, including local task names, project names, assignments and tab links. It has no cloud backend or telemetry. It does not install shell hooks, login items or daemons. Projects you choose to run have their own permissions and network behavior.

Session status is inferred from observed events. Work with no log updates for 150 seconds can appear quiet. A waiting state expires after two hours of silence. A local format change may affect detection. Process attribution relies on validated session identifiers and process ancestry. Unmatched processes stay out of session totals. A dash means there is no measured footprint. CPU is shown both as a share of all logical cores and as raw CPU time. The system graph uses the whole-Mac scale. Totals are calculated before rounding. App memory is the process footprint including compressed pages. Global memory is estimated from macOS counters and can differ from Activity Monitor.

## Build and test

With Apple’s developer tools installed, run these commands from this directory.

```sh
./build.sh
open ".build/Agent Control.app"
```

For a universal disk image, run `Tools/package.sh` from a clean checkout on macOS. The script builds both architectures, creates an Applications shortcut, mounts the image read-only, verifies the app against the build and writes a SHA-256 checksum next to the DMG in `.build/release/`. These local builds use ad hoc signatures and do not include Apple notarization.

The build generates the icon, compiles SwiftUI and a native C sampler, links the system SQLite library and verifies an ad hoc signature for local use. No package download is required. Docker controls expect `/usr/local/bin/docker` and the `desktop-linux` context. The build queue looks for npm on the Homebrew and system paths.

Run `bash Tests/test.sh /absolute/path/to/node_modules` with a trusted local Next.js 16 project containing React and React DOM. The test uses a disposable localhost project, verifies the connection guards, observes a restart, compares config contents, stops the fixture and checks queue behavior. It does not change real servers or containers. After a build, `bash Tests/preview.sh .build/Projects.png` renders the project view using synthetic sessions.

Run `bash Tests/sessions.sh` for the hierarchy, filters, navigation and deletion safeguards. Optional flags include `--codex-fixture` for generated records in an isolated Codex home, `--trash-fixture` to move and restore generated Claude files via macOS Trash, and `--local` to check live session metadata and Aside tabs read-only.

Run `bash Tests/ask.sh` for synthetic snapshot and privacy checks. Add `--apple` to test real on-device responses. With Ollama stopped, `python3 Tests/ollama_fixture.py` starts a temporary loopback fixture and tests the compiled Ask client, including cloud alias rejection and redirect handling.

Run `bash Tests/docker.sh` to simulate PostgreSQL checks, pause and resume, and unused-image selection. This test uses a private fake CLI and never contacts Docker.
