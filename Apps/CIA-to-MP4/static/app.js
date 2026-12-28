"use strict";

const state = {
  source: null,
  selectedIndices: new Set(),
  jobs: new Map(),
  eventSources: new Map(),
  isMacOS: false,
};

const el = (id) => document.getElementById(id);

function escapeHtml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function fmtBytes(bytes) {
  let val = Number(bytes) || 0;
  const units = ["B", "KB", "MB", "GB", "TB"];
  let idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx += 1;
  }
  return idx === 0 ? `${Math.round(val)} B` : `${val.toFixed(1)} ${units[idx]}`;
}

function fmtDuration(seconds) {
  const s = Number(seconds) || 0;
  if (s <= 0) return "";
  const total = Math.round(s);
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const sec = total % 60;
  if (h > 0) return `${h}:${String(m).padStart(2, "0")}:${String(sec).padStart(2, "0")}`;
  return `${m}:${String(sec).padStart(2, "0")}`;
}

function showAlert(message, kind = "error") {
  const box = el("alert-box");
  box.textContent = message;
  box.className = "alert";
  if (kind === "info") box.classList.add("alert-info");
  if (kind === "warn") box.classList.add("alert-warn");
}

function clearAlert() {
  const box = el("alert-box");
  box.classList.add("hidden");
  box.textContent = "";
}

async function checkHealth() {
  try {
    const res = await fetch("/api/health");
    const data = await res.json();
    const badge = el("ffmpeg-badge");
    if (data.ok) {
      badge.textContent = "FFmpeg Ready";
      badge.title = data.ffmpeg_version;
      badge.className = "badge badge-ok";
    } else {
      badge.textContent = "FFmpeg Missing";
      badge.title = data.ffmpeg_version;
      badge.className = "badge badge-err";
      showAlert(data.ffmpeg_version || "FFmpeg was not found.", "error");
    }
    state.isMacOS = Boolean(data.is_macos);
    if (state.isMacOS) {
      el("pick-local-btn").classList.remove("hidden");
    }
    el("output-dir-label").textContent = data.output_dir || "";
    if (data.decryption) renderDecryptionStatus(data.decryption);
  } catch (err) {
    showAlert("Could not connect to the local server.", "error");
  }
}

function renderDecryptionStatus(dec) {
  const kr = dec.keyring || {};
  const badge = el("keys-badge");
  const pill = el("keys-summary-pill");
  const statusText = el("keys-status-text");
  const removeBtn = el("remove-aes-keys-btn");
  const emuHint = el("keys-emu-hint");

  if (kr.loaded && kr.can_decrypt_cia && kr.can_decrypt_ncch) {
    badge.textContent = "Decrypt Ready";
    badge.className = "badge badge-ok";
    pill.textContent = "Ready";
    pill.className = "pill pill-ok";
  } else if (kr.loaded) {
    badge.textContent = "Keys Partial";
    badge.className = "badge badge-muted";
    pill.textContent = "Partial";
    pill.className = "pill pill-warn";
  } else {
    badge.textContent = "No Decrypt Keys";
    badge.className = "badge badge-muted";
    pill.textContent = "No Keys";
    pill.className = "pill";
  }

  const lines = [];
  if (kr.source_path) {
    lines.push(`aes_keys.txt: ${kr.source_path} (slots: ${(kr.slots_key_x || []).join(", ") || "none"}, common: ${(kr.common_keys_available || []).join(",") || "none"})`);
  } else {
    lines.push("aes_keys.txt: not found (auto-checks keys/, Azahar, Citra, Lime3DS sysdata/)");
  }
  if (kr.seeddb_path) {
    lines.push(`seeddb.bin: ${kr.seeddb_path} (${kr.seed_count} seeds)`);
  }
  statusText.textContent = lines.join(" • ");

  const isLocalKey = Boolean(kr.source_path && dec.keys_dir && kr.source_path.startsWith(dec.keys_dir));
  removeBtn.classList.toggle("hidden", !isLocalKey);

  const emus = dec.emulators || [];
  if (emus.length) {
    emuHint.textContent = "Detected emulators: " + emus.map((e) => `${e.name} (aes_keys: ${e.has_aes_keys ? "yes" : "no"})`).join(", ");
  } else {
    emuHint.textContent = dec.ctrtool_installed
      ? "ctrtool detected on PATH."
      : "No 3DS emulator sysdata folder detected yet — you can import aes_keys.txt directly above.";
  }
}

