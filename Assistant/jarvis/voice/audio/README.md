# J.A.R.V.I.S. Audio & Voice Repository

This directory houses all audio files, sound effects, voice clips, and cloning references for J.A.R.V.I.S.

---

## Folder Organization

### 1. `clips/` — Custom Voice Lines & Movie Quotes
Drop pre-recorded audio clips here (`.wav`, `.mp3`, `.m4a`, `.aiff`).
* **Special Trigger Files:**
  * `startup.wav` (or `startup.mp3`) — If present, J.A.R.V.I.S. will play this authentic audio file instead of (or before) synthesized speech when booting up!
  * `greeting.wav` — Played during initial user greeting.
  * `shutdown.wav` — Played when powering down.
* **On-Demand Clips:**
  * Drop any audio line here (e.g. `at_your_service.mp3`, `sir.wav`, `shields_up.wav`).
  * Play them at any time in the terminal or web HUD using `/audio play <filename>`.

### 2. `effects/` — System Sound Effects & HUD Chimes
Contains interface auditory feedback:
* `boot.wav` — The futuristic dual-tone activation chime played when J.A.R.V.I.S. powers on.
* `pulse.wav` — Subtle processing audio cue.
* `notify.wav` — Directive completion notification.
* You can replace any of these with your own preferred sound effect files!

### 3. `reference/` — Voice Cloning & Reference Samples
If you want to train or use local voice cloning models (e.g., XTTS, Chatterbox, Piper, Bark):
* Drop 5–15 second clean `.wav` audio samples of the target voice (e.g., Paul Bettany's voice lines from the films).
* Name them clearly, such as `paul_bettany_sample1.wav`.

### 4. `generated/` — Cached & Exported Speech
Where J.A.R.V.I.S. saves synthesized audio files when you ask him to export speech or record audio.

---

## How It Works in J.A.R.V.I.S.

* **macOS Audio Engine (`afplay`):** J.A.R.V.I.S. plays audio files asynchronously through macOS's native `afplay` utility without freezing the conversation loop.
* **Text-to-Speech (`say`):** When generating new, dynamic conversational responses, J.A.R.V.I.S. synthesizes them through the British `Daniel` voice engine.
* **Microphone Voice Input (Web HUD):** On the web interface (`http://127.0.0.1:5000`), click the **🎙️ microphone button** to speak directly to J.A.R.V.I.S. using your browser's speech-to-text.
