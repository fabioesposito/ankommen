# Voice Add-on Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add browser TTS (card listening controls + Coach reply playback) and DeepSeek ASR push-to-talk for Coach input to B1 Kompass.

**Architecture:** Client-side JS handles SpeechSynthesis and MediaRecorder in `assets/js/app.js`. A CSRF-protected Phoenix endpoint `/api/transcribe` converts uploads to 16 kHz mono WAV with `ffmpeg` and calls `GermanB1.Speech` (DeepSeek `/v1/tools/asr`). CoachLive receives `transcript`/`voice_error` LiveView events.

**Tech Stack:** Elixir 1.20.5, Phoenix LiveView 1.8.3, Req 0.7 + Req.Test, ffmpeg (system CLI), browser SpeechSynthesis/MediaRecorder APIs, esbuild.

**Spec:** `docs/superpowers/specs/2026-12-19-voice-tts-stt-design.md`

## Global Constraints

- Existing app rules still apply: `:german_b1`, local-only, SQLite unchanged, DeepSeek key server-side only, never logged/rendered.
- Reuse `DEEPSEEK_API_KEY`; no new env var. DeepSeek ASR endpoint `https://api.deepseek.com/v1/tools/asr`, multipart field `file`, no language parameter.
- WAV requirements: 16-bit PCM, mono 16 kHz (via ffmpeg), ≤120 s (UI caps at 60 s), ≤8 MiB; endpoint rejects uploads > 10 MB with 413.
- TTS is browser-only; no server TTS, no audio cache, no auto-send of transcripts.
- Tests async false where env/Req.Test stubs are used; mock DeepSeek with `Req.Test`; never call the network.
- Commit after each task on worktree branch `feat/voice`; final merge to `main`.

## Review Focus

1. **Missing/blank audio uploads:** no file, empty file, garbage bytes, oversized upload → 4xx with JSON error, no ASR call, temp files removed.
2. **DeepSeek ASR failures:** missing key, 400/401/429/503/504, network error, empty/malformed text → mapped to safe JSON/error atoms, key never leaked.
3. **Card audio spoilers/wrong language:** `produce` cards expose no `data-speak` before reveal; `recognize` never speaks the English answer; `cloze` never speaks the blanked prompt.
4. **Transcript safety/UX:** multi-clip transcript appends with one space, blank transcript ignored, never auto-sends, errors clear on typing/new transcript, messages preserved on `voice_error`.
5. **Browser API gaps:** missing `speechSynthesis` hides TTS controls via `.no-speech`; missing `MediaRecorder`/`getUserMedia` hides mic button; mic permission denial shows a clear German message.

---

### Task 1: `GermanB1.Speech` DeepSeek ASR client

**Files:**
- Create: `lib/german_b1/speech.ex`
- Modify: `config/test.exs`
- Test: `test/german_b1/speech_test.exs`

**Interfaces:**
- Consumes: `Req`, `Req.Test`, env `DEEPSEEK_API_KEY`
- Produces:
  - `Speech.configured?/0 :: boolean`
  - `Speech.transcribe(wav_path :: String.t()) :: {:ok, String.t()} | {:error, :not_configured | :unauthorized | :invalid_audio | :rate_limited | :unavailable | :network | :invalid_response}`
  - `Speech.error_message/1 :: String.t()`

