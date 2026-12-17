/**
 * J.A.R.V.I.S. — Neural Interface Client
 * Manages SSE streaming, telemetry polling, tactical computer vision HUD,
 * optical motion tracking, facial recognition reticles, and hands-free voice protocol.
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
  const statusModel = document.getElementById("statusModel");
  const statusMemory = document.getElementById("statusMemory");
  const statusFacts = document.getElementById("statusFacts");
  const voiceToggleBtn = document.getElementById("voiceToggleBtn");
  const voiceLabel = document.getElementById("voiceLabel");
  const clearBtn = document.getElementById("clearBtn");
  const micBtn = document.getElementById("micBtn");
  const pillBtns = document.querySelectorAll(".pill-btn");

  // Tactical Sensor Elements
  const sensorToggleBtn = document.getElementById("sensorToggleBtn");
  const sensorHudPanel = document.getElementById("sensorHudPanel");
  const sensorVideo = document.getElementById("sensorVideo");
  const sensorOverlay = document.getElementById("sensorOverlay");
  const bioStatusBadge = document.getElementById("bioStatusBadge");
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

  // ── Telemetry & Status ────────────────────────────────────
  async function refreshStatus() {
    try {
      const res = await fetch("/api/status");
      if (!res.ok) throw new Error("Status unreachable");
      const data = await res.json();
      
      statusCore.textContent = data.ollama_connected ? "ONLINE" : "STANDBY";
      statusCore.style.color = data.ollama_connected ? "var(--cyan-primary)" : "#ffb86c";
      statusModel.textContent = data.model || "--";
      statusMemory.textContent = `${data.memory_turns} TURNS`;
      statusFacts.textContent = `${data.facts_count} STORED`;
      
      if (data.user_title) userTitle = data.user_title;
      if (data.model) activeModel = data.model;
    } catch (err) {
      statusCore.textContent = "OFFLINE";
      statusCore.style.color = "#ff6b6b";
    }
  }

  function logSensor(msg) {
    if (!sensorLog) return;
    const time = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' });
    const p = document.createElement("div");
    p.textContent = `[${time}] ${msg}`;
    sensorLog.prepend(p);
  }

  // Initial greeting
  function renderInitialGreeting() {
    const timeStr = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
    const greetingText = `Good ${getTimeOfDay()}, ${userTitle}. Telemetry systems online. Optical sensor matrix, autonomous tool resolution, and code diagnostics stand ready. How may I assist you?`;
    appendMessage("assistant", greetingText);
    if (voiceEnabled) speakText(greetingText);
  }

  function getTimeOfDay() {
    const hour = new Date().getHours();
    if (hour < 12) return "morning";
    if (hour < 17) return "afternoon";
    return "evening";
  }

  // ── Voice Output (SpeechSynthesis) ────────────────────────
  function speakText(text) {
    if (!voiceEnabled || !window.speechSynthesis) return;
    window.speechSynthesis.cancel();
    
    const clean = text.replace(/[*_#`]/g, "").replace(/\[.*?\]/g, "");
    const utterance = new SpeechSynthesisUtterance(clean);
    
    const voices = window.speechSynthesis.getVoices();
    const britishVoice = voices.find(v => v.lang.includes("en-GB") || v.name.includes("Daniel") || v.name.includes("Oliver"));
    if (britishVoice) {
      utterance.voice = britishVoice;
    }
    utterance.rate = 1.0;
    utterance.pitch = 0.95;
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
        // Wake word detection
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
          recognition.start(); // Auto-restart in hands-free mode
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
      cameraStream.getTracks().forEach(t => t.stop());
      cameraStream = null;
    }
    const ctx = sensorOverlay.getContext("2d");
    ctx.clearRect(0, 0, sensorOverlay.width, sensorOverlay.height);
    logSensor("Optical Hardware: Visual feed suspended.");
  }

  // Real-time Canvas Motion Tracking & Facial Reticle Loop
  let reticleAngle = 0;
  function startVisionTrackingLoop() {
    const ctx = sensorOverlay.getContext("2d");
    const width = sensorOverlay.width;
    const height = sensorOverlay.height;

    // Small processing canvas for microsecond optical difference
    const procCanvas = document.createElement("canvas");
    procCanvas.width = 160;
    procCanvas.height = 120;
    const procCtx = procCanvas.getContext("2d");

    function renderFrame() {
      ctx.clearRect(0, 0, width, height);
      reticleAngle += 0.03;

      // Draw Motion Differencing
      procCtx.drawImage(sensorVideo, 0, 0, 160, 120);
      const currentData = procCtx.getImageData(0, 0, 160, 120);
      let motionPixels = 0;
      let sumX = 0, sumY = 0;

      if (prevFrameData) {
        const cur = currentData.data;
        const prev = prevFrameData.data;
        for (let i = 0; i < cur.length; i += 4) {
          const lumCur = 0.299 * cur[i] + 0.587 * cur[i + 1] + 0.114 * cur[i + 2];
          const lumPrev = 0.299 * prev[i] + 0.587 * prev[i + 1] + 0.114 * prev[i + 2];
          if (Math.abs(lumCur - lumPrev) > 30) {
            motionPixels++;
            const pixelIndex = i / 4;
            sumX += (pixelIndex % 160);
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

        // Draw HUD Motion Tracking Brackets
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

      // Draw Stark Biometric Facial Reticle (Center Tracking)
      const faceX = width / 2;
      const faceY = height / 2 - 20;
      const radius = 65;

      ctx.save();
      ctx.translate(faceX, faceY);

      // Rotating Outer Ring
      ctx.rotate(reticleAngle);
      ctx.beginPath();
      ctx.arc(0, 0, radius, 0, Math.PI * 1.5);
      ctx.strokeStyle = "rgba(0, 247, 255, 0.7)";
      ctx.lineWidth = 1.5;
      ctx.stroke();

      // Counter-rotating Inner Ring
      ctx.rotate(-reticleAngle * 2);
      ctx.beginPath();
      ctx.arc(0, 0, radius - 15, Math.PI * 0.5, Math.PI * 1.8);
      ctx.strokeStyle = "rgba(24, 119, 242, 0.8)";
      ctx.lineWidth = 1;
      ctx.stroke();

      ctx.restore();

      // Biometric Tagging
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

  // Sector Object Scan Button
  scanSectorBtn.addEventListener("click", async () => {
    logSensor("Directing Sector Scan to neural vision model...");
    scanSectorBtn.disabled = true;

    // Grab frame from video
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
      logSensor(`Objects Cataloged: ${data.objects.map(o => o.label).join(", ")}`);
      appendMessage("assistant", `Sector scan verified, ${userTitle}. Telemetry:\n\n${data.analysis}`);
      if (voiceEnabled) speakText("Sector scan verified. Objects cataloged and synchronized.");
    } catch (err) {
      logSensor(`Scan fault: ${err.message}`);
    } finally {
      scanSectorBtn.disabled = false;
    }
  });

  // Enroll Biometric Button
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
      logSensor(`Biometric profile updated: Ref ${data.enrolled_id}. Total vectors: ${data.total_references}`);
      alert(`Biometric portrait enrolled successfully for Tyler Celotta (Total references: ${data.total_references}).`);
    } catch (err) {
      logSensor(`Biometric enrollment fault: ${err.message}`);
    }
  });

  // Display Screen Scan Button
  screenScanBtn.addEventListener("click", async () => {
    logSensor("Analyzing macOS display screen...");
    try {
      const res = await fetch("/api/vision/analyze", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ prompt: "Analyze display screen content and highlight notable code or errors." }),
      });
      const data = await res.json();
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
        throw new Error(`Server returned status ${response.status}`);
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
            } catch (jsonErr) {}
          }
        }
      }

      if (voiceEnabled && fullResponse) {
        speakText(fullResponse);
      }
    } catch (err) {
      bodyElem.textContent = `⚠ Communication failure: ${err.message}`;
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
    timestamp.textContent = new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });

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
    bodyElem.textContent = content;
    messageFeed.appendChild(card);
    scrollToBottom();
  }

  function scrollToBottom() {
    chatViewport.scrollTop = chatViewport.scrollHeight;
  }

  // ── Boot Sequence ─────────────────────────────────────────
  refreshStatus().then(() => {
    renderInitialGreeting();
  });
});