async function uploadKeyFile(file) {
  if (!file) return;
  clearAlert();
  const fd = new FormData();
  fd.append("file", file);
  try {
    const res = await fetch("/api/keys/upload", { method: "POST", body: fd });
    const data = await res.json();
    if (!res.ok) {
      showAlert(data.error || "Failed to import key file.", "error");
      return;
    }
    renderDecryptionStatus(data);
    showAlert(`Imported ${file.name}. Try dropping your encrypted .cia file again!`, "info");
  } catch {
    showAlert("Failed to upload key file.");
  }
}

function renderSource(source) {
  state.source = source;
  state.selectedIndices = new Set();

  el("inspect-card").classList.remove("hidden");
  el("source-title").textContent = source.short_title || source.display_name;
  el("source-kind-pill").textContent = source.kind === "cia" ? "3DS CIA" : "VIDEO";

  const iconEl = el("source-icon");
  if (source.icon_png_base64) {
    iconEl.src = `data:image/png;base64,${source.icon_png_base64}`;
    iconEl.classList.remove("hidden");
  } else {
    iconEl.classList.add("hidden");
    iconEl.removeAttribute("src");
  }

  const metaParts = [fmtBytes(source.file_size)];
  if (source.publisher) metaParts.push(source.publisher);
  if (source.title_id) metaParts.push(`ID: ${source.title_id}`);
  if (source.kind === "cia") {
    metaParts.push(`${source.total_romfs_files} RomFS file(s)`);
  }
  el("source-details").textContent = metaParts.join(" • ");

  const warnEl = el("source-warnings");
  if (source.warnings && source.warnings.length) {
    warnEl.textContent = source.warnings.join(" ");
    warnEl.classList.remove("hidden");
  } else {
    warnEl.classList.add("hidden");
  }

  // Video list
  const videos = source.videos || [];
  const listEl = el("video-list");
  listEl.innerHTML = "";

  if (videos.length === 0) {
    el("video-list-wrap").classList.add("hidden");
    el("no-video-msg").classList.remove("hidden");
    el("convert-btn").disabled = true;
  } else {
    el("video-list-wrap").classList.remove("hidden");
    el("no-video-msg").classList.add("hidden");
    el("convert-btn").disabled = false;

    // Pre-select the largest (first) video
    state.selectedIndices.add(0);

    videos.forEach((v, idx) => {
      const subParts = [fmtBytes(v.size)];
      if (v.romfs_path && v.romfs_path !== v.name) subParts.push(v.romfs_path);
      if (v.duration_seconds) subParts.push(fmtDuration(v.duration_seconds));
      if (v.video_streams && v.video_streams.length) {
        const vs = v.video_streams[0];
        subParts.push(`${vs.codec_name} ${vs.width}×${vs.height}${vs.fps ? ` @ ${vs.fps}fps` : ""}`);
      }
      if (v.has_dual_video) subParts.push("Dual-stream 3D detected");
      else if (v.likely_stereo_sbs) subParts.push("Likely Side-by-Side 3D");

      const item = document.createElement("label");
      item.className = "video-item";
      item.innerHTML = `
        <input type="checkbox" data-idx="${idx}" ${idx === 0 ? "checked" : ""} />
        <div class="video-item-main">
          <div class="video-item-name">${escapeHtml(v.name)}</div>
          <div class="video-item-sub">${escapeHtml(subParts.join(" • "))}</div>
        </div>
      `;
      const cb = item.querySelector("input");
      cb.addEventListener("change", () => {
        if (cb.checked) state.selectedIndices.add(idx);
        else state.selectedIndices.delete(idx);
        el("convert-btn").disabled = state.selectedIndices.size === 0;
        updateToggleAllLabel();
      });
      listEl.appendChild(item);
    });
    updateToggleAllLabel();

    // Audio tracks dropdown (available on direct video probes)
    const audioField = el("audio-track-field");
    const audioSelect = el("audio-track-select");
    const firstAudio = videos[0].audio_streams || [];
    if (firstAudio.length > 1) {
      audioSelect.innerHTML = "";
      firstAudio.forEach((a, i) => {
        const opt = document.createElement("option");
        opt.value = String(i);
        const bits = [`Track ${i + 1}`, a.codec_name];
        if (a.language) bits.push(a.language.toUpperCase());
        if (a.channels) bits.push(`${a.channels}ch`);
        opt.textContent = bits.join(" • ");
        audioSelect.appendChild(opt);
      });
      audioField.classList.remove("hidden");
    } else {
      audioField.classList.add("hidden");
    }
  }

  // Non-video RomFS files
  const other = source.non_video_files || [];
  const otherDetails = el("other-files-details");
  if (other.length > 0) {
    el("other-files-summary").textContent = `Other RomFS files (${other.length})`;
    const ul = el("other-files-list");
    ul.innerHTML = other
      .map((f) => `<li><code>${escapeHtml(f.romfs_path)}</code> (${fmtBytes(f.size)})</li>`)
      .join("");
    otherDetails.classList.remove("hidden");
  } else {
    otherDetails.classList.add("hidden");
  }

  el("output-name-input").value = "";
  el("inspect-card").scrollIntoView({ behavior: "smooth", block: "nearest" });
}