- [ ] **Step 1: Write failing tests** in `test/german_b1/speech_test.exs` (`async: false`, save/restore env in setup/on_exit):
  - `configured?/0` false for missing/whitespace key, true for `"sk-test"`.
  - Success: set key `"sk-secret"`, stub `Req.Test.stub(GermanB1.Speech, ...)`, assert conn host `api.deepseek.com`, method POST, path `/v1/tools/asr`, header `authorization: ["Bearer sk-secret"]`, raw multipart body contains `name="file"` and WAV bytes `"RIFF....WAVE"`, and no `language` field; return `Req.Test.json(conn, %{"request_id" => "r1", "text" => "  Guten Tag  ", "duration_ms" => 1000})`; assert `{:ok, "Guten Tag"}`.
  - Errors: missing key → `:not_configured` (no HTTP; assert via stub that sends to test pid + `refute_receive`), 400 → `:invalid_audio`, 401 → `:unauthorized`, 403 → `:unauthorized`, 429 → `:rate_limited`, 503 → `:unavailable`, 504 → `:unavailable`, 500 → `:unavailable` (or `:invalid_response` per implementation below: map any non-listed non-200 to `:invalid_response` except 401/403, 429, 503/504/5xx → `:unavailable`), 200 with empty text → `:invalid_response`, 200 with non-JSON body → `:invalid_response`, transport error via `Req.Test.transport_error(conn, :timeout)` → `:network`.
  - `error_message/1` non-empty German text for every error atom.

- [ ] **Step 2: Run test to verify it fails** — `mix test test/german_b1/speech_test.exs` → module missing.

- [ ] **Step 3: Implement `GermanB1.Speech`**
  - `config/test.exs`: `config :german_b1, GermanB1.Speech, req_options: [plug: {Req.Test, GermanB1.Speech}]`.
  - Endpoint `https://api.deepseek.com/v1/tools/asr`; read key via trimmed `System.get_env("DEEPSEEK_API_KEY")` at call time.
  - Request options: `Keyword.merge(req_options, form_multipart: [file: {File.read!(wav_path), filename: "audio.wav", content_type: "audio/wav"}], headers: [{"authorization", "Bearer #{key}"}], receive_timeout: 30_000, retry: false)`.
  - Parse `%{"text" => text}` when trimmed non-empty → `{:ok, trimmed}`; map statuses: 400 → `:invalid_audio`; 401/403 → `:unauthorized`; 429 → `:rate_limited`; 503/504 and other 5xx → `:unavailable`; other non-200 → `:invalid_response`; Req error → `:network`.
  - Messages: `not_configured` → `"Sprachaufnahme ist nicht konfiguriert. Setze DEEPSEEK_API_KEY in deiner .env-Datei und starte die App neu."`; `unauthorized` → `"Der DeepSeek-Schlüssel wurde nicht akzeptiert. Prüfe DEEPSEEK_API_KEY."`; `invalid_audio` → `"Die Aufnahme konnte nicht verstanden werden. Bitte versuche es noch einmal."`; `rate_limited` → `"DeepSeek ist gerade ausgelastet. Bitte versuche es in einem Moment noch einmal."`; `unavailable` → `"Die Sprachauswertung ist gerade nicht erreichbar. Bitte versuche es noch einmal."`; `network` → `"Keine Verbindung zu DeepSeek. Prüfe deine Internetverbindung und versuche es erneut."`; `invalid_response` → `"Die Antwort der Sprachauswertung war unlesbar. Bitte versuche es noch einmal."`.

- [ ] **Step 4: Run tests** — `mix test test/german_b1/speech_test.exs` → PASS.

- [ ] **Step 5: Commit** — `feat: add DeepSeek ASR speech client`

---

### Task 2: Audio conversion and `/api/transcribe` endpoint

**Files:**
- Create: `lib/german_b1/audio.ex`
- Create: `lib/german_b1_web/controllers/transcribe_controller.ex`
- Modify: `lib/german_b1_web/router.ex`
- Test: `test/german_b1/audio_test.exs`, `test/german_b1_web/controllers/transcribe_controller_test.exs`

