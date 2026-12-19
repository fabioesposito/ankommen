# Voice add-on: browser TTS + DeepSeek ASR

Short design doc, 2026-12-19. Feature-sized change to B1 Kompass.

## Intent

Add listening and speaking practice to the existing 20-minute routine without adding a new provider or API key:

- **TTS:** hear German card content and Coach roleplay replies.
- **STT:** speak into the Coach instead of typing, via push-to-talk.

Chosen combination: **browser SpeechSynthesis for TTS + DeepSeek `/v1/tools/asr` for STT** (German is supported by DeepSeek ASR; DeepSeek TTS does not support German and is not used).

## Goals

- A `Vorlesen` button on Coach assistant roleplay replies (German reply only, not the `Korrektur:` block).
- Context-aware listening buttons on Study cards using browser speech synthesis:
  - `recognize` cards (German prompt → English answer): `Prompt hören` before and after reveal; after reveal also `Beispiel hören` when an example exists. Never speak the English answer.
  - `produce` cards (English prompt → German answer): after reveal only — `Antwort hören` and `Beispiel hören` when an example exists. No audio before reveal (avoids spoiling).
  - `cloze` cards (German sentence with blank → German word): after reveal only — `Antwort hören` and `Beispiel hören` when an example exists. Do not speak the blanked prompt.
- A push-to-talk microphone button in the Coach composer: record, stop, upload, transcribe via DeepSeek ASR, append transcript to the input for review (never auto-send).
- Graceful handling of missing microphone permission, unsupported browser APIs, recording/upload/conversion failures, missing DeepSeek key and ASR errors.
- No database schema change and no new environment variable.

## Non-goals

- No phoneme-level pronunciation scoring or accent grading.
- No streaming STT, no auto-send of transcripts, no server-side TTS generation or audio caching.
- No local Whisper/Piper, no OpenAI/ElevenLabs/Deepgram integration, no new API key.
- No audio persistence (recordings are temporary and deleted after transcription).

## Calls made

- **TTS implementation:** client-side JS in `assets/js/app.js`; global click delegation for any element with `data-speak`. On click: cancel current speech, pick a German voice (`de-DE` preferred, fallback any `de*`), rate `0.95`, speak text. Hide `[data-speak]` controls if `window.speechSynthesis` is unavailable. No LiveView events for TTS.
- **Which text is spoken:** cards follow the per-kind rules above; Coach speaks the part of an assistant message before `\nKorrektur:` (or the whole message when there is no correction line). Server renders the exact text in a `data-speak` attribute; no English answers are spoken.
- **Coach STT UX:** mic button shows only when Coach is configured (`DEEPSEEK_API_KEY` present) and `MediaRecorder`/`getUserMedia` exist. Idle label `Aufnehmen`; recording label `Stoppen` with a visible recording indicator; auto-stop at **60 seconds**; clips under 0.3 seconds are discarded. Stop → upload → transcript appended to the current input (`existing + " " + transcript`, or just transcript when empty), error cleared, cursor/focus returned to textarea; user sends manually.
- **STT protocol:** JS `fetch("/api/transcribe", {method: "POST", headers: {"x-csrf-token": csrfToken}, body: FormData(audio)})`. Success `{ "text": "..." }`; JS calls `pushEvent("transcript", {text})`. Failure `{ "error": "..." }` → JS calls `pushEvent("voice_error", {message})`. Local JS errors (permission denied, no mic, recorder error) also push `voice_error`. CoachLive sets the existing `@error` banner and clears it on next input/send/transcript. A new `"voice_error"` after a successful transcript does not alter messages.
- **Server endpoint:** `POST /api/transcribe` inside the existing browser pipeline (CSRF-protected), multipart field `audio`, max 10 MB. Controller saves the upload to a unique temp directory, converts with `ffmpeg -y -i <input> -ac 1 -ar 16000 -c:a pcm_s16le <output.wav>`, calls `GermanB1.Speech.transcribe(wav_path)`, deletes temp files in an `after` block. Requires `ffmpeg` on the server (already installed on this Mac; documented in README).
- **`GermanB1.Speech`:**
  - `configured?/0`, `transcribe(wav_path) :: {:ok, String.t()} | {:error, :not_configured | :unauthorized | :invalid_audio | :rate_limited | :unavailable | :network | :invalid_response}`, `error_message/1`.
  - `POST https://api.deepseek.com/v1/tools/asr`, `Authorization: Bearer <DEEPSEEK_API_KEY>`, multipart field `file` with the WAV file, no language parameter (DeepSeek auto-detects; German supported), receive timeout 30 s, `retry: false`, Req options from `Application.get_env(:german_b1, GermanB1.Speech, [])` for `Req.Test` (same pattern as Coach).
  - Status mapping: 200 with non-empty trimmed `"text"` → `{:ok, text}`; 400 → `:invalid_audio`; 401/403 → `:unauthorized`; 429 → `:rate_limited`; 503/504/other 5xx → `:unavailable`; other status → `:invalid_response`; transport error → `:network`; missing key → `:not_configured` (no HTTP).
  - Key read at call time; never logged, rendered, or returned in errors.
  - Endpoint JSON responses: 200 `{text}`, 400 missing upload, 413 too large, 503 not configured, 422 conversion/audio error, 429 rate limited, 502 upstream/network/invalid response, 500 unexpected.