function updateToggleAllLabel() {
  const total = (state.source?.videos || []).length;
  el("toggle-all-btn").classList.toggle("hidden", total <= 1);
  el("toggle-all-btn").textContent =
    state.selectedIndices.size === total ? "Select None" : "Select All";
}

function uploadFile(file) {
  if (!file) return;
  clearAlert();
  const wrap = el("upload-progress");
  const bar = el("upload-progress-bar");
  const text = el("upload-progress-text");
  wrap.classList.remove("hidden");
  bar.style.width = "0%";
  text.textContent = `Uploading ${file.name}…`;

  const formData = new FormData();
  formData.append("file", file);

  const xhr = new XMLHttpRequest();
  xhr.open("POST", "/api/upload");

  xhr.upload.addEventListener("progress", (e) => {
    if (e.lengthComputable) {
      const pct = Math.round((e.loaded / e.total) * 100);
      bar.style.width = `${pct}%`;
      text.textContent =
        pct < 100
          ? `Uploading ${file.name}… ${pct}% (${fmtBytes(e.loaded)} / ${fmtBytes(e.total)})`
          : "Inspecting archive…";
    }
  });

  xhr.addEventListener("load", () => {
    wrap.classList.add("hidden");
    let data = {};
    try {
      data = JSON.parse(xhr.responseText);
    } catch {
      showAlert("Unexpected response from server.");
      return;
    }
    if (xhr.status >= 400) {
      showAlert(data.error || "Failed to import file.", data.encrypted ? "warn" : "error");
      if (data.encrypted) el("keys-panel").open = true;
      return;
    }
    renderSource(data);
  });

  xhr.addEventListener("error", () => {
    wrap.classList.add("hidden");
    showAlert("Upload failed. Check that the local server is still running.");
  });

  xhr.send(formData);
}