**Interfaces:**
- Consumes: `Speech.transcribe/1`, `Req.Test`
- Produces:
  - `Audio.convert_to_wav(input_path, output_path) :: :ok | {:error, :conversion_failed}` — runs `ffmpeg -y -loglevel error -i <input> -ac 1 -ar 16000 -c:a pcm_s16le <output>` via `System.cmd(..., stderr_to_stdout: true)`; succeeds only on exit 0 and existing non-empty output.
  - `POST /api/transcribe` (browser pipeline, CSRF-protected) in `GermanB1Web.TranscribeController.create/2`: accepts multipart `audio`; responses:
    - 200 `%{text: "..."}` on success
    - 400 `%{error: "Keine Audioaufnahme erhalten."}` when `audio` missing/not a `Plug.Upload`
    - 413 `%{error: "Die Aufnahme ist zu groß."}` when upload > 10_000_000 bytes
    - 422 `%{error: "Audio konnte nicht verarbeitet werden (ffmpeg erforderlich)."}` on conversion failure
    - 422 `%{error: Speech.error_message(:invalid_audio)}` for `:invalid_audio`
    - 503 `%{error: Speech.error_message(:not_configured)}` for `:not_configured`
    - 429 `%{error: Speech.error_message(:rate_limited)}` for `:rate_limited`
    - 502 `%{error: Speech.error_message(reason)}` for `:unauthorized`, `:unavailable`, `:network`, `:invalid_response`
    - Temp dir created under `System.tmp_dir!()` with unique name, cleaned in `after` (`File.rm_rf/1`).

- [ ] **Step 1: Write failing audio test** — `test/german_b1/audio_test.exs`: generate a valid tiny PCM WAV in a temp dir (44-byte header + 1600 zero bytes), convert → `:ok`, output starts with `"RIFF"`/has `"WAVE"`, size > 44; garbage input → `{:error, :conversion_failed}`; output path cleaned up by test.

- [ ] **Step 2: Write failing controller tests** in `test/german_b1_web/controllers/transcribe_controller_test.exs` (`use GermanB1Web.ConnCase, async: false`):
  - Build helper `upload_fixture(contents, filename)` writing to a temp file and returning `%Plug.Upload{path:, filename:, content_type: "audio/webm"}`; helper `tiny_wav()` generating valid WAV bytes.
  - Success: set `DEEPSEEK_API_KEY`, stub `GermanB1.Speech` capturing raw body to test pid and returning `%{"text" => "Guten Tag"}`; `post(conn, ~p"/api/transcribe", %{"audio" => upload_fixture(tiny_wav(), "audio.wav")})`; assert 200, JSON `%{"text" => "Guten Tag"}`, stub saw multipart `name="file"` and body starting `"RIFF"`/containing `"WAVE"`.
  - Missing audio → 400 JSON error, no ASR call.
  - Garbage upload → 422 `"Audio konnte nicht verarbeitet werden (ffmpeg erforderlich)."`, no ASR call.
  - Missing key → 503 with configured message.
  - ASR errors: 400 → 422, 429 → 429, 503 → 502; each JSON has `"error"` equal to `Speech.error_message/1`.
  - Oversized upload (10_000_001 bytes) → 413, no ASR call.
  - Temp cleanup: after success, no leftover `b1_audio_*` dirs created during the request (snapshot `Path.wildcard(Path.join(System.tmp_dir!(), "b1_audio_*"))` before/after).

- [ ] **Step 3: Run tests to verify they fail** — `mix test test/german_b1/audio_test.exs test/german_b1_web/controllers/transcribe_controller_test.exs`.

- [ ] **Step 4: Implement `Audio`, controller and route**
  - Router: inside browser `scope "/", GermanB1Web`: `post "/api/transcribe", TranscribeController, :create`.
  - Controller: `use GermanB1Web, :controller`; `alias GermanB1.{Audio, Speech}`; `create/2` as specified; `json/2` helper from Phoenix.Controller.
  - Keep temp dir handling safe: always copy upload into owned temp dir, never use uploaded filename as path.

- [ ] **Step 5: Run tests** — both files PASS.

- [ ] **Step 6: Commit** — `feat: add audio transcription endpoint with ffmpeg conversion`

---

### Task 3: TTS controls on Study cards and Coach replies

**Files:**
- Modify: `lib/german_b1_web/live/study_live.html.heex`
- Modify: `lib/german_b1_web/live/coach_live.html.heex`
- Modify: `assets/js/app.js`
- Modify: `priv/static/assets/css/app.css` (small styles for `.card-audio`, `.msg-actions`, `.voice-*`, `.no-speech [data-speak] { display:none }`)
- Test: `test/german_b1_web/live/study_live_test.exs`, `test/german_b1_web/live/coach_live_test.exs`