- **Recording format:** prefer `audio/webm;codecs=opus`, fall back to `audio/ogg;codecs=opus`, then browser default. Server conversion normalises everything to 16 kHz mono 16-bit PCM WAV, meeting DeepSeek ASR's format limits (≤120 s, ≤8 MiB; UI caps at 60 s).
- **Copy:** German UI labels (`Vorlesen`, `Prompt hören`, `Antwort hören`, `Beispiel hören`, `Aufnehmen`, `Stoppen`, `Aufnahme läuft …`, `Bitte Mikrofonzugriff erlauben.`, etc.).
- **Privacy note:** TTS stays in the browser/OS; recorded audio is sent to DeepSeek for transcription and not stored by the app. README updated.
- **Tests:**
  - `test/german_b1/speech_test.exs` with `Req.Test`: configured, request shape (path, method, bearer header, multipart `file` contains WAV bytes, no language param), success/trim, every error mapping, missing key makes no HTTP call, `error_message/1` non-empty and no key.
  - `test/german_b1_web/controllers/transcribe_controller_test.exs`: valid WAV upload → mock ASR → 200 JSON `{text}`; mock receives a PCM WAV (`RIFF`/`WAVE` header) converted via ffmpeg; missing `audio` → 400; non-audio garbage → 422 without calling ASR; ASR errors map to status/JSON; oversized upload rejected (413); temp files cleaned up.
  - CoachLive tests: `"transcript"` appends to empty and non-empty input and clears error; `"voice_error"` shows error and preserves messages; chat form includes mic button when configured.
  - StudyLive tests: per-kind/per-state listening controls (recognize prompt before reveal; produce has no `data-speak` before reveal; after reveal produce/cloze have answer + example; recognize after reveal never exposes the English answer via `data-speak`); prompt text present in `data-speak`.
  - Browser smoke: TTS button exists and calls `speechSynthesis.speak` with a German voice/rate (inspect via JS in Chrome DevTools); `/api/transcribe` can be exercised with a generated WAV via curl/Req; real microphone capture is checked manually only (browser permission prompt), documented as manual check.
- **README:** add a "Sprache: Hören & Sprechen" section covering TTS, Coach mic, ffmpeg requirement for voice input, DeepSeek ASR cost/privacy, browser support and limits (60 s clips, no pronunciation score, no auto-send).

## Risks / limits

- Browser TTS voice availability/quality varies by OS/browser; no German voice means controls still render and speech may fail silently or use a default voice — best effort selection, no server fallback in this add-on.
- STT audio leaves the machine to DeepSeek; same trust boundary as text Coach. Local Whisper remains a future swap.
- Microphone capture requires a secure context; `http://localhost` works, LAN access would need HTTPS.
- `ffmpeg` is required for mic input; missing `ffmpeg` yields a clear 422 message.
- DeepSeek ASR is batch-only and auto-detects language; very short/noisy clips may misdetect or return empty text (treated as error/retry).