async function inspectLocalPath(rawPath) {
  clearAlert();
  try {
    const res = await fetch("/api/inspect-path", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ path: rawPath }),
    });
    const data = await res.json();
    if (!res.ok) {
      showAlert(data.error || "Could not inspect file.", data.encrypted ? "warn" : "error");
      if (data.encrypted) el("keys-panel").open = true;
      return;
    }
    renderSource(data);
  } catch (err) {
    showAlert("Failed to inspect path.");
  }
}

async function pickLocalFile() {
  clearAlert();
  const btn = el("pick-local-btn");
  btn.disabled = true;
  try {
    const res = await fetch("/api/pick-file", { method: "POST" });
    const data = await res.json();
    if (data.cancelled) return;
    if (!res.ok) {
      showAlert(data.error || "Could not open file picker.", data.encrypted ? "warn" : "error");
      return;
    }
    renderSource(data);
  } catch {
    showAlert("Could not open Finder file picker.");
  } finally {
    btn.disabled = false;
  }
}

async function startConversion() {
  if (!state.source || state.selectedIndices.size === 0) return;
  clearAlert();
  const btn = el("convert-btn");
  btn.disabled = true;

  const payload = {
    source_id: state.source.source_id,
    video_indices: Array.from(state.selectedIndices).sort((a, b) => a - b),
    quality: el("quality-select").value,
    stereo_mode: el("stereo-select").value,
    audio_track: Number(el("audio-track-select").value || 0),
    output_name: el("output-name-input").value.trim(),
  };

  try {
    const res = await fetch("/api/convert", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });
    const job = await res.json();
    if (!res.ok) {
      showAlert(job.error || "Could not start conversion.");
      return;
    }
    upsertJob(job);
    subscribeToJob(job.job_id);
    el("jobs-card").scrollIntoView({ behavior: "smooth", block: "nearest" });
  } catch {
    showAlert("Failed to start conversion.");
  } finally {
    btn.disabled = state.selectedIndices.size === 0;
  }
}

function subscribeToJob(jobId) {
  if (state.eventSources.has(jobId)) return;
  const es = new EventSource(`/api/jobs/${jobId}/events`);
  state.eventSources.set(jobId, es);

  es.onmessage = (event) => {
    try {
      const job = JSON.parse(event.data);
      if (job.error === "Job not found") {
        es.close();
        state.eventSources.delete(jobId);
        return;
      }
      upsertJob(job);
      if (["done", "error", "cancelled"].includes(job.status)) {
        es.close();
        state.eventSources.delete(jobId);
        if (job.status === "done") loadOutputs();
      }
    } catch {
      // ignore malformed event
    }
  };

  es.onerror = () => {
    es.close();
    state.eventSources.delete(jobId);
  };
}

function upsertJob(job) {
  state.jobs.set(job.job_id, job);
  renderJobs();
}