**Interfaces:**
- Consumes: existing card fields (`kind`, `prompt`, `answer`, `example`), Coach `split_correction/1`
- Produces:
  - Any TTS control is a `<button type="button" ... data-speak={text}>Label</button>`; no LiveView event.
  - Study rules:
    - `recognize`: `Prompt hören` button with `data-speak={prompt}` before and after reveal; after reveal `Beispiel hören` with `data-speak={example}` if example exists; never `data-speak` on the English answer.
    - `produce`/`cloze`: before reveal no `data-speak` controls; after reveal `Antwort hören` (`data-speak={answer}`) and `Beispiel hören` if example exists.
  - Coach assistant messages: `Vorlesen` button with `data-speak={reply}` where `reply` is the part before `\nKorrektur:` (or whole content); correction block unchanged.
  - JS in `assets/js/app.js`: if `!("speechSynthesis" in window)` add class `no-speech` to `document.documentElement`; global click listener on `[data-speak]` (closest) calls `speechSynthesis.cancel()`, creates `SpeechSynthesisUtterance(text)`, picks German voice (`de-DE` preferred, any `de*` fallback), sets `utterance.lang` to voice lang or `"de-DE"`, `rate = 0.95`, calls `speak`. Ignore clicks without text. Avoid intercepting other clicks.

- [ ] **Step 1: Write failing StudyLive tests**
  - Recognize card: before reveal html has `Prompt hören` and `data-speak="Guten Morgen"`, no `data-speak="Good morning"`; after reveal still has prompt data-speak and `Beispiel hören` with example text, and `refute html =~ ~s(data-speak="Good morning")`.
  - Produce card: before reveal `refute html =~ "data-speak"`; after reveal html has `Antwort hören`, `data-speak="<German answer>"`, `Beispiel hören`, `data-speak="<example>"`.
  - Cloze card: before reveal `refute html =~ "data-speak"`; after reveal answer + example buttons/data-speak; prompt sentence never in `data-speak`.
  - Existing rating guards still pass.

- [ ] **Step 2: Write failing CoachLive tests**
  - After selecting `"arbeit"`, starter message includes `Vorlesen` and `data-speak="Guten Morgen! Lass uns mit dem Stand-up starten. Woran arbeitest du heute?"`.
  - After async reply `"Guten Morgen!\nKorrektur: —"`, html includes `data-speak="Guten Morgen!"` and does not put the correction into that data attribute; `Vorlesen` appears.
  - Without a key, setup hint unchanged (no speaker controls needed).

- [ ] **Step 3: Run tests to verify they fail.**

- [ ] **Step 4: Implement TTS markup + JS + CSS**
  - Study template: place pre-reveal `Prompt hören` in the unrevealed branch next to `Antwort zeigen` when `kind == :recognize`; in revealed branch add audio button row (e.g. `.card-audio`) with the per-kind buttons and `Beispiel hören`.
  - Coach template: inside assistant message, after `<span>{reply}</span>`, add `<div class="msg-actions"><button type="button" class="btn btn-ghost btn-small" data-speak={reply}>Vorlesen</button></div>`.
  - JS TTS implementation as specified; keep existing socket setup.
  - CSS: `.card-audio { display:flex; flex-wrap:wrap; gap:8px; margin-top:14px; }`, `.msg-actions { margin-top:8px; }`, `.no-speech [data-speak] { display:none !important; }`, small `.voice-status`/`.mic-btn` styles for Task 4.

- [ ] **Step 5: Run tests** — Study/Coach tests PASS; `mix assets.build` succeeds.

- [ ] **Step 6: Commit** — `feat: add browser TTS controls for cards and Coach replies`

---

### Task 4: Coach push-to-talk events, mic UI and MediaRecorder JS

