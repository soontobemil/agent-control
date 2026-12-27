// Local, fictional data only. No provider links, commands, network requests or saved state.

(() => {
  const root = document.getElementById("ac-preview");
  const find = (q) => root.querySelector(q);
  const all = (q) => Array.from(root.querySelectorAll(q));
  const split = find(".ac-split"),
    detail = find(".ac-detail"),
    list = find(".ac-list");
  // The provider marks are small viewports into our native fixture screenshot.
  const img = (i) =>
    i === 2
      ? '<span class="ac-folder" aria-hidden="true"></span>'
      : '<span class="ac-icon ' +
        (i === 0 ? "codex" : "claude") +
        '" role="img" aria-label="' +
        (i === 0 ? "Codex" : "Claude Code") +
        '"></span>';
  const labels = {
    projects: ["Projects", "프로젝트"],
    sample: ["Sample data", "예시 데이터"],
    back: ["Back", "뒤로"],
    next: ["Forward", "앞으로"],
    expand: ["Expand app", "앱 크게 보기"],
    shrink: ["Return to homepage", "홈페이지로"],
    session: ["Session", "세션"],
    state: ["Status", "상태"],
    memory: ["Memory", "메모리"],
    minCPU: ["Min Mac CPU (%)", "최소 Mac CPU (%)"],
    minRAM: ["Min memory (GB)", "최소 메모리 (GB)"],
    sortBy: ["Sort by ", "정렬 기준 "],
    clear: ["Clear filters", "필터 지우기"],
    limits: ["CPU and memory filters", "CPU 및 메모리 필터"],
    local: ["Local processes only", "이 Mac의 프로세스만"],
    restore: ["Reset demo", "예시 초기화"],
    all: ["All", "전체"],
    active: ["Active", "활성"],
    wait: ["Needs input", "응답 필요"],
    run: ["Working", "작업 중"],
    done: ["Done", "완료"],
    serverRun: ["Server running", "서버 실행 중"],
    now: ["Now", "현재"],
    start: ["30 min ago", "30분 전"],
    noResults: ["No sessions match these filters.", "조건에 맞는 세션이 없어요."],
    choose: ["Select a session to see details.", "세션을 선택하면 상세 정보가 표시돼요."],
    noData: ["No running process", "실행 중인 프로세스 없음"],
    review: ["Review server", "서버 확인"],
    hide: ["Back to session", "세션으로"],
    return: ["All projects", "프로젝트 목록"],
    stop: ["Stop demo server", "예시 서버 중지"],
    confirm: ["Stop this server?", "이 서버를 중지할까요?"],
    cancel: ["Cancel", "취소"],
    warning: [
      "The sample site on port 3000 will go offline. The conversation and project files stay intact.",
      "예시 사이트(포트 3000)가 중단돼요. 대화와 프로젝트 파일은 그대로 남아요.",
    ],
    stopped: [
      "Server stopped. Your conversation is still here.",
      "서버를 중지했어요. 대화는 그대로 남아 있어요.",
    ],
    owner: ["Started by", "시작한 세션"],
    port: ["Local address", "로컬 주소"],
    demo: ["Sample session", "예시 세션"],
    open: ["Open in ", "에서 열기"],
    go: [
      "This is a sample. In the Mac app, this opens the selected conversation in ",
      "예시 세션이에요. Mac 앱에서는 선택한 대화가 ",
    ],
    correct: [" using its session ID.", "에서 세션 ID로 열려요."],
    asc: ["lowest first", "낮은 순"],
    desc: ["highest first", "높은 순"],
    agent: ["Agent", "에이전트"],
    rising: ["Memory over 30 minutes", "최근 30분간 메모리 사용량"],
  };
  const groups = ["Riverbank", "Forest Notes"];
  const rows = [
    {
      id: 0,
      group: 0,
      app: 0,
      title: ["Build checkout page", "결제 페이지 구현"],
      state: "done",
      cpu: 1.7,
      ram: 8100,
      text: [
        "The task finished 18 minutes ago. Its <b>Next.js server</b> is still running and accounts for <b>all 8.1 GB</b>.",
        "작업은 18분 전에 끝났어요. 아직 실행 중인 <b>Next.js 서버</b>가 <b>8.1 GB 전부</b>를 쓰고 있어요.",
      ],
      samples: [
        0.3, 0.4, 0.32, 0.62, 0.6, 1.4, 1.3, 2.1, 2.2, 2.8, 2.7, 2.9, 3.4, 3.1, 4.7, 5.1, 5, 5.4, 5.5, 6,
        6.8, 6.7, 7.1, 7.6, 7.7, 7.8, 8, 7.92, 8, 8.12, 8.1,
      ],
    },
    {
      id: 1,
      group: 0,
      app: 1,
      title: ["Review receipt emails", "영수증 메일 검토"],
      state: "wait",
      cpu: 0.2,
      ram: 120,
      text: [
        "Claude requested your input 2 minutes ago. Open the conversation to review the request and reply.",
        "2분 전 Claude가 응답을 요청했어요. 대화에서 요청을 확인하고 답변하세요.",
      ],
      samples: [
        0.03, 0.08, 0.08, 0.09, 0.085, 0.11, 0.12, 0.113, 0.12, 0.127, 0.125, 0.12, 0.12, 0.12, 0.12,
        0.12,
      ],
    },
    {
      id: 2,
      group: 0,
      app: 0,
      title: ["Fix address search", "주소 검색 수정"],
      state: "run",
      cpu: 51.2,
      ram: 680,
      text: [
        "Codex is running tests for address suggestions. Its latest command started 12 seconds ago.",
        "Codex가 주소 자동 완성을 테스트하고 있어요. 12초 전에 최근 명령을 시작했어요.",
      ],
      samples: [
        0.04, 0.07, 0.21, 0.26, 0.24, 0.31, 0.3, 0.35, 0.36, 0.32, 0.42, 0.41, 0.6, 0.57, 0.62, 0.68,
      ],
    },
    {
      id: 3,
      group: 1,
      app: 0,
      title: ["Rebuild search index", "검색 색인 다시 만들기"],
      state: "run",
      cpu: 120.1,
      ram: 1200,
      text: [
        "Codex is rebuilding the local index. This session is using the most CPU of the six sessions.",
        "Codex가 로컬 색인을 다시 만들고 있어요. 여섯 세션 중 CPU 사용량이 가장 높아요.",
      ],
      samples: [
        0.2, 0.2, 0.17, 0.34, 0.44, 0.38, 0.55, 0.4, 0.3, 0.32, 0.79, 0.88, 0.99, 0.86, 1.05, 1.2,
      ],
    },
    {
      id: 4,
      group: 1,
      app: 1,
      title: ["Sync offline notes", "오프라인 메모 동기화"],
      state: "run",
      cpu: 14.8,
      ram: 428,
      text: [
        "Claude is editing the sync logic. It last updated a file 23 seconds ago.",
        "Claude가 동기화 로직을 수정하고 있어요. 마지막으로 파일을 수정한 건 23초 전이에요.",
      ],
      samples: [
        0.19, 0.21, 0.21, 0.24, 0.18, 0.23, 0.28, 0.4, 0.4, 0.33, 0.39, 0.37, 0.44, 0.41, 0.433, 0.428,
      ],
    },
    {
      id: 5,
      group: 1,
      app: 1,
      title: ["Polish empty states", "빈 화면 다듬기"],
      state: "done",
      cpu: 0,
      ram: 0,
      text: [
        "Claude finished 42 minutes ago. There are no local processes linked to this session.",
        "42분 전에 작업을 끝냈어요. 이 세션에 연결된 로컬 프로세스가 없어요.",
      ],
    },
  ];
  const defaults = {
    ko: document.documentElement.lang === "ko",
    large: false,
    filter: "all",
    sort: "ram",
    asc: false,
    limits: false,
    cpu: "",
    ram: "",
    selected: 0,
    fold: [],
    pane: "session",
    stopped: false,
    inspect: false,
  };
  let s = { ...defaults },
    before = [],
    after = [];
  const tx = (pair) => pair[Number(s.ko)];
  const t = (k) => tx(labels[k]);
  const name = (r) => (r.app ? "Claude Code" : "Codex");
  const fmt = (n) => (n >= 1000 ? +(n / 1000).toFixed(1) + " GB" : n ? n + " MB" : "—");
  // Fixed sample hardware. The demo never reads the visitor's processor count.
  const cores = 18;
  const macCPU = (raw) => Math.round(Math.min(100, raw / cores) * 10) / 10;
  const macText = (raw) => (raw > 0 && !macCPU(raw) ? "<0.1%" : macCPU(raw).toFixed(1) + "%");
  const rawText = (raw) => (s.ko ? "코어 " + raw.toFixed(1) + "%" : raw.toFixed(1) + "% raw");
  const cpu = (raw, measured = true) => (measured ? macText(raw) + " · " + rawText(raw) : "—");
  const cpuCell = (raw, measured) => {
    if (!measured) return "—";
    const hint = s.ko ? "Mac 전체 사용률과 코어 기준 사용률 (코어 1개 = 100%)" :
      "Share of the whole Mac and raw CPU (one core = 100%)";
    return '<span title="' + hint + '">' + macText(raw).replace("<", "&lt;") +
      '<small class="ac-raw">' + rawText(raw) + "</small></span>";
  };
  const sum = (a, key) => a.reduce((tot, r) => tot + r[key], 0);
  const items = () =>
    rows.map((r) => (r.id === 0 && s.stopped ? { ...r, ram: 0, cpu: 0, text: labels.stopped } : r));
  const matching = (rs) =>
    rs.filter(
      (r) =>
        (s.filter === "all" || (s.filter === "active" && r.state !== "done") || r.state === s.filter) &&
        macCPU(r.cpu) >= Number(s.cpu) &&
        r.ram >= 1000 * Number(s.ram),
    );
  const sort = (a, b) =>
    Number(!a.ram) - Number(!b.ram) || (s.asc ? 1 : -1) * (a[s.sort] - b[s.sort]) || a.id - b.id;
  function grouped(rs) {
    return groups
      .map((g, i) => {
        const kids = rs.filter((r) => r.group === i).sort(sort);
        return { title: g, id: i, kids, cpu: sum(kids, "cpu"), ram: sum(kids, "ram") };
      })
      .filter((g) => g.kids.length)
      .sort(sort);
  }
  const arrow =
    '<svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="m5.5 14.5 9-9m-8 0h8v8"/></svg>';
  const rack =
    '<svg aria-hidden="true" viewBox="0 0 20 20" fill="none" stroke="currentColor" stroke-width="1.5"><rect x="2" y="2" width="16" height="6.5" rx="2"/><rect x="2" y="11.5" width="16" height="6.5" rx="2"/><path d="M5 5.25h2M5 14.75h2"/></svg>';
  const button = (action, txt, kind = "ac-main") =>
    '<button data-do="' + action + '" class="' + kind + '">' + txt + "</button>";
  const pair = (label, value) =>
    '<div class="ac-pair"><span>' + label + "</span><b>" + value + "</b></div>";
  const status = (r, mobile = false) =>
    '<span class="ac-status ' +
    r.state +
    (mobile ? " ac-mobile" : "") +
    '"><i></i>' +
    (mobile && r.id === 0 && !s.stopped ? t("serverRun") : t(r.state)) +
    "</span>";
  function tree(gs, base) {
    if (!gs.length)
      return (
        '<div class="ac-empty">' +
        t("noResults") +
        (s.limits ? "" : button("reset", t("clear"), "ac-link")) +
        "</div>"
      );
    const peak = Math.max(...base.map((r) => r.ram));
    return gs
      .map((g) => {
        const open = !s.fold.includes(g.id);
        const head =
          '<button class="ac-group ac-grid" data-group="' +
          g.id +
          '" aria-expanded="' +
          open +
          '"><span class="ac-name">' +
          img(2) +
          g.title +
          '</span><span class="ac-status"></span><span class="ac-num">' +
          cpuCell(g.cpu, g.ram > 0) +
          '</span><span class="ac-num">' +
          fmt(g.ram) +
          "</span></button>";
        const children = g.kids
          .map((r) => {
            const note = name(r) + (r.id === 0 && !s.stopped ? " · " + t("serverRun") : "");
            const width = r.ram ? Math.max(3, Math.round((78 * r.ram) / peak)) : 0;
            return (
              '<button data-id="' +
              r.id +
              '" aria-pressed="' +
              (s.selected === r.id) +
              '" class="ac-grid ac-item"><span class="ac-name">' +
              img(r.app) +
              "<span><strong>" +
              tx(r.title) +
              "</strong><small>" +
              note +
              "</small>" +
              status(r, true) +
              "</span></span>" +
              status(r) +
              '<span class="ac-num">' +
              cpuCell(r.cpu, r.ram > 0) +
              '</span><span class="ac-num ac-ram" style="--width:' +
              width +
              '%">' +
              fmt(r.ram) +
              "</span></button>"
            );
          })
          .join("");
        return '<div class="ac-branch">' + head + (open ? children : "") + "</div>";
      })
      .join("");
  }
  function plot(r) {
    if (!r.samples || !r.ram) return "";
    const lines = r.samples.map((x, i) => [
      3 + (i * 234) / (r.samples.length - 1),
      72 - (64 * x) / Math.max(...r.samples),
    ]);
    const path = "M" + lines.map((p) => p.map((k) => k.toFixed(1)).join(",")).join(" L");
    return (
      '<div class="ac-chart"><svg viewBox="0 0 240 75" preserveAspectRatio="none" role="img" aria-label="' +
      t("rising") +
      '"><defs><linearGradient id="ac-wash" x1="0" x2="0" y1="0" y2="1"><stop stop-color="currentColor" stop-opacity=".22"/><stop offset="1" stop-color="currentColor" stop-opacity=".015"/></linearGradient></defs><path d="M3 8H237 M3 40H237 M3 72H237" stroke="var(--line)" fill="none" stroke-dasharray="3 3"/><path d="' +
      path +
      ' L237 73 H3 Z" fill="url(#ac-wash)"/><path d="' +
      path +
      '" fill="none" stroke="currentColor" stroke-width="1.9" vector-effect="non-scaling-stroke" stroke-linejoin="round" stroke-linecap="round"/><circle cx="237" cy="' +
      lines.at(-1)[1] +
      '" r="3.4" fill="currentColor" /></svg><div class="ac-pair"><span>' +
      t("start") +
      "</span><span>" +
      t("now") +
      "</span></div></div>"
    );
  }
  function inspector(r) {
    if (!r) return '<div class="ac-blank">' + t("choose") + "</div>";
    const live = r.id === 0 && !s.stopped;
    const localOpen = s.ko ? name(r) + t("open") : t("open") + name(r);
    const top = button("list", "‹ " + t("return"), "ac-link ac-return");
    const identity =
      '<div class="ac-detail-head">' +
      img(r.app) +
      "<div><h3>" +
      tx(r.title) +
      '</h3><div class="ac-meta">' +
      name(r) +
      " · " +
      groups[r.group] +
      "</div></div></div>";
    const note = (txt) => '<p class="ac-description">' + txt + "</p>";
    const actions = (html) => '<div class="ac-actions">' + html + "</div>";
    const metrics =
      '<div class="ac-usage"><div class="ac-pair"><span>' +
      t("memory") +
      "</span><strong>" +
      fmt(r.ram) +
      "</strong></div>" +
      plot(r) +
      "</div>";
    const serverName = '<span class="ac-server">' + rack + "Next.js · 3000</span>";
    if (s.pane === "open")
      return (
        top +
        identity +
        '<div class="ac-usage"><strong>' +
        t("demo") +
        "</strong></div>" +
        note(t("go") + name(r) + t("correct")) +
        actions(button("session", t("hide")))
      );
    if (live && s.pane === "confirm")
      return (
        top +
        identity +
        '<div class="ac-usage"><h3>' +
        t("confirm") +
        "</h3></div>" +
        note(t("warning")) +
        actions(button("stop", t("stop"), "ac-main danger") + button("server", t("cancel"), "ac-alt"))
      );
    if (live && s.pane === "server")
      return (
        top +
        "<div>" +
        serverName +
        '<div class="ac-meta">Riverbank · ' +
        t("serverRun") +
        "</div></div>" +
        metrics +
        '<div class="ac-process">' +
        pair("CPU", cpu(r.cpu)) +
        pair(t("port"), "localhost:3000") +
        pair(t("owner"), tx(r.title)) +
        "</div>" +
        note(t("warning")) +
        actions(button("confirm", t("stop"), "ac-main danger") + button("session", t("hide"), "ac-alt"))
      );
    const information = r.ram
      ? metrics +
        '<div class="ac-process">' +
        (live ? pair(serverName, fmt(r.ram)) : pair(t("agent"), name(r))) +
        pair("CPU", cpu(r.cpu)) +
        "</div>"
      : '<div class="ac-usage">' + t("noData") + "</div>";
    return (
      top +
      identity +
      note(tx(r.text)) +
      information +
      actions(
        (live ? button("server", t("review")) : "") +
          button("open", localOpen + " " + arrow, live ? "ac-alt" : "ac-main"),
      )
    );
  }
  function change(fields, remember = true) {
    if (remember) {
      before.push({ ...s });
      if (before.length > 30) before.shift();
      after = [];
    }
    Object.assign(s, fields);
    draw();
  }
  function draw() {
    const focused = document.activeElement;
    const recover =
      focused && root.contains(focused) && focused.tagName === "BUTTON"
        ? ["data-id", "data-sort", "data-group", "data-filter", "data-do"].find((k) =>
            focused.hasAttribute(k),
          )
        : null;
    root.lang = s.ko ? "ko" : "en";
    root.classList.toggle("is-large", s.large);

    const rs = items(),
      matched = matching(rs),
      gs = grouped(matched);
    const visible = gs.filter((g) => !s.fold.includes(g.id)).flatMap((g) => g.kids);
    let pick = visible.find((r) => r.id === s.selected);
    if (!pick) {
      pick = visible[0];
      s.selected = pick?.id ?? -1;
      s.pane = "session";
    }
    if (!pick) s.inspect = false;
    split.classList.toggle("inspect", s.inspect);
    all("[data-t]").forEach((el) => (el.textContent = t(el.dataset.t)));
    all("[data-label]").forEach((el) => el.setAttribute("aria-label", t(el.dataset.label)));
    const expand = find('[data-do="expand"]');
    expand.setAttribute("aria-label", t(s.large ? "shrink" : "expand"));
    expand.setAttribute("aria-pressed", String(s.large));
    expand.innerHTML =
      '<svg aria-hidden="true" viewBox="0 0 20 20" stroke="currentColor" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"><path d="' +
      (s.large
        ? "M17 8H12V3M12 8L17 3M3 12H8V17M8 12L3 17"
        : "M12 3H17V8M17 3L11 9M8 17H3V12M3 17L9 11") +
      '"/></svg>';
    find('[data-do="back"]').disabled = !before.length;
    find('[data-do="next"]').disabled = !after.length;
    find('[data-do="restart"]').hidden = !s.stopped;
    find(".ac-limits").hidden = !s.limits;
    const activeLimit = !!(+s.cpu || +s.ram);
    find(".ac-adjust").classList.toggle("on", s.limits || activeLimit);
    find(".ac-adjust").setAttribute("aria-expanded", String(s.limits));
    for (const k of ["cpu", "ram"]) {
      const input = find("#ac-" + k);
      if (input !== focused && input.value !== s[k]) input.value = s[k];
    }
    find(".ac-filters").innerHTML = ["all", "active", "wait"]
      .map((key) => {
        const n = rs.filter(
          (r) =>
            macCPU(r.cpu) >= Number(s.cpu) &&
            r.ram >= 1000 * Number(s.ram) &&
            (key === "all" || (key === "active" ? r.state !== "done" : r.state === key)),
        ).length;
        return (
          '<button data-filter="' +
          key +
          '" aria-pressed="' +
          (s.filter === key) +
          '">' +
          t(key) +
          " <b>" +
          n +
          "</b></button>"
        );
      })
      .join("");
    all("[data-sort]").forEach((el) => {
      const key = el.dataset.sort;
      const on = s.sort === key;
      el.setAttribute("aria-pressed", String(on));
      el.classList.toggle("asc", s.asc);
      el.setAttribute(
        "aria-label",
        t("sortBy") + el.textContent + (on ? " · " + t(s.asc ? "asc" : "desc") : ""),
      );
    });
    list.innerHTML = tree(gs, rs);
    detail.innerHTML = inspector(pick);
    find(".ac-total").textContent =
      (s.ko
        ? "세션 " + matched.length + "개"
        : matched.length + (matched.length === 1 ? " session" : " sessions")) +
      "　 CPU " +
      cpu(sum(matched, "cpu"), sum(matched, "ram") > 0) +
      "　 " +
      t("memory") +
      " " +
      fmt(sum(matched, "ram"));
    if (recover && !focused.isConnected) {
      const el = find("[" + recover + '="' + focused.getAttribute(recover) + '"]');
      if (el && el.getClientRects().length) el.focus({ preventScroll: true });
      else if (focused.matches(".ac-item") || focused.hasAttribute("data-do"))
        detail.querySelector("button.ac-main,button.ac-return")?.focus({ preventScroll: true });
    }
  }
  root.addEventListener("click", (e) => {
    const b = e.target.closest("button");
    if (!b || b.disabled) return;
    const d = b.dataset;
    if (d.id !== undefined) return change({ selected: +d.id, pane: "session", inspect: true });
    if (d.group !== undefined) {
      const id = Number(d.group);
      return change({
        fold: s.fold.includes(id) ? s.fold.filter((g) => g !== id) : [...s.fold, id],
        pane: "session",
      });
    }
    if (d.sort)
      return change({
        sort: d.sort,
        asc: s.sort === d.sort ? !s.asc : false,
        fold: [],
        selected: -1,
        pane: "session",
        inspect: false,
      });
    if (d.filter)
      return change({ filter: d.filter, fold: [], selected: -1, pane: "session", inspect: false });
    switch (d.do) {
      case "back":
      case "next": {
        const [from, to] = d.do === "back" ? [before, after] : [after, before];
        if (!from.length) return;
        to.push({ ...s });
        return change({ ...from.pop(), ko: s.ko, large: s.large, stopped: s.stopped }, false);
      }
      case "expand": {
        change({ large: !s.large }, false);
        root.scrollIntoView({ block: "start" });
        return;
      }
      case "adjust":
        return change({ limits: !s.limits }, false);
      case "reset":
        return change({
          filter: "all",
          cpu: "",
          ram: "",
          selected: -1,
          pane: "session",
          fold: [],
          inspect: false,
        });
      case "list":
        return change({ inspect: false, pane: "session" });
      case "server":
      case "session":
      case "open":
      case "confirm":
        return change({ pane: d.do, inspect: true });
      case "stop":
        before = [];
        after = [];
        return change({ stopped: true, pane: "session" }, false);
      case "restart":
        before = [];
        after = [];
        return change({ ...defaults, ko: s.ko, large: s.large }, false);
    }
  });
  all("input").forEach((input) =>
    input.addEventListener("input", () => {
      const key = input.id === "ac-cpu" ? "cpu" : "ram";
      if (input.validity.valid)
        change({ [key]: input.value, selected: -1, pane: "session", fold: [] }, false);
    }),
  );
  draw();
  find(".ac-window").hidden = false;
  find(".ac-fallback").hidden = true;
})();