function renderJobs() {
  const card = el("jobs-card");
  const list = el("jobs-list");
  const jobs = Array.from(state.jobs.values()).sort((a, b) => b.created_at - a.created_at);

  if (jobs.length === 0) {
    card.classList.add("hidden");
    return;
  }
  card.classList.remove("hidden");
  list.innerHTML = "";

  jobs.forEach((job) => {
    const running = !["done", "error", "cancelled"].includes(job.status);
    const barClass = job.status === "done" ? "done" : job.status === "error" ? "error" : "";
    const pct = Math.max(0, Math.min(100, Number(job.percent) || 0));

    const div = document.createElement("div");
    div.className = "job-card";

    let outputsHtml = "";
    if (job.outputs && job.outputs.length) {
      outputsHtml = `<div class="job-outputs">` +
        job.outputs.map((o) => `
          <button class="btn btn-secondary btn-sm" data-play="${escapeHtml(o.filename)}">▶ Preview ${escapeHtml(o.filename)}</button>
          <a class="btn btn-primary btn-sm" href="${escapeHtml(o.download_url)}?download=1">Download MP4</a>
          ${state.isMacOS ? `<button class="btn btn-ghost btn-sm" data-reveal="${escapeHtml(o.filename)}">Reveal in Finder</button>` : ""}
        `).join("") +
      `</div>`;
    }

    div.innerHTML = `
      <div class="job-top">
        <div class="job-title">${escapeHtml(job.source_name)}</div>
        <div>
          ${running ? `<button class="btn btn-danger btn-sm" data-cancel="${escapeHtml(job.job_id)}">Cancel</button>` : `<span class="pill">${escapeHtml(job.status)}</span>`}
        </div>
      </div>
      <div class="progress-track">
        <div class="progress-fill ${barClass}" style="width: ${pct}%"></div>
      </div>
      <div class="job-meta">
        <span>${escapeHtml(job.stage || "")}</span>
        <span>${escapeHtml(job.detail || `${pct.toFixed(1)}%`)}</span>
      </div>
      ${job.error && job.status === "error" ? `<div class="warnings">${escapeHtml(job.error)}</div>` : ""}
      ${outputsHtml}
    `;

    const cancelBtn = div.querySelector("[data-cancel]");
    if (cancelBtn) {
      cancelBtn.addEventListener("click", async () => {
        cancelBtn.disabled = true;
        await fetch(`/api/jobs/${job.job_id}/cancel`, { method: "POST" });
      });
    }
    div.querySelectorAll("[data-play]").forEach((b) => {
      b.addEventListener("click", () => openPreview(b.getAttribute("data-play")));
    });
    div.querySelectorAll("[data-reveal]").forEach((b) => {
      b.addEventListener("click", () => revealInFinder(b.getAttribute("data-reveal")));
    });
    list.appendChild(div);
  });
}

async function loadJobs() {
  try {
    const res = await fetch("/api/jobs");
    const data = await res.json();
    (data.jobs || []).forEach((job) => {
      state.jobs.set(job.job_id, job);
      if (!["done", "error", "cancelled"].includes(job.status)) {
        subscribeToJob(job.job_id);
      }
    });
    renderJobs();
  } catch {
    // ignore
  }
}

async function loadOutputs() {
  try {
    const res = await fetch("/api/outputs");
    const data = await res.json();
    const list = el("outputs-list");
    const outputs = data.outputs || [];

    if (outputs.length === 0) {
      list.innerHTML = `<p class="muted empty-state">Converted movies will appear here.</p>`;
      return;
    }

    list.innerHTML = "";
    outputs.forEach((item) => {
      const dateStr = new Date(item.modified_at * 1000).toLocaleString();
      const row = document.createElement("div");
      row.className = "output-item";
      row.innerHTML = `
        <div class="output-info">
          <div class="output-name">${escapeHtml(item.filename)}</div>
          <div class="output-sub">${escapeHtml(fmtBytes(item.size_bytes))} • ${escapeHtml(dateStr)}</div>
        </div>
        <div class="output-actions">
          <button class="btn btn-secondary btn-sm" data-play="${escapeHtml(item.filename)}">▶ Preview</button>
          <a class="btn btn-primary btn-sm" href="${escapeHtml(item.download_url)}?download=1">Download</a>
          ${state.isMacOS ? `<button class="btn btn-secondary btn-sm" data-reveal="${escapeHtml(item.filename)}">Finder</button>` : ""}
          <button class="btn btn-danger btn-sm" data-delete="${escapeHtml(item.filename)}">Delete</button>
        </div>
      `;
      row.querySelector("[data-play]").addEventListener("click", () => openPreview(item.filename));
      const rev = row.querySelector("[data-reveal]");
      if (rev) rev.addEventListener("click", () => revealInFinder(item.filename));
      row.querySelector("[data-delete]").addEventListener("click", async () => {
        if (!confirm(`Delete ${item.filename}?`)) return;
        const del = await fetch(`/api/outputs/${encodeURIComponent(item.filename)}`, { method: "DELETE" });
        if (del.ok) loadOutputs();
      });
      list.appendChild(row);
    });
  } catch {
    // ignore
  }
}