**Files:**
- Modify: `lib/german_b1_web/live/coach_live.ex`
- Modify: `lib/german_b1_web/live/coach_live.html.heex`
- Modify: `assets/js/app.js`
- Modify: `priv/static/assets/css/app.css`
- Test: `test/german_b1_web/live/coach_live_test.exs`

**Interfaces:**
- Consumes: `POST /api/transcribe` from Task 2, `CoachLive` assigns (`input`, `error`, `messages`, `loading`, `configured`)
- Produces:
  - CoachLive events:
    - `"transcript"`, `%{"text" => text}`: trim; ignore blank; otherwise append to `input` (empty → text; non-empty → existing trimmed input <> " " <> text), set `error: nil`; do not change messages/loading.
    - `"voice_error"`, `%{"message" => message}`: set `error` to trimmed message (fallback `"Sprachaufnahme fehlgeschlagen."` if blank); preserve messages/input/loading. Also accept `%{}` with fallback. Fallback clauses for malformed params ignore.
    - `change_input` already clears error; `send` clears error on success path as before.
  - Coach chat form when configured: `id="chat-form"` keeps `phx-change`/`phx-submit` and gains `phx-hook="VoiceInput"`; add mic button `<button type="button" id="mic-button" class="btn btn-ghost mic-btn" data-mic-button aria-label="Sprachnachricht aufnehmen">Aufnehmen</button>` and status `<span class="voice-status" data-voice-status aria-live="polite"></span>` inside `.chat-form` (put button in a `.chat-actions` wrapper with send button so layout stays tidy). Button hidden by default CSS `[hidden]`; hook shows it only when supported.
  - JS `VoiceInput` hook in `app.js`:
    - `mounted()`: locate `[data-mic-button]`, `[data-voice-status]`; if no `navigator.mediaDevices?.getUserMedia` or `typeof MediaRecorder === "undefined"`, keep button hidden and return; otherwise unhide and attach click handler (remove in `destroyed`).
    - Click idle → start: `getUserMedia({audio:true})`; create `MediaRecorder(stream, options)` preferring `audio/webm;codecs=opus`, then `audio/ogg;codecs=opus`, else default; collect chunks; set button text `Stoppen`, status `"Aufnahme läuft …"`, timer auto-stop at 60_000 ms; start recorder. Track start time.
    - Click recording → stop recorder (and timer).
    - `onstop`: stop all tracks; build `Blob`; reset `recording`; if duration < 300 ms or blob.size === 0 → reset UI silently; else set status `"Wird transkribiert …"`, disable button, POST `FormData` with field `audio`, filename `"recording.webm"` (use `blob.type` extension or generic), header `x-csrf-token` from meta; parse JSON; on ok non-empty `text` → `this.pushEvent("transcript", {text})`; on error/status → `this.pushEvent("voice_error", {message})`; finally reset button label `Aufnehmen`, enabled, status `""`.
    - `getUserMedia` rejection: `NotAllowedError`/`SecurityError` → message `"Bitte Mikrofonzugriff erlauben."`; `NotFoundError`/`DevicesNotFoundError` → `"Kein Mikrofon gefunden."`; other → `"Sprachaufnahme fehlgeschlagen."`; push `voice_error`, reset UI. Upload network/non-JSON error → `"Sprachaufnahme konnte nicht verarbeitet werden."` (or server `error` message when present).
    - Prevent double-start while pending; cleanup tracks/timer in `destroyed`.
- [ ] **Step 1: Write failing CoachLive tests**
  - Configured form html contains `phx-hook="VoiceInput"`, `id="mic-button"`, `data-mic-button`, label `Aufnehmen`, `data-voice-status`.
  - Transcript append: select scenario, `render_submit(view, "change_input", %{"message" => "Ich habe"})`, then `html = render_submit(view, "transcript", %{"text" => "Kopfschmerzen."})`; assert input textarea contains `"Ich habe Kopfschmerzen."` (check rendered HTML includes that string); chat messages still only starter (text not sent). Then `render_submit(view, "transcript", %{"text" => "  "})` leaves input unchanged. Fresh scenario + transcript `"Guten Tag"` sets input to `"Guten Tag"`.
  - Transcript clears error: trigger `"voice_error"` with `"Bitte Mikrofonzugriff erlauben."` → html shows message and starter; then `"transcript"` with `"Hallo"` → error message absent, input has `"Hallo"`, messages preserved.
  - `"voice_error"` shows trimmed message and preserves messages/input; blank message uses fallback `"Sprachaufnahme fehlgeschlagen."`.
