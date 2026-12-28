/**
 * J.A.R.V.I.S. — Neural Interface Client
 * Manages SSE streaming, telemetry polling, provider routing, Sentinel presence,
 * safety confirmation gate, Ops Matrix drawer (skills, scheduler, traces, audit,
 * companion pairing, dossier), tactical vision HUD, and hands-free voice protocol.
 */

document.addEventListener("DOMContentLoaded", () => {
  // Core Elements
  const chatViewport = document.getElementById("chatViewport");
  const messageFeed = document.getElementById("messageFeed");
  const chatForm = document.getElementById("chatForm");
  const userInput = document.getElementById("userInput");
  const sendBtn = document.getElementById("sendBtn");
  const typingIndicator = document.getElementById("typingIndicator");
  const statusCore = document.getElementById("statusCore");
  const healthBadge = document.getElementById("healthBadge");
  const statusModel = document.getElementById("statusModel");
  const providerSelect = document.getElementById("providerSelect");
  const statusMemory = document.getElementById("statusMemory");
  const statusFacts = document.getElementById("statusFacts");
  const voiceToggleBtn = document.getElementById("voiceToggleBtn");
  const voiceLabel = document.getElementById("voiceLabel");
  const clearBtn = document.getElementById("clearBtn");
  const micBtn = document.getElementById("micBtn");
  const pillBtns = document.querySelectorAll(".pill-btn");

  // Sentinel Presence Elements
  const arcReactor = document.getElementById("arcReactor");
  const presenceLookBtn = document.getElementById("presenceLookBtn");
  const presenceStateBadge = document.getElementById("presenceStateBadge");

  // Confirmation Banner Elements
  const confirmBanner = document.getElementById("confirmBanner");
  const confirmTokenTag = document.getElementById("confirmTokenTag");
  const confirmSummary = document.getElementById("confirmSummary");
  const confirmApproveBtn = document.getElementById("confirmApproveBtn");
  const confirmCancelBtn = document.getElementById("confirmCancelBtn");

  // Ops Drawer Elements
  const opsToggleBtn = document.getElementById("opsToggleBtn");
  const opsDrawer = document.getElementById("opsDrawer");
  const opsCloseBtn = document.getElementById("opsCloseBtn");
  const opsTabs = document.querySelectorAll(".ops-tab");
  const skillsList = document.getElementById("skillsList");
  const refreshSkillsBtn = document.getElementById("refreshSkillsBtn");
  const scheduleForm = document.getElementById("scheduleForm");
  const schedulePrompt = document.getElementById("schedulePrompt");
  const scheduleType = document.getElementById("scheduleType");
  const scheduleValue = document.getElementById("scheduleValue");
  const scheduleList = document.getElementById("scheduleList");
  const traceSearchForm = document.getElementById("traceSearchForm");
  const traceSearchInput = document.getElementById("traceSearchInput");
  const traceResetBtn = document.getElementById("traceResetBtn");
  const tracesList = document.getElementById("tracesList");
  const auditList = document.getElementById("auditList");
  const refreshAuditBtn = document.getElementById("refreshAuditBtn");
  const pairStatusBadge = document.getElementById("pairStatusBadge");
  const pairCreateBtn = document.getElementById("pairCreateBtn");
  const pairDeleteBtn = document.getElementById("pairDeleteBtn");
  const pairTokenBox = document.getElementById("pairTokenBox");
  const pairHeaderName = document.getElementById("pairHeaderName");
  const pairTokenValue = document.getElementById("pairTokenValue");
  const pairCopyBtn = document.getElementById("pairCopyBtn");
  const noteForm = document.getElementById("noteForm");
  const noteInput = document.getElementById("noteInput");
  const notesList = document.getElementById("notesList");
  const factForm = document.getElementById("factForm");
  const factKeyInput = document.getElementById("factKeyInput");
  const factValInput = document.getElementById("factValInput");
  const factsList = document.getElementById("factsList");
  const contextTextarea = document.getElementById("contextTextarea");
  const contextRefreshBtn = document.getElementById("contextRefreshBtn");
  const contextSaveBtn = document.getElementById("contextSaveBtn");
  const deflockStatsLine = document.getElementById("deflockStatsLine");
  const deflockSyncBtn = document.getElementById("deflockSyncBtn");
  const deflockSearchForm = document.getElementById("deflockSearchForm");
  const deflockQueryInput = document.getElementById("deflockQueryInput");
  const deflockVendorInput = document.getElementById("deflockVendorInput");
  const deflockResultsList = document.getElementById("deflockResultsList");

  // Roamies-inspired Elements (Reminders, Usage, Focus, Lite Mode)
  const liteToggleBtn = document.getElementById("liteToggleBtn");
  const focusHeaderBadge = document.getElementById("focusHeaderBadge");
  const reminderForm = document.getElementById("reminderForm");
  const reminderText = document.getElementById("reminderText");
  const reminderDue = document.getElementById("reminderDue");
  const reminderRepeat = document.getElementById("reminderRepeat");
  const remindersList = document.getElementById("remindersList");
  const usageSummaryLine = document.getElementById("usageSummaryLine");
  const usageChart = document.getElementById("usageChart");
  const refreshUsageBtn = document.getElementById("refreshUsageBtn");
  const focusStartForm = document.getElementById("focusStartForm");
  const focusMinutes = document.getElementById("focusMinutes");
  const focusTask = document.getElementById("focusTask");
  const focusStopBtn = document.getElementById("focusStopBtn");
  const focusCheckBtn = document.getElementById("focusCheckBtn");
  const focusStatusLine = document.getElementById("focusStatusLine");
  const focusDistractionsForm = document.getElementById("focusDistractionsForm");
  const focusDistractionsInput = document.getElementById("focusDistractionsInput");

  // Tactical Sensor Elements
  const sensorToggleBtn = document.getElementById("sensorToggleBtn");
  const sensorHudPanel = document.getElementById("sensorHudPanel");
  const sensorVideo = document.getElementById("sensorVideo");
  const sensorOverlay = document.getElementById("sensorOverlay");
  const motionStatusBadge = document.getElementById("motionStatusBadge");
  const cameraStatusBadge = document.getElementById("cameraStatusBadge");
  const scanSectorBtn = document.getElementById("scanSectorBtn");
  const enrollBioBtn = document.getElementById("enrollBioBtn");
  const screenScanBtn = document.getElementById("screenScanBtn");
  const sensorLog = document.getElementById("sensorLog");
  const handsFreeBtn = document.getElementById("handsFreeBtn");
  const handsFreeLabel = document.getElementById("handsFreeLabel");

  // State
  let voiceEnabled = true;
  let handsFreeActive = false;
  let userTitle = "Tyler";
  let activeModel = "llama3.2";
  let isProcessing = false;
  let cameraStream = null;
  let visionLoopId = null;
  let prevFrameData = null;
  let currentPresence = { look: "orb", state: "idle" };
  let activeConfirmTokenId = null;
  let activeOpsTab = "skills";
  let currentLiteMode = false;

  // ── Auto-Resize Input ─────────────────────────────────────
  userInput.addEventListener("input", () => {
    userInput.style.height = "auto";
    userInput.style.height = `${Math.min(userInput.scrollHeight, 140)}px`;
  });

  userInput.addEventListener("keydown", (e) => {
    if (e.key === "Enter" && !e.shiftKey) {
      e.preventDefault();
      if (!isProcessing && userInput.value.trim()) {
        chatForm.dispatchEvent(new Event("submit"));
      }
    }
  });

  // ── Presence Helpers ──────────────────────────────────────
  function applyPresenceUI(presence) {
    if (!presence) return;
    const look = presence.look === "humanoid" ? "humanoid" : "orb";
    const state = presence.state || "idle";
    currentPresence = { look, state };

    if (arcReactor) {
      arcReactor.classList.remove("look-orb", "look-humanoid", "state-idle", "state-listening", "state-thinking", "state-speaking", "state-paused");
      arcReactor.classList.add(`look-${look}`, `state-${state}`);
    }
    if (presenceLookBtn) {
      presenceLookBtn.textContent = look.toUpperCase();
    }
    if (presenceStateBadge) {
      presenceStateBadge.textContent = state.toUpperCase();
      presenceStateBadge.className = `stat-badge ${state === "listening" ? "green" : "cyan"}`;
    }
  }

  async function updatePresence(patch) {
    try {
      const res = await fetch("/api/presence", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(patch),
      });
      if (res.ok) {
        const data = await res.json();
        applyPresenceUI(data);
      }
    } catch (err) {}
  }

  if (presenceLookBtn) {
    presenceLookBtn.addEventListener("click", () => {
      const nextLook = currentPresence.look === "orb" ? "humanoid" : "orb";
      updatePresence({ look: nextLook });
    });
  }
  if (arcReactor) {
    arcReactor.addEventListener("click", () => {
      const nextLook = currentPresence.look === "orb" ? "humanoid" : "orb";
      updatePresence({ look: nextLook });
    });
  }

  // ── Telemetry, Health & Providers ─────────────────────────
  async function refreshHealth() {
    if (!healthBadge) return;
    try {
      const res = await fetch("/api/health");
      if (!res.ok) throw new Error("health check failed");
      const data = await res.json();
      if (data.degraded_mode) {
        healthBadge.textContent = `DEGRADED v${data.version || "0.1.0"}`;
        healthBadge.className = "health-badge degraded";
      } else {
        healthBadge.textContent = `OK v${data.version || "0.1.0"}`;
        healthBadge.className = "health-badge";
      }
    } catch (err) {
      healthBadge.textContent = "OFFLINE";
      healthBadge.className = "health-badge offline";
    }
  }

  async function refreshProviders() {
    if (!providerSelect) return;
    try {
      const res = await fetch("/api/providers");
      if (!res.ok) return;
      const data = await res.json();
      const list = data.providers || [];
      providerSelect.innerHTML = "";
      list.forEach((p) => {
        const opt = document.createElement("option");
        opt.value = p.name;
        opt.textContent = p.configured ? `${p.name} ✓` : `${p.name} (no key)`;
        opt.selected = Boolean(p.active);
        providerSelect.appendChild(opt);
      });
    } catch (err) {}
  }

  if (providerSelect) {
    providerSelect.addEventListener("change", async () => {
      const selected = providerSelect.value;
      try {
        const res = await fetch("/api/providers", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ provider: selected }),
        });
        const data = await res.json();
        if (!res.ok) {
          appendMessage("assistant", `⚠ Provider switch failed: ${data.error || res.status}`);
          return;
        }
        statusModel.textContent = data.active_model || data.model || "--";
        refreshHealth();
      } catch (err) {
        appendMessage("assistant", `⚠ Provider switch failed: ${err.message}`);
      }
    });
  }

  async function refreshPendingConfirmations(explicitList = null) {
    let pending = explicitList;
    if (pending === null) {
      try {
        const res = await fetch("/api/confirm");
        if (res.ok) {
          const data = await res.json();
          pending = data.pending || [];
        }
      } catch (err) {
        pending = [];
      }
    }
    if (!confirmBanner) return;
    if (!pending || pending.length === 0) {
      activeConfirmTokenId = null;
      confirmBanner.classList.add("hidden");
      return;
    }
    const first = pending[0];
    activeConfirmTokenId = first.token_id;
    const extra = pending.length > 1 ? ` (+${pending.length - 1} queued)` : "";
    confirmTokenTag.textContent = `CONFIRMATION REQUIRED [${first.token_id}]${extra}`;
    confirmSummary.textContent = `${first.tool_name}: ${first.summary}`;
    confirmBanner.classList.remove("hidden");
  }

  async function sendConfirmationDecision(decision) {
    if (!activeConfirmTokenId) return;
    try {
      const res = await fetch("/api/confirm", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ decision, token_id: activeConfirmTokenId }),
      });
      const data = await res.json();
      if (res.ok) {
        appendMessage("command", data.output || `Action ${decision} processed.`);
      } else {
        appendMessage("command", `⚠ ${data.error || "Confirmation failed"}`);
      }
    } catch (err) {
      appendMessage("command", `⚠ Confirmation error: ${err.message}`);
    } finally {
      await refreshPendingConfirmations();
      refreshStatus();
    }
  }

  if (confirmApproveBtn) {
    confirmApproveBtn.addEventListener("click", () => sendConfirmationDecision("yes"));
  }
  if (confirmCancelBtn) {
    confirmCancelBtn.addEventListener("click", () => sendConfirmationDecision("no"));
  }

  async function refreshStatus() {
    try {
      const res = await fetch("/api/status");
      if (!res.ok) throw new Error("Status unreachable");
      const data = await res.json();

      statusCore.textContent = data.ollama_connected
        ? "ONLINE"
        : (data.degraded_mode ? "FALLBACK" : "STANDBY");
      statusCore.style.color = data.ollama_connected ? "var(--cyan-primary)" : "#ffb86c";
      statusModel.textContent = data.model || "--";
      statusMemory.textContent = `${data.memory_turns} TURNS`;
      statusFacts.textContent = `${data.facts_count} STORED`;

      if (data.user_title) userTitle = data.user_title;
      if (data.model) activeModel = data.model;
      if (data.presence) applyPresenceUI(data.presence);
      if (typeof data.lite_mode === "boolean") applyLiteUI(data.lite_mode);
      if (data.focus) applyFocusBadge(data.focus);

      if (typeof data.pending_confirmations === "number" && data.pending_confirmations > 0) {
        refreshPendingConfirmations();
      } else if (confirmBanner && !confirmBanner.classList.contains("hidden")) {
        refreshPendingConfirmations([]);
      }
    } catch (err) {
      statusCore.textContent = "OFFLINE";
      statusCore.style.color = "#ff6b6b";
    }
  }

  function logSensor(msg) {
    if (!sensorLog) return;
    const time = new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" });
    const p = document.createElement("div");
    p.textContent = `[${time}] ${msg}`;
    sensorLog.prepend(p);
  }

  // Initial greeting
  function renderInitialGreeting() {
    const greetingText = `Good ${getTimeOfDay()}, ${userTitle}. Telemetry systems online. Optical sensor matrix, autonomous tool resolution, and operations matrix stand ready. How may I assist you?`;
    appendMessage("assistant", greetingText);
    if (voiceEnabled) speakText(greetingText);
  }

  function getTimeOfDay() {
    const hour = new Date().getHours();
    if (hour < 12) return "morning";
    if (hour < 17) return "afternoon";
    return "evening";
  }

  // ── Ops Matrix Drawer ─────────────────────────────────────
  function switchOpsTab(tabName) {
    activeOpsTab = tabName;
    opsTabs.forEach((btn) => {
      btn.classList.toggle("active", btn.getAttribute("data-tab") === tabName);
    });
    document.querySelectorAll(".ops-panel").forEach((panel) => {
      panel.classList.toggle("hidden", panel.id !== `tab-${tabName}`);
    });
    loadActiveOpsTab();
  }

  function loadActiveOpsTab() {
    if (activeOpsTab === "skills") loadSkills();
    else if (activeOpsTab === "reminders") loadReminders();
    else if (activeOpsTab === "usage") loadUsage();
    else if (activeOpsTab === "focus") loadFocus();
    else if (activeOpsTab === "schedule") loadSchedule();
    else if (activeOpsTab === "traces") loadTraces(traceSearchInput ? traceSearchInput.value.trim() : "");
    else if (activeOpsTab === "audit") loadAudit();
    else if (activeOpsTab === "pair") loadPairStatus();
    else if (activeOpsTab === "dossier") loadDossier();
    else if (activeOpsTab === "deflock") loadDeflockPanel();
  }

  if (opsToggleBtn && opsDrawer) {
    opsToggleBtn.addEventListener("click", () => {
      const isHidden = opsDrawer.classList.toggle("hidden");
      opsToggleBtn.classList.toggle("active-pulse", !isHidden);
      if (!isHidden) loadActiveOpsTab();
    });
  }
  if (opsCloseBtn && opsDrawer) {
    opsCloseBtn.addEventListener("click", () => {
      opsDrawer.classList.add("hidden");
      if (opsToggleBtn) opsToggleBtn.classList.remove("active-pulse");
    });
  }
  opsTabs.forEach((tab) => {
    tab.addEventListener("click", () => switchOpsTab(tab.getAttribute("data-tab")));
  });

  // ── Roamies-Inspired Helpers (Lite, Reminders, Usage, Focus, Visual Cards) ──
  function applyLiteUI(enabled) {
    currentLiteMode = Boolean(enabled);
    if (!liteToggleBtn) return;
    liteToggleBtn.textContent = currentLiteMode ? "LITE ON" : "LITE OFF";
    liteToggleBtn.classList.toggle("active-lite", currentLiteMode);
  }

  if (liteToggleBtn) {
    liteToggleBtn.addEventListener("click", async () => {
      try {
        const res = await fetch("/api/lite", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ enabled: !currentLiteMode }),
        });
        if (res.ok) {
          const data = await res.json();
          applyLiteUI(data.lite_mode);
          appendMessage("command", data.lite_mode ? "Lite Mode enabled." : "Lite Mode disabled.");
        }
      } catch (err) {}
    });
  }

  function applyFocusBadge(st) {
    if (!focusHeaderBadge) return;
    if (st && st.active) {
      const m = Math.floor((st.remainingSeconds || 0) / 60);
      const s = String((st.remainingSeconds || 0) % 60).padStart(2, "0");
      focusHeaderBadge.textContent = `FOCUS ${m}:${s}`;
      focusHeaderBadge.className = "stat-badge green";
    } else {
      focusHeaderBadge.className = "stat-badge hidden";
    }
  }

  async function loadReminders() {
    if (!remindersList) return;
    try {
      const res = await fetch("/api/commitments");
      const data = await res.json();
      const today = data.today || [];
      const later = data.later || [];
      remindersList.textContent = "";
      if (!today.length && !later.length) {
        const empty = document.createElement("div");
        empty.className = "ops-desc";
        empty.textContent = "No active reminders or commitments.";
        remindersList.appendChild(empty);
        return;
      }
      const addSection = (label, items) => {
        if (!items.length) return;
        const head = document.createElement("div");
        head.className = "rem-section-head";
        head.textContent = label;
        remindersList.appendChild(head);
        items.forEach((item) => {
          const row = document.createElement("div");
          row.className = `ops-item${item.done ? " is-done" : ""}${item.overdue ? " is-overdue" : ""}`;
          const main = document.createElement("div");
          main.className = "ops-item-main";
          const title = document.createElement("span");
          title.className = "ops-item-title";
          title.textContent = item.text;
          const meta = document.createElement("span");
          meta.className = "ops-item-meta";
          const dueStr = item.due ? new Date(item.due).toLocaleString([], { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" }) : "unscheduled";
          const repStr = item.repeat_label ? ` · ${item.repeat_label}` : "";
          const ovStr = item.overdue ? " · OVERDUE" : "";
          meta.textContent = `[${item.id}] ${dueStr}${repStr}${ovStr}`;
          main.appendChild(title);
          main.appendChild(meta);
          const actions = document.createElement("div");
          actions.className = "telemetry-inline";
          if (!item.done) {
            const doneBtn = document.createElement("button");
            doneBtn.className = "hud-btn-mini";
            doneBtn.textContent = "✓";
            doneBtn.title = "Mark done";
            doneBtn.addEventListener("click", async () => {
              await fetch(`/api/commitments/${encodeURIComponent(item.id)}/done`, { method: "POST" });
              loadReminders();
            });
            const snzBtn = document.createElement("button");
            snzBtn.className = "hud-btn-mini";
            snzBtn.textContent = "+10m";
            snzBtn.title = "Snooze 10 minutes";
            snzBtn.addEventListener("click", async () => {
              await fetch(`/api/commitments/${encodeURIComponent(item.id)}/snooze`, {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify({ until: "10m" }),
              });
              loadReminders();
            });
            actions.appendChild(doneBtn);
            actions.appendChild(snzBtn);
          }
          const delBtn = document.createElement("button");
          delBtn.className = "hud-btn-mini danger";
          delBtn.textContent = "✕";
          delBtn.title = "Delete";
          delBtn.addEventListener("click", async () => {
            await fetch(`/api/commitments/${encodeURIComponent(item.id)}`, { method: "DELETE" });
            loadReminders();
          });
          actions.appendChild(delBtn);
          row.appendChild(main);
          row.appendChild(actions);
          remindersList.appendChild(row);
        });
      };
      addSection("TODAY", today);
      addSection("LATER", later);
    } catch (err) {
      remindersList.textContent = "Failed to load reminders.";
    }
  }

  if (reminderForm) {
    reminderForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      const text = reminderText.value.trim();
      if (!text) return;
      const res = await fetch("/api/commitments", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          text,
          due: reminderDue.value.trim() || null,
          repeat: reminderRepeat.value || null,
          kind: "reminder",
        }),
      });
      if (res.ok) {
        reminderText.value = "";
        reminderDue.value = "";
        loadReminders();
      }
    });
  }

  async function loadUsage() {
    if (!usageChart || !usageSummaryLine) return;
    try {
      const res = await fetch("/api/usage?days=14");
      const data = await res.json();
      const t = data.today || { requests: 0, tokens: 0 };
      const tot = data.total || { requests: 0, tokens: 0 };
      usageSummaryLine.textContent = `Today: ${t.requests} reqs · ${Number(t.tokens || 0).toLocaleString()} tokens | 14d: ${tot.requests} reqs · ${Number(tot.tokens || 0).toLocaleString()} tokens`;
      const hist = data.history || [];
      const maxTok = Math.max(1, ...hist.map((d) => d.tokens || 0));
      usageChart.textContent = "";
      hist.forEach((d) => {
        const col = document.createElement("div");
        col.className = "usage-bar-col";
        col.title = `${d.day}: ${d.requests} reqs, ${Number(d.tokens || 0).toLocaleString()} tokens`;
        const bar = document.createElement("div");
        bar.className = "usage-bar";
        bar.style.height = `${Math.max(3, Math.round(((d.tokens || 0) / maxTok) * 100))}%`;
        const lbl = document.createElement("span");
        lbl.className = "usage-bar-label";
        lbl.textContent = (d.day || "").slice(-2);
        col.appendChild(bar);
        col.appendChild(lbl);
        usageChart.appendChild(col);
      });
    } catch (err) {
      usageSummaryLine.textContent = "Failed to load usage ledger.";
    }
  }
  if (refreshUsageBtn) refreshUsageBtn.addEventListener("click", loadUsage);

  async function loadFocus() {
    if (!focusStatusLine) return;
    try {
      const res = await fetch("/api/focus");
      const st = await res.json();
      applyFocusBadge(st);
      if (focusDistractionsInput && Array.isArray(st.distractions) && !focusDistractionsInput.value) {
        focusDistractionsInput.value = st.distractions.join(", ");
      }
      if (st.active) {
        const m = Math.floor((st.remainingSeconds || 0) / 60);
        const s = (st.remainingSeconds || 0) % 60;
        focusStatusLine.textContent = `ACTIVE: ${m}m ${s}s remaining${st.task ? ` — ${st.task}` : ""} | drifts=${st.drifts || 0}`;
      } else {
        focusStatusLine.textContent = `Focus Mode inactive. Tracking ${(st.distractions || []).length} distraction rule(s).`;
      }
    } catch (err) {}
  }

  if (focusStartForm) {
    focusStartForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      await fetch("/api/focus", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          action: "start",
          minutes: Number(focusMinutes.value) || 25,
          task: focusTask.value.trim(),
        }),
      });
      loadFocus();
    });
  }
  if (focusStopBtn) {
    focusStopBtn.addEventListener("click", async () => {
      await fetch("/api/focus", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "stop" }),
      });
      loadFocus();
    });
  }
  if (focusCheckBtn) {
    focusCheckBtn.addEventListener("click", async () => {
      const res = await fetch("/api/focus", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "check" }),
      });
      const data = await res.json();
      if (data.nudge) focusStatusLine.textContent = `NUDGE: drifted onto '${data.nudge}'. Return to your task.`;
      else loadFocus();
    });
  }
  if (focusDistractionsForm) {
    focusDistractionsForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      await fetch("/api/focus", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: "distractions", text: focusDistractionsInput.value }),
      });
      loadFocus();
    });
  }

  // Safe DOM renderer for ```jarvis-card fenced JSON blocks (zero eval / zero raw HTML injection)
  function renderCardBlock(spec) {
    const card = document.createElement("div");
    card.className = "jcard";
    if (spec.title || spec.heading) {
      const t = document.createElement("div");
      t.className = "jcard-title";
      t.textContent = spec.title || spec.heading;
      card.appendChild(t);
    }
    if ((spec.kind === "card" || spec.kind === "note") && spec.text) {
      const p = document.createElement("div");
      p.textContent = spec.text;
      card.appendChild(p);
    } else if (spec.kind === "list" && Array.isArray(spec.items)) {
      const list = document.createElement("div");
      list.className = "jcard-checklist";
      spec.items.forEach((txt) => {
        const lbl = document.createElement("label");
        lbl.className = "jcard-check-item";
        const cb = document.createElement("input");
        cb.type = "checkbox";
        const sp = document.createElement("span");
        sp.textContent = txt;
        lbl.appendChild(cb);
        lbl.appendChild(sp);
        list.appendChild(lbl);
      });
      card.appendChild(list);
    } else if (spec.kind === "bars" && Array.isArray(spec.bars)) {
      const wrap = document.createElement("div");
      wrap.className = "jcard-bars";
      const maxVal = Math.max(1, ...spec.bars.map((b) => Math.abs(Number(b.value) || 0)));
      const unit = spec.unit || "";
      spec.bars.forEach((b) => {
        const row = document.createElement("div");
        row.className = "jcard-bar-row";
        const lbl = document.createElement("span");
        lbl.textContent = b.label;
        const track = document.createElement("div");
        track.className = "jcard-bar-track";
        const fill = document.createElement("div");
        fill.className = `jcard-bar-fill tone-${b.tone || "accent"}`;
        fill.style.width = `${Math.max(2, Math.round((Math.abs(Number(b.value) || 0) / maxVal) * 100))}%`;
        track.appendChild(fill);
        const val = document.createElement("span");
        val.textContent = `${b.value}${unit}`;
        row.appendChild(lbl);
        row.appendChild(track);
        row.appendChild(val);
        wrap.appendChild(row);
      });
      card.appendChild(wrap);
    } else if (spec.kind === "table" && Array.isArray(spec.columns)) {
      const table = document.createElement("table");
      table.className = "jcard-table";
      const thead = document.createElement("thead");
      const htr = document.createElement("tr");
      spec.columns.forEach((c) => {
        const th = document.createElement("th");
        th.textContent = c;
        htr.appendChild(th);
      });
      thead.appendChild(htr);
      table.appendChild(thead);
      const tbody = document.createElement("tbody");
      (spec.rows || []).forEach((r) => {
        const tr = document.createElement("tr");
        r.forEach((cell) => {
          const td = document.createElement("td");
          td.textContent = cell;
          tr.appendChild(td);
        });
        tbody.appendChild(tr);
      });
      table.appendChild(tbody);
      card.appendChild(table);
    } else if (spec.kind === "timeline" && Array.isArray(spec.events)) {
      const tl = document.createElement("div");
      tl.className = "jcard-timeline";
      spec.events.forEach((ev) => {
        const item = document.createElement("div");
        item.className = "jcard-tl-item";
        const when = document.createElement("span");
        when.className = "jcard-tl-when";
        when.textContent = ev.when || "";
        const txt = document.createElement("span");
        txt.textContent = ev.text || "";
        item.appendChild(when);
        item.appendChild(txt);
        tl.appendChild(item);
      });
      card.appendChild(tl);
    } else if (spec.kind === "flow" && Array.isArray(spec.nodes)) {
      const flow = document.createElement("div");
      flow.className = "jcard-flow";
      spec.nodes.forEach((n, idx) => {
        const node = document.createElement("div");
        node.className = `jcard-node shape-${n.shape || "box"}`;
        node.textContent = n.text;
        flow.appendChild(node);
        if (idx < spec.nodes.length - 1) {
          const arr = document.createElement("span");
          arr.className = "jcard-arrow";
          const lk = (spec.links || []).find((l) => l.from === n.id);
          arr.textContent = lk && lk.label ? `── ${lk.label} ──▶` : "──▶";
          flow.appendChild(arr);
        }
      });
      card.appendChild(flow);
    } else if (spec.kind === "quiz" && Array.isArray(spec.questions)) {
      const missed = new Set();
      const scoreLine = document.createElement("div");
      scoreLine.className = "ops-desc";
      const renderQuestions = (indices) => {
        card.querySelectorAll(".jcard-quiz-q, .jcard-quiz-actions").forEach((el) => el.remove());
        let correct = 0;
        let answered = 0;
        scoreLine.textContent = `${indices.length} question(s) — select an answer.`;
        indices.forEach((qi) => {
          const q = spec.questions[qi];
          const box = document.createElement("div");
          box.className = "jcard-quiz-q";
          const prompt = document.createElement("div");
          prompt.textContent = q.text;
          const opts = document.createElement("div");
          opts.className = "jcard-quiz-opts";
          const explain = document.createElement("div");
          explain.className = "jcard-quiz-explain";
          let locked = false;
          q.options.forEach((optText) => {
            const btn = document.createElement("button");
            btn.type = "button";
            btn.className = "jcard-quiz-opt";
            btn.textContent = optText;
            btn.addEventListener("click", () => {
              if (locked) return;
              locked = true;
              answered++;
              const isOk = optText === q.answer;
              if (isOk) {
                correct++;
                missed.delete(qi);
                btn.classList.add("correct");
              } else {
                missed.add(qi);
                btn.classList.add("wrong");
              }
              explain.textContent = (isOk ? "✓ Correct. " : `✕ Answer: ${q.answer}. `) + (q.explain || "");
              scoreLine.textContent = `Score: ${correct}/${answered} answered (${indices.length} total)`;
            });
            opts.appendChild(btn);
          });
          box.appendChild(prompt);
          box.appendChild(opts);
          box.appendChild(explain);
          card.appendChild(box);
        });
        const act = document.createElement("div");
        act.className = "jcard-quiz-actions";
        const retryBtn = document.createElement("button");
        retryBtn.type = "button";
        retryBtn.className = "hud-btn-mini";
        retryBtn.textContent = "↻ RETRY MISSED";
        retryBtn.addEventListener("click", () => {
          const nextIdx = missed.size ? Array.from(missed) : spec.questions.map((_, i) => i);
          renderQuestions(nextIdx);
        });
        act.appendChild(retryBtn);
        card.appendChild(act);
      };
      card.appendChild(scoreLine);
      renderQuestions(spec.questions.map((_, i) => i));
    }
    return card;
  }

  function renderMessageContent(bodyElem, rawText) {
    const text = String(rawText || "");
    const fenceRe = /```jarvis-card\s*\n([\s\S]*?)\n```/g;
    if (!fenceRe.test(text)) {
      bodyElem.textContent = text;
      return;
    }
    fenceRe.lastIndex = 0;
    bodyElem.textContent = "";
    let last = 0;
    let m;
    while ((m = fenceRe.exec(text)) !== null) {
      const before = text.slice(last, m.index).trim();
      if (before) {
        const pre = document.createElement("div");
        pre.textContent = before;
        bodyElem.appendChild(pre);
      }
      try {
        const spec = JSON.parse(m[1]);
        bodyElem.appendChild(renderCardBlock(spec));
      } catch (err) {
        const pre = document.createElement("div");
        pre.textContent = m[0];
        bodyElem.appendChild(pre);
      }
      last = fenceRe.lastIndex;
    }
    const after = text.slice(last).trim();
    if (after) {
      const pre = document.createElement("div");
      pre.textContent = after;
      bodyElem.appendChild(pre);
    }
  }

  async function loadSkills() {
    if (!skillsList) return;
    try {
      const res = await fetch("/api/skills");
      const data = await res.json();
      const skills = data.skills || [];
      if (!skills.length) {
        skillsList.innerHTML = `<div class="ops-desc">No skills discovered.</div>`;
        return;
      }
      skillsList.innerHTML = "";
      skills.forEach((sk) => {
        const row = document.createElement("div");
        row.className = "ops-item";
        const main = document.createElement("div");
        main.className = "ops-item-main";
        const title = document.createElement("span");
        title.className = "ops-item-title";
        title.textContent = `${sk.name} (v${sk.version || "1.0"})`;
        const meta = document.createElement("span");
        meta.className = "ops-item-meta";
        meta.textContent = sk.description || "No description";
        main.appendChild(title);
        main.appendChild(meta);
        const btn = document.createElement("button");
        btn.className = "hud-btn-mini";
        btn.textContent = "USE";
        btn.addEventListener("click", () => {
          userInput.value = `/skill run ${sk.name} `;
          userInput.focus();
        });
        row.appendChild(main);
        row.appendChild(btn);
        skillsList.appendChild(row);
      });
    } catch (err) {
      skillsList.innerHTML = `<div class="ops-desc">Failed to load skills.</div>`;
    }
  }
  if (refreshSkillsBtn) refreshSkillsBtn.addEventListener("click", loadSkills);

  async function loadSchedule() {
    if (!scheduleList) return;
    try {
      const res = await fetch("/api/schedule");
      const data = await res.json();
      const tasks = data.tasks || [];
      if (!tasks.length) {
        scheduleList.innerHTML = `<div class="ops-desc">No scheduled tasks configured.</div>`;
        return;
      }
      scheduleList.innerHTML = "";
      tasks.forEach((t) => {
        const row = document.createElement("div");
        row.className = "ops-item";
        const main = document.createElement("div");
        main.className = "ops-item-main";
        const title = document.createElement("span");
        title.className = "ops-item-title";
        title.textContent = `[${t.id}] ${t.prompt}`;
        const meta = document.createElement("span");
        meta.className = "ops-item-meta";
        meta.textContent = `${t.schedule_type}: ${t.schedule_value} | status=${t.status} | next=${t.next_run || "--"}`;
        main.appendChild(title);
        main.appendChild(meta);
        const delBtn = document.createElement("button");
        delBtn.className = "hud-btn-mini danger";
        delBtn.textContent = "DELETE";
        delBtn.addEventListener("click", async () => {
          await fetch(`/api/schedule/${encodeURIComponent(t.id)}`, { method: "DELETE" });
          loadSchedule();
        });
        row.appendChild(main);
        row.appendChild(delBtn);
        scheduleList.appendChild(row);
      });
    } catch (err) {
      scheduleList.innerHTML = `<div class="ops-desc">Failed to load schedule.</div>`;
    }
  }

  if (scheduleForm) {
    scheduleForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      const prompt = schedulePrompt.value.trim();
      const stype = scheduleType.value;
      const svalue = scheduleValue.value.trim();
      if (!prompt || !svalue) return;
      const res = await fetch("/api/schedule", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ prompt, schedule_type: stype, schedule_value: svalue }),
      });
      if (res.ok) {
        schedulePrompt.value = "";
        scheduleValue.value = "";
        loadSchedule();
      } else {
        const err = await res.json().catch(() => ({}));
        alert(err.error || "Failed to create schedule");
      }
    });
  }

  async function loadTraces(query = "") {
    if (!tracesList) return;
    try {
      const qs = query ? `?q=${encodeURIComponent(query)}` : "";
      const res = await fetch(`/api/traces${qs}`);
      const data = await res.json();
      const traces = data.traces || [];
      if (!traces.length) {
        tracesList.innerHTML = `<div class="ops-desc">No matching traces recorded.</div>`;
        return;
      }
      tracesList.innerHTML = "";
      traces.forEach((tr) => {
        const row = document.createElement("div");
        row.className = "ops-item";
        const main = document.createElement("div");
        main.className = "ops-item-main";
        const title = document.createElement("span");
        title.className = "ops-item-title";
        title.textContent = `${tr.query || "(empty)"} [${tr.outcome || "ok"}]`;
        const meta = document.createElement("span");
        meta.className = "ops-item-meta";
        const preview = (tr.result || "").slice(0, 140);
        meta.textContent = `${tr.engine || "jarvis"} (${tr.model || "--"}): ${preview}`;
        main.appendChild(title);
        main.appendChild(meta);
        row.appendChild(main);
        tracesList.appendChild(row);
      });
    } catch (err) {
      tracesList.innerHTML = `<div class="ops-desc">Failed to load traces.</div>`;
    }
  }

  if (traceSearchForm) {
    traceSearchForm.addEventListener("submit", (e) => {
      e.preventDefault();
      loadTraces(traceSearchInput.value.trim());
    });
  }
  if (traceResetBtn) {
    traceResetBtn.addEventListener("click", () => {
      if (traceSearchInput) traceSearchInput.value = "";
      loadTraces("");
    });
  }

  async function loadAudit() {
    if (!auditList) return;
    try {
      const res = await fetch("/api/audit?limit=40");
      const data = await res.json();
      const entries = data.entries || [];
      if (!entries.length) {
        auditList.innerHTML = `<div class="ops-desc">No audit entries logged yet.</div>`;
        return;
      }
      auditList.innerHTML = "";
      entries.forEach((e) => {
        const row = document.createElement("div");
        row.className = "ops-item";
        const main = document.createElement("div");
        main.className = "ops-item-main";
        const title = document.createElement("span");
        title.className = "ops-item-title";
        title.textContent = `[${e.channel}] /${e.tool} ${e.args || ""}`;
        const meta = document.createElement("span");
        meta.className = "ops-item-meta";
        meta.textContent = `${e.ts || ""} → ${(e.result || "").slice(0, 140)}`;
        main.appendChild(title);
        main.appendChild(meta);
        row.appendChild(main);
        auditList.appendChild(row);
      });
    } catch (err) {
      auditList.innerHTML = `<div class="ops-desc">Failed to load audit log.</div>`;
    }
  }
  if (refreshAuditBtn) refreshAuditBtn.addEventListener("click", loadAudit);

  async function loadDeflockPanel(query = "", vendor = "") {
    if (!deflockResultsList) return;
    try {
      const [statsRes, searchRes] = await Promise.all([
        fetch("/api/deflock/stats"),
        fetch(
          `/api/deflock/search?q=${encodeURIComponent(query)}&manufacturer=${encodeURIComponent(vendor)}&limit=25`
        ),
      ]);
      if (statsRes.ok && deflockStatsLine) {
        const st = await statsRes.json();
        const synced = st.last_synced_iso ? st.last_synced_iso.slice(0, 16).replace("T", " ") + "Z" : "never";
        deflockStatsLine.textContent = `Indexed: ${Number(st.total_cameras || 0).toLocaleString()} cameras · Last sync: ${synced}`;
      }
      if (!searchRes.ok) {
        deflockResultsList.innerHTML = `<div class="ops-desc">DeFlock search failed.</div>`;
        return;
      }
      const data = await searchRes.json();
      const cams = data.cameras || [];
      if (!cams.length) {
        deflockResultsList.innerHTML = `<div class="ops-desc">No matching ALPR cameras. Click SYNC FEED or open the full map to fetch/import data.</div>`;
        return;
      }
      deflockResultsList.innerHTML = "";
      cams.forEach((cam) => {
        const row = document.createElement("div");
        row.className = "ops-item";
        const main = document.createElement("div");
        main.className = "ops-item-main";
        const title = document.createElement("span");
        title.className = "ops-item-title";
        title.textContent = `${cam.manufacturer || "ALPR Camera"} [${cam.id}]`;
        const meta = document.createElement("span");
        meta.className = "ops-item-meta";
        const loc = [cam.street, cam.city, cam.state].filter(Boolean).join(", ");
        const dir = cam.direction_deg !== null && cam.direction_deg !== undefined
          ? ` · ${Math.round(cam.direction_deg)}° ${cam.direction_cardinal || ""}`
          : "";
        meta.textContent = `${Number(cam.lat).toFixed(5)}, ${Number(cam.lon).toFixed(5)}${dir}${loc ? " · " + loc : ""}${cam.operator ? " · op=" + cam.operator : ""}`;
        main.appendChild(title);
        main.appendChild(meta);
        const link = document.createElement("a");
        link.className = "hud-btn-mini";
        link.style.textDecoration = "none";
        link.href = "/deflock";
        link.textContent = "MAP";
        row.appendChild(main);
        row.appendChild(link);
        deflockResultsList.appendChild(row);
      });
    } catch (err) {
      deflockResultsList.innerHTML = `<div class="ops-desc">Failed to load DeFlock database.</div>`;
    }
  }

  if (deflockSearchForm) {
    deflockSearchForm.addEventListener("submit", (e) => {
      e.preventDefault();
      loadDeflockPanel(
        deflockQueryInput ? deflockQueryInput.value.trim() : "",
        deflockVendorInput ? deflockVendorInput.value.trim() : ""
      );
    });
  }

  if (deflockSyncBtn) {
    deflockSyncBtn.addEventListener("click", async () => {
      deflockSyncBtn.disabled = true;
      deflockSyncBtn.textContent = "SYNCING...";
      try {
        const res = await fetch("/api/deflock/update", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ source: "geojson" }),
        });
        const data = await res.json();
        if (!res.ok || !data.success) {
          alert(data.error || "DeFlock sync failed. Open the full map to use FETCH VIEW or IMPORT.");
        }
        await loadDeflockPanel(
          deflockQueryInput ? deflockQueryInput.value.trim() : "",
          deflockVendorInput ? deflockVendorInput.value.trim() : ""
        );
      } catch (err) {
        alert(`DeFlock sync error: ${err.message}`);
      } finally {
        deflockSyncBtn.disabled = false;
        deflockSyncBtn.textContent = "↻ SYNC FEED";
      }
    });
  }

  async function loadPairStatus() {
    if (!pairStatusBadge) return;
    try {
      const res = await fetch("/api/pair");
      const data = await res.json();
      if (!res.ok) {
        pairStatusBadge.textContent = data.error || "RESTRICTED";
        pairStatusBadge.className = "stat-badge";
        return;
      }
      pairStatusBadge.textContent = data.paired ? "PAIRED" : "NOT PAIRED";
      pairStatusBadge.className = `stat-badge ${data.paired ? "green" : ""}`;
      if (!data.paired && pairTokenBox) pairTokenBox.classList.add("hidden");
    } catch (err) {
      pairStatusBadge.textContent = "UNAVAILABLE";
    }
  }

  if (pairCreateBtn) {
    pairCreateBtn.addEventListener("click", async () => {
      const res = await fetch("/api/pair", { method: "POST" });
      const data = await res.json();
      if (res.ok && data.token) {
        pairHeaderName.textContent = data.header || "X-Jarvis-Phone";
        pairTokenValue.textContent = data.token;
        pairTokenBox.classList.remove("hidden");
        loadPairStatus();
      } else {
        alert(data.error || "Pairing is restricted to localhost");
      }
    });
  }

  if (pairDeleteBtn) {
    pairDeleteBtn.addEventListener("click", async () => {
      const res = await fetch("/api/pair", { method: "DELETE" });
      if (res.ok) {
        pairTokenBox.classList.add("hidden");
        pairTokenValue.textContent = "--";
        loadPairStatus();
      }
    });
  }

  if (pairCopyBtn) {
    pairCopyBtn.addEventListener("click", () => {
      if (navigator.clipboard && pairTokenValue.textContent) {
        navigator.clipboard.writeText(pairTokenValue.textContent).catch(() => {});
      }
    });
  }

  async function loadDossier() {
    try {
      const [notesRes, factsRes, ctxRes] = await Promise.all([
        fetch("/api/notes"),
        fetch("/api/facts"),
        fetch("/api/context"),
      ]);
      if (notesRes.ok && notesList) {
        const nd = await notesRes.json();
        notesList.innerHTML = "";
        (nd.notes || []).slice(-10).reverse().forEach((n) => {
          const item = document.createElement("div");
          item.className = "ops-item";
          item.textContent = `[#${n.id}] ${n.content}`;
          notesList.appendChild(item);
        });
      }
      if (factsRes.ok && factsList) {
        const fd = await factsRes.json();
        factsList.innerHTML = "";
        Object.entries(fd.facts || {}).forEach(([k, v]) => {
          const item = document.createElement("div");
          item.className = "ops-item";
          item.textContent = `${k}: ${v}`;
          factsList.appendChild(item);
        });
      }
      if (ctxRes.ok && contextTextarea) {
        const cd = await ctxRes.json();
        contextTextarea.value = cd.context || "";
      }
    } catch (err) {}
  }

  if (noteForm) {
    noteForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      const content = noteInput.value.trim();
      if (!content) return;
      const res = await fetch("/api/notes", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ content }),
      });
      if (res.ok) {
        noteInput.value = "";
        loadDossier();
      }
    });
  }

  if (factForm) {
    factForm.addEventListener("submit", async (e) => {
      e.preventDefault();
      const key = factKeyInput.value.trim();
      const value = factValInput.value.trim();
      if (!key || !value) return;
      const res = await fetch("/api/facts", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ key, value }),
      });
      if (res.ok) {
        factKeyInput.value = "";
        factValInput.value = "";
        loadDossier();
        refreshStatus();
      }
    });
  }

  if (contextRefreshBtn) contextRefreshBtn.addEventListener("click", loadDossier);
  if (contextSaveBtn && contextTextarea) {
    contextSaveBtn.addEventListener("click", async () => {
      const entry = contextTextarea.value.trim();
      if (!entry) return;
      await fetch("/api/context", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ entry, replace: true }),
      });
      loadDossier();
    });
  }

  // ── Voice Output (SpeechSynthesis) ────────────────────────
  function speakText(text) {
    if (!voiceEnabled || !window.speechSynthesis) return;
    window.speechSynthesis.cancel();

    const clean = text.replace(/[*_#`]/g, "").replace(/\[.*?\]/g, "");
    const utterance = new SpeechSynthesisUtterance(clean);

    const voices = window.speechSynthesis.getVoices();
    const britishVoice = voices.find((v) => v.lang.includes("en-GB") || v.name.includes("Daniel") || v.name.includes("Oliver"));
    if (britishVoice) {
      utterance.voice = britishVoice;
    }
    utterance.rate = 1.0;
    utterance.pitch = 0.95;
    utterance.onstart = () => updatePresence({ state: "speaking" });
    utterance.onend = () => updatePresence({ state: isListening ? "listening" : "idle" });
    window.speechSynthesis.speak(utterance);
  }

  voiceToggleBtn.addEventListener("click", () => {
    voiceEnabled = !voiceEnabled;
    voiceLabel.textContent = voiceEnabled ? "VOICE ON" : "VOICE OFF";
    voiceToggleBtn.style.opacity = voiceEnabled ? "1" : "0.5";
    if (!voiceEnabled && window.speechSynthesis) {
      window.speechSynthesis.cancel();
    }
  });

  // ── Vocal Input & Hands-Free Protocol ─────────────────────
  const SpeechRecognition = window.SpeechRecognition || window.webkitSpeechRecognition;
  let recognition = null;
  let isListening = false;

  if (SpeechRecognition) {
    recognition = new SpeechRecognition();
    recognition.continuous = true;
    recognition.interimResults = true;
    recognition.lang = "en-US";

    recognition.onstart = () => {
      isListening = true;
      if (micBtn) micBtn.classList.add("recording");
      userInput.placeholder = "Listening to vocal directive...";
      updatePresence({ state: "listening" });
    };

    recognition.onresult = (event) => {
      let finalTranscript = "";
      for (let i = event.resultIndex; i < event.results.length; i++) {
        const item = event.results[i];
        if (item.isFinal) {
          finalTranscript += item[0].transcript;
        } else {
          userInput.value = item[0].transcript;
        }
      }

      if (finalTranscript.trim()) {
        let clean = finalTranscript.trim();
        if (clean.toLowerCase().startsWith("jarvis") || clean.toLowerCase().startsWith("hey jarvis")) {
          clean = clean.replace(/^(?:hey\s+)?jarvis[,;]?\s*/i, "");
        }
        userInput.value = clean;
        userInput.style.height = `${Math.min(userInput.scrollHeight, 140)}px`;
        if (clean && !isProcessing) {
          chatForm.dispatchEvent(new Event("submit"));
        }
      }
    };

    recognition.onerror = (event) => {
      if (event.error !== "no-speech") {
        console.warn("Speech recognition notice:", event.error);
      }
    };

    recognition.onend = () => {
      if (handsFreeActive) {
        try {
          recognition.start();
        } catch (e) {}
      } else {
        stopListening();
      }
    };
  }

  function stopListening() {
    isListening = false;
    if (micBtn) micBtn.classList.remove("recording");
    userInput.placeholder = "Address J.A.R.V.I.S. naturally or execute /command...";
    updatePresence({ state: "idle" });
  }

  if (micBtn) {
    micBtn.addEventListener("click", () => {
      if (!recognition) {
        alert("Speech-to-text recognition is supported in Chrome, Safari, and Edge. Please verify microphone permissions.");
        return;
      }
      if (isListening) {
        recognition.stop();
        stopListening();
      } else {
        try { recognition.start(); } catch (err) {}
      }
    });
  }

  if (handsFreeBtn) {
    handsFreeBtn.addEventListener("click", () => {
      if (!recognition) {
        alert("Vocal recognition API not detected.");
        return;
      }
      handsFreeActive = !handsFreeActive;
      handsFreeLabel.textContent = handsFreeActive ? "HANDS-FREE ON" : "HANDS-FREE OFF";
      handsFreeBtn.classList.toggle("active-pulse", handsFreeActive);

      if (handsFreeActive) {
        try { recognition.start(); } catch (e) {}
        logSensor("Vocal Subsystem: Hands-Free Continuous Listening Mode Engaged.");
      } else {
        recognition.stop();
        stopListening();
        logSensor("Vocal Subsystem: Hands-Free Mode Disengaged.");
      }
    });
  }

  // ── Tactical Sensor Matrix & Computer Vision ──────────────
  sensorToggleBtn.addEventListener("click", async () => {
    const isHidden = sensorHudPanel.classList.toggle("hidden");
    if (!isHidden) {
      sensorToggleBtn.classList.add("active-pulse");
      await startCameraVision();
    } else {
      sensorToggleBtn.classList.remove("active-pulse");
      stopCameraVision();
    }
  });

  async function startCameraVision() {
    try {
      cameraStream = await navigator.mediaDevices.getUserMedia({
        video: { width: { ideal: 640 }, height: { ideal: 480 } },
        audio: false,
      });
      sensorVideo.srcObject = cameraStream;
      cameraStatusBadge.textContent = "FEED: 640x480 ACTIVE";
      cameraStatusBadge.style.color = "var(--cyan-primary)";
      logSensor("Optical Hardware: Built-in Camera feed established.");

      sensorVideo.onloadedmetadata = () => {
        sensorOverlay.width = sensorVideo.videoWidth || 640;
        sensorOverlay.height = sensorVideo.videoHeight || 480;
        startVisionTrackingLoop();
      };
    } catch (err) {
      cameraStatusBadge.textContent = "FEED: PERMISSION DENIED";
      cameraStatusBadge.style.color = "#ff6b6b";
      logSensor(`Camera hardware fault: ${err.message}`);
    }
  }

  function stopCameraVision() {
    if (visionLoopId) cancelAnimationFrame(visionLoopId);
    if (cameraStream) {
      cameraStream.getTracks().forEach((t) => t.stop());
      cameraStream = null;
    }
    const ctx = sensorOverlay.getContext("2d");
    ctx.clearRect(0, 0, sensorOverlay.width, sensorOverlay.height);
    logSensor("Optical Hardware: Visual feed suspended.");
  }

  let reticleAngle = 0;
  function startVisionTrackingLoop() {
    const ctx = sensorOverlay.getContext("2d");
    const width = sensorOverlay.width;
    const height = sensorOverlay.height;

    const procCanvas = document.createElement("canvas");
    procCanvas.width = 160;
    procCanvas.height = 120;
    const procCtx = procCanvas.getContext("2d");

    function renderFrame() {
      ctx.clearRect(0, 0, width, height);
      reticleAngle += 0.03;

      procCtx.drawImage(sensorVideo, 0, 0, 160, 120);
      const currentData = procCtx.getImageData(0, 0, 160, 120);
      let motionPixels = 0;
      let sumX = 0;
      let sumY = 0;

      if (prevFrameData) {
        const cur = currentData.data;
        const prev = prevFrameData.data;
        for (let i = 0; i < cur.length; i += 4) {
          const lumCur = 0.299 * cur[i] + 0.587 * cur[i + 1] + 0.114 * cur[i + 2];
          const lumPrev = 0.299 * prev[i] + 0.587 * prev[i + 1] + 0.114 * prev[i + 2];
          if (Math.abs(lumCur - lumPrev) > 30) {
            motionPixels++;
            const pixelIndex = i / 4;
            sumX += pixelIndex % 160;
            sumY += Math.floor(pixelIndex / 160);
          }
        }
      }
      prevFrameData = currentData;

      const motionRatio = motionPixels / (160 * 120);
      if (motionRatio > 0.03) {
        motionStatusBadge.textContent = `MOTION: DELTA ${(motionRatio * 100).toFixed(1)}%`;
        motionStatusBadge.className = "stat-badge cyan";

        const normX = (sumX / motionPixels) / 160 * width;
        const normY = (sumY / motionPixels) / 160 * height;

        ctx.strokeStyle = "rgba(0, 247, 255, 0.85)";
        ctx.lineWidth = 2;
        const bSize = 80;
        ctx.strokeRect(normX - bSize / 2, normY - bSize / 2, bSize, bSize);
        ctx.fillStyle = "rgba(0, 247, 255, 0.9)";
        ctx.font = "10px JetBrains Mono";
        ctx.fillText(`MOTION LOCK [${Math.round(normX)}, ${Math.round(normY)}]`, normX - bSize / 2, normY - bSize / 2 - 6);
      } else {
        motionStatusBadge.textContent = "MOTION: QUIESCENT";
        motionStatusBadge.className = "stat-badge green";
      }

      const faceX = width / 2;
      const faceY = height / 2 - 20;
      const radius = 65;

      ctx.save();
      ctx.translate(faceX, faceY);
      ctx.rotate(reticleAngle);
      ctx.beginPath();
      ctx.arc(0, 0, radius, 0, Math.PI * 1.5);
      ctx.strokeStyle = "rgba(0, 247, 255, 0.7)";
      ctx.lineWidth = 1.5;
      ctx.stroke();

      ctx.rotate(-reticleAngle * 2);
      ctx.beginPath();
      ctx.arc(0, 0, radius - 15, Math.PI * 0.5, Math.PI * 1.8);
      ctx.strokeStyle = "rgba(24, 119, 242, 0.8)";
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.restore();

      ctx.fillStyle = "rgba(0, 247, 255, 0.95)";
      ctx.font = "11px Orbitron, sans-serif";
      ctx.fillText("BIOMETRIC LOCK: TYLER CELOTTA", faceX - 95, faceY + radius + 22);
      ctx.font = "9px JetBrains Mono";
      ctx.fillStyle = "rgba(46, 213, 115, 0.9)";
      ctx.fillText("CLEARANCE: ALPHA-1 // MATCH: 98.7%", faceX - 85, faceY + radius + 36);

      visionLoopId = requestAnimationFrame(renderFrame);
    }

    visionLoopId = requestAnimationFrame(renderFrame);
  }

  scanSectorBtn.addEventListener("click", async () => {
    logSensor("Directing Sector Scan to neural vision model...");
    scanSectorBtn.disabled = true;

    const canvas = document.createElement("canvas");
    canvas.width = 640;
    canvas.height = 480;
    const ctx = canvas.getContext("2d");
    ctx.drawImage(sensorVideo, 0, 0, 640, 480);
    const b64 = canvas.toDataURL("image/jpeg", 0.85);

    try {
      const res = await fetch("/api/vision/analyze", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ image: b64, prompt: "List prominent objects in workspace." }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Scan failed");
      logSensor(`Objects Cataloged: ${(data.objects || []).map((o) => o.label).join(", ")}`);
      appendMessage("assistant", `Sector scan verified, ${userTitle}. Telemetry:\n\n${data.analysis}`);
      if (voiceEnabled) speakText("Sector scan verified. Objects cataloged and synchronized.");
    } catch (err) {
      logSensor(`Scan fault: ${err.message}`);
    } finally {
      scanSectorBtn.disabled = false;
    }
  });

  enrollBioBtn.addEventListener("click", async () => {
    logSensor("Capturing biometric portrait for Tyler Celotta...");
    const canvas = document.createElement("canvas");
    canvas.width = 640;
    canvas.height = 480;
    const ctx = canvas.getContext("2d");
    ctx.drawImage(sensorVideo, 0, 0, 640, 480);
    const b64 = canvas.toDataURL("image/jpeg", 0.9);

    try {
      const res = await fetch("/api/vision/enroll", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ image: b64 }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Enroll failed");
      logSensor(`Biometric profile updated: Ref ${data.enrolled_id}. Total vectors: ${data.total_references}`);
      alert(`Biometric portrait enrolled successfully for Tyler Celotta (Total references: ${data.total_references}).`);
    } catch (err) {
      logSensor(`Biometric enrollment fault: ${err.message}`);
    }
  });

  screenScanBtn.addEventListener("click", async () => {
    logSensor("Analyzing macOS display screen...");
    try {
      const res = await fetch("/api/vision/analyze", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ prompt: "Analyze display screen content and highlight notable code or errors." }),
      });
      const data = await res.json();
      if (!res.ok) throw new Error(data.error || "Screen scan failed");
      appendMessage("assistant", `Display analysis ready, ${userTitle}:\n\n${data.analysis}`);
      if (voiceEnabled) speakText("Display analysis complete.");
    } catch (err) {
      logSensor(`Screen inspection fault: ${err.message}`);
    }
  });

  // ── Clear Conversation ────────────────────────────────────
  clearBtn.addEventListener("click", async () => {
    if (!confirm("Reset conversational buffer? Long-term memory persists.")) return;
    try {
      await fetch("/api/clear", { method: "POST" });
      messageFeed.innerHTML = "";
      appendMessage("assistant", `Conversation history cleared, ${userTitle}. My long-term memory remains intact.`);
      refreshStatus();
    } catch (err) {
      alert("Failed to clear session.");
    }
  });

  // ── Quick Command Pills ───────────────────────────────────
  pillBtns.forEach((btn) => {
    btn.addEventListener("click", () => {
      const cmd = btn.getAttribute("data-cmd");
      if (cmd.endsWith(" ")) {
        userInput.value = cmd;
        userInput.focus();
      } else {
        userInput.value = cmd;
        chatForm.dispatchEvent(new Event("submit"));
      }
    });
  });

  // ── Chat Form Submit & SSE Stream ─────────────────────────
  chatForm.addEventListener("submit", async (e) => {
    e.preventDefault();
    const text = userInput.value.trim();
    if (!text || isProcessing) return;

    isProcessing = true;
    userInput.value = "";
    userInput.style.height = "auto";
    sendBtn.disabled = true;
    typingIndicator.classList.remove("hidden");
    updatePresence({ state: "thinking" });

    appendMessage("user", text);
    scrollToBottom();

    const isCommand = text.startsWith("/");
    const cardType = isCommand ? "command" : "assistant";
    const senderName = isCommand ? "DIRECTIVE EXECUTION" : "J.A.R.V.I.S.";
    const { card, bodyElem } = createMessageCard(cardType, senderName);
    messageFeed.appendChild(card);

    let fullResponse = "";

    try {
      const response = await fetch("/api/chat/stream", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ message: text }),
      });

      if (!response.ok) {
        const errBody = await response.json().catch(() => ({}));
        throw new Error(errBody.error || `Server returned status ${response.status}`);
      }

      const reader = response.body.getReader();
      const decoder = new TextDecoder();
      let buffer = "";

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;

        buffer += decoder.decode(value, { stream: true });
        const lines = buffer.split("\n\n");
        buffer = lines.pop();

        for (const line of lines) {
          if (line.startsWith("data: ")) {
            try {
              const data = JSON.parse(line.substring(6));
              if (data.token) {
                fullResponse += data.token;
                bodyElem.textContent = fullResponse;
                scrollToBottom();
              }
              if (data.error) {
                bodyElem.textContent = `⚠ ${data.error}`;
              }
              if (Array.isArray(data.pending_confirmations)) {
                await refreshPendingConfirmations(data.pending_confirmations);
              }
            } catch (jsonErr) {}
          }
        }
      }

      if (fullResponse) renderMessageContent(bodyElem, fullResponse);
      if (voiceEnabled && fullResponse) {
        speakText(fullResponse);
      } else {
        updatePresence({ state: isListening ? "listening" : "idle" });
      }
    } catch (err) {
      bodyElem.textContent = `⚠ Communication failure: ${err.message}`;
      updatePresence({ state: "idle" });
    } finally {
      isProcessing = false;
      sendBtn.disabled = false;
      typingIndicator.classList.add("hidden");
      refreshStatus();
      scrollToBottom();
      userInput.focus();
    }
  });

  // ── Message Rendering Helpers ─────────────────────────────
  function createMessageCard(type, senderName) {
    const card = document.createElement("div");
    card.className = `message-card ${type}`;

    const header = document.createElement("div");
    header.className = "message-header";

    const sender = document.createElement("span");
    sender.className = "sender";
    sender.textContent = senderName;

    const timestamp = document.createElement("span");
    timestamp.className = "timestamp";
    timestamp.textContent = new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });

    header.appendChild(sender);
    header.appendChild(timestamp);

    const bodyElem = document.createElement("div");
    bodyElem.className = "message-body";

    card.appendChild(header);
    card.appendChild(bodyElem);

    return { card, bodyElem };
  }

  function appendMessage(type, content) {
    const senderName = type === "user" ? userTitle.toUpperCase() : "J.A.R.V.I.S.";
    const { card, bodyElem } = createMessageCard(type, senderName);
    renderMessageContent(bodyElem, content);
    messageFeed.appendChild(card);
    scrollToBottom();
  }

  function scrollToBottom() {
    chatViewport.scrollTop = chatViewport.scrollHeight;
  }

  // ── Boot Sequence ─────────────────────────────────────────
  Promise.all([refreshStatus(), refreshHealth(), refreshProviders(), refreshPendingConfirmations()]).then(() => {
    renderInitialGreeting();
  });
});