async function revealInFinder(filename = "") {
  try {
    await fetch("/api/reveal", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ filename }),
    });
  } catch {
    // ignore
  }
}

function openPreview(filename) {
  el("preview-title").textContent = filename;
  const video = el("preview-video");
  video.src = `/api/outputs/${encodeURIComponent(filename)}`;
  el("preview-modal").classList.remove("hidden");
  video.play().catch(() => {});
}

function closePreview() {
  const video = el("preview-video");
  video.pause();
  video.removeAttribute("src");
  video.load();
  el("preview-modal").classList.add("hidden");
}

function wireEvents() {
  const dz = el("dropzone");
  const fi = el("file-input");

  el("upload-btn").addEventListener("click", (e) => {
    e.stopPropagation();
    fi.value = "";
    fi.click();
  });

  el("pick-local-btn").addEventListener("click", (e) => {
    e.stopPropagation();
    pickLocalFile();
  });

  dz.addEventListener("click", () => {
    fi.value = "";
    fi.click();
  });

  dz.addEventListener("keydown", (e) => {
    if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      fi.value = "";
      fi.click();
    }
  });

  fi.addEventListener("change", () => {
    if (fi.files && fi.files[0]) uploadFile(fi.files[0]);
  });

  ["dragenter", "dragover"].forEach((evt) => {
    dz.addEventListener(evt, (e) => {
      e.preventDefault();
      dz.classList.add("dragover");
    });
  });

  ["dragleave", "drop"].forEach((evt) => {
    dz.addEventListener(evt, (e) => {
      e.preventDefault();
      dz.classList.remove("dragover");
    });
  });

  dz.addEventListener("drop", (e) => {
    const files = e.dataTransfer?.files;
    if (files && files[0]) uploadFile(files[0]);
  });

  el("path-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const val = el("path-input").value.trim();
    if (val) inspectLocalPath(val);
  });

  el("clear-source-btn").addEventListener("click", () => {
    state.source = null;
    state.selectedIndices.clear();
    el("inspect-card").classList.add("hidden");
  });

  el("toggle-all-btn").addEventListener("click", () => {
    const videos = state.source?.videos || [];
    const selectAll = state.selectedIndices.size !== videos.length;
    state.selectedIndices.clear();
    document.querySelectorAll("#video-list input[type=checkbox]").forEach((cb, idx) => {
      cb.checked = selectAll;
      if (selectAll) state.selectedIndices.add(idx);
    });
    el("convert-btn").disabled = state.selectedIndices.size === 0;
    updateToggleAllLabel();
  });

  el("convert-btn").addEventListener("click", startConversion);
  el("open-output-btn").addEventListener("click", () => revealInFinder(""));
  el("upload-aes-keys-btn").addEventListener("click", () => {
    el("aes-keys-input").value = "";
    el("aes-keys-input").click();
  });
  el("aes-keys-input").addEventListener("change", (e) => {
    if (e.target.files && e.target.files[0]) uploadKeyFile(e.target.files[0]);
  });
  el("upload-seeddb-btn").addEventListener("click", () => {
    el("seeddb-input").value = "";
    el("seeddb-input").click();
  });
  el("seeddb-input").addEventListener("change", (e) => {
    if (e.target.files && e.target.files[0]) uploadKeyFile(e.target.files[0]);
  });
  el("remove-aes-keys-btn").addEventListener("click", async () => {
    const res = await fetch("/api/keys/aes_keys.txt", { method: "DELETE" });
    if (res.ok) renderDecryptionStatus(await res.json());
  });
  el("close-modal-btn").addEventListener("click", closePreview);
  document.querySelector("#preview-modal .modal-backdrop").addEventListener("click", closePreview);
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") closePreview();
  });
}

wireEvents();
checkHealth().then(() => {
  loadJobs();
  loadOutputs();
});