- [ ] **Step 2: Run tests to verify they fail.**
- [ ] **Step 3: Implement CoachLive events, template markup and JS hook/CSS.**
- [ ] **Step 4: Run tests** — CoachLive tests PASS; `mix assets.build` succeeds.
- [ ] **Step 5: Commit** — `feat: add push-to-talk voice input to Coach`

---

### Task 5: README, browser/endpoint smoke and final verification

**Files:**
- Modify: `README.md`, `.env.example` (comment about ASR using same key)
- Verify: full checks + browser smoke with temp DB

- [ ] **Step 1: Update README** — add "Sprache: Hören & Sprechen" section: TTS controls on Study cards and Coach replies (browser/OS German voice, no key, rate 0.95, hidden when unsupported); Coach mic (`Aufnehmen`/`Stoppen`, 60 s cap, transcript appended for review, never auto-sent); DeepSeek ASR details (same `DEEPSEEK_API_KEY`, German, 16 kHz WAV via `ffmpeg`, upload ≤10 MB, clip ≤60 s, batch/no streaming, $0.116/hr list rate at time of writing), `ffmpeg` required for mic, privacy (audio sent to DeepSeek; TTS stays local; recordings deleted after request), browser support notes (localhost secure context; MediaRecorder/getUserMedia; `.env` key needed for mic), no pronunciation scoring. Update project layout/limits accordingly.
- [ ] **Step 2: Run full verification** — `mix format && mix format --check-formatted && mix compile --warnings-as-errors && mix test && mix assets.build` → all green, 90+ tests.
- [ ] **Step 3: Smoke test** with temp DB and dummy `DEEPSEEK_API_KEY=sk-test` on port 4102:
  - `./run.sh` background; all 5 routes 200.
  - Browser (Chrome DevTools): `/lernen` reveal/review card shows audio buttons; on `recognize` card before reveal `Prompt hören` exists; click triggers speech synthesis (monkeypatch `window.speechSynthesis.speak` via `evaluate_script` to capture utterance before clicking; assert text/lang/rate). Coach with dummy key shows `Aufnehmen`; unsupported/mic behavior: verify hook mounted, button visible in Chrome, no console errors; real mic permission path manually noted if not grantable headless.
  - Endpoint smoke: generate tiny WAV, `curl -X POST -H "x-csrf-token: ..."`? CSRF requires a session token; simpler rely on controller tests + `Req` test; document real endpoint covered by tests. Optionally use browser page fetch with CSRF token + generated WAV via JS Blob to hit real endpoint with fake key; expect JSON error from DeepSeek auth (502/network) and no crash — proves route/CSRF/ffmpeg wiring. Cleanup temp DB/log/process.
- [ ] **Step 4: Commit** — `docs: document voice features and verify` (or `chore: document voice add-on and final checks`).

---

## Self-Review Notes

- Spec coverage: Speech client (Task 1), conversion + endpoint (Task 2), TTS controls/JS (Task 3), mic events/UI/JS (Task 4), README + verification (Task 5).
- Review Focus tests mapped: upload validation (Task 2), ASR failures (Tasks 1/2), card language/spoilers (Task 3), transcript/error UX (Task 4), JS browser gaps (Tasks 3/4 JS + smoke).
- Consistent names: `GermanB1.Speech.transcribe/1`, `configured?/0`, `error_message/1`; `GermanB1.Audio.convert_to_wav/2`; `/api/transcribe`; LiveView events `"transcript"`/`"voice_error"`; hook `VoiceInput`; data attrs `data-speak`, `data-mic-button`, `data-voice-status`.
