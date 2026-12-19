# B1 Kompass

A local Phoenix LiveView app for reaching a practical German B1 level in 90 days, starting from rusty A2 with **20 minutes a day**. It focuses on three situations:

- **Behörde** — an appointment at the immigration office
- **Arbeit** — software-engineering meetings (stand-up, planning, code review, incidents)
- **Alltag** — everyday life in Germany (doctor, pharmacy, housing, shopping, bank)

Cards are scheduled with an Anki-style SM-2 variant and all progress is stored in SQLite.

## Quick start

Requirements: Elixir 1.18+ with Erlang/OTP (tested with Elixir 1.20.5 / OTP 29). SQLite comes via the `exqlite` NIF; no separate database server is needed.

```bash
./run.sh
```

Open <http://localhost:4000>. The first run fetches dependencies, creates `data/german_b1_dev.db`, runs migrations, imports the 300-card seed deck and builds assets. Later runs reuse the same database.

To use a different port: `PORT=4001 ./run.sh`.

### Docker Compose

A production-style image is included. It builds the Elixir release, installs `ffmpeg` for Coach voice input, runs migrations and seeds on start, and keeps SQLite in the named volume `b1_data`.

```bash
cp .env.example .env   # optional: add DEEPSEEK_API_KEY for Coach/voice
docker compose up --build -d
```

Open <http://localhost:4000>. The port is bound to `127.0.0.1` only. Compose reads `.env` automatically for `DEEPSEEK_API_KEY`, `DEEPSEEK_MODEL`, `SECRET_KEY_BASE` and `HOST_PORT` (host port, default 4000).

```bash
docker compose logs -f app   # logs
docker compose down          # stop (keeps progress in the volume)
docker compose down -v       # stop AND delete the data volume (resets progress)
```

Makefile shortcuts wrap the same commands:

| Target | What it does |
|---|---|
| `make up` | Build and start detached at <http://localhost:4000> |
| `make down` | Stop the container, keep the data volume |
| `make reset` | Stop and delete the data volume (resets progress) |
| `make logs` / `make ps` / `make shell` | Logs, status/health, shell |
| `make build` | Build the image |
| `make test` / `make check` | Run local ExUnit / full local check suite |

Notes:

- `SECRET_KEY_BASE` falls back to a local-only fixed default in `compose.yml`; set your own (`mix phx.gen.secret`) if you ever expose the app beyond localhost.
- `ffmpeg` is installed in the image, so Coach microphone input works in Docker without host setup.
- To back up, stop the container first (`docker compose stop app`), then copy `/app/data/german_b1_prod.db` out of the container (`docker compose cp app:/app/data/german_b1_prod.db ./backup.db`), then `docker compose start app`.

## Daily use

1. **Heute** shows the day number, cards due today, new cards left and your streak. Click **Lernen starten**.
2. **Lernen** shows one card at a time:
   - `Leertaste` or `Enter` reveals the answer.
   - `1` Nochmal · `2` Schwer · `3` Gut · `4` Einfach rates the card.
   - Buttons work with the mouse too; the next interval is shown on each button.
   - Learning cards come back later in the same session; finished cards leave the queue.
3. Set **Neue Karten pro Tag** on Heute (0–10, default 5). `0` pauses only new cards; due reviews continue. There is no cap on due reviews — a backlog after missed days is worked through at your own pace.
4. **Karten** lets you search/filter all cards and add your own. Custom cards go to week 0 and are introduced before the curriculum.
5. **Fortschritt** shows plan progress (seed cards only), mature cards, per-track and per-week coverage, the 7-day due-review forecast and a 14-day activity chart. Custom cards are counted separately.

Day boundaries use UTC. After the target date (start date + 90 days), the day counter stays at 90 and the target date is not extended automatically.

## Curriculum

12 weeks × 25 cards = **300 seed cards**:

| Track | Cards/week | Total |
|---|---:|---:|
| Arbeit | 8 | 96 |
| Alltag | 8 | 96 |
| Behörde | 5 | 60 |
| Sprache (grammar & Redemittel) | 4 | 48 |

At the default 5 new cards/day, all cards are introduced in 60 days; the remaining 30 days consolidate reviews and leave room for Coach practice and custom cards. Weekly themes run from *Ankommen & Grundlagen* through *Termine & Vergangenheit*, *Wohnen & Fälle*, *Meinung & Nebensätze*, *Höflichkeit & Gewohnheiten*, *Vergleichen & Bedingungen*, *Probleme & Erklärungen*, *Wünsche & Vorschläge*, *Prozesse & Gesundheit*, *Diskutieren & Telefonieren*, *Zusammenfassen & Ziele* to *Prüfungs- & Alltagssimulation* in week 12.

The seed files live in `priv/seed/week_01.json` … `week_12.json`. Editing them and restarting `./run.sh` updates seed cards in place without touching review history or custom cards.

## Optional AI Coach

The **Coach** tab runs short roleplays for Behörde, Arbeit and Alltag using DeepSeek. It is optional; learning, cards, progress and stats work fully without it.

```bash
cp .env.example .env
# edit .env: set DEEPSEEK_API_KEY=...
./run.sh
```

- `DEEPSEEK_MODEL` defaults to `deepseek-flash` (you can set `deepseek-v4-pro`).
- The API key stays in the server process and is never sent to the browser, logged or stored in the database.
- Chat is not saved; reloading the page starts fresh.
- Corrections are practice hints, not exam grading. The app shows a friendly error if the API is unreachable or the key is rejected.

## Sprache: Hören & Sprechen

### Hören (TTS)

Listening controls use your browser/OS German voice via `window.speechSynthesis` — free, local, no API key. They are hidden automatically if the browser has no speech synthesis.

- **Lernen:** `recognize` cards (German prompt → English answer) offer `Prompt hören` before and after reveal; `produce` and `cloze` cards offer `Antwort hören` only after reveal. `Beispiel hören` plays the German example sentence after reveal. English answers and blanked cloze prompts are never spoken.
- **Coach:** assistant roleplay replies have a `Vorlesen` button; it speaks the German reply, not the `Korrektur:` note.
- Speech uses rate `0.95`, prefers a `de-DE` German voice (on macOS: Anna), and cancels any previous utterance when you press another listen button. Voice quality and availability depend on your browser and OS.

### Sprechen (STT, optional)

In the Coach chat, a microphone button (`Aufnehmen` / `Stoppen`) records up to 60 seconds and sends the clip to DeepSeek's speech-to-text endpoint (`POST /v1/tools/asr`) using the same `DEEPSEEK_API_KEY` as the Coach. The transcript is appended to the input box for review — it is **never sent automatically**.

- Requires the Coach to be configured (`.env` with `DEEPSEEK_API_KEY`) and `ffmpeg` installed on the server for audio conversion (`brew install ffmpeg`; already present on this Mac).
- Browser requirements: `MediaRecorder` and `getUserMedia` (Chrome, Edge, Firefox, Safari). Microphone access needs a secure context; `http://localhost` counts, but access from another machine over plain HTTP would not. Allow microphone permission when prompted; if access is denied, Coach shows `Bitte Mikrofonzugriff erlauben.`
- Server flow: upload (≤ 10 MB) → `ffmpeg` converts to 16 kHz mono 16-bit PCM WAV → DeepSeek ASR (German supported, auto-detected, batch/no streaming, ≤ 120 s per request) → transcript appended to the input with a space (multiple clips concatenate). Temporary files are deleted after each request.
- DeepSeek ASR cost at the time of writing: **$0.116 per hour of audio** list price ($0.058 limited-time), billed per second. A daily 2-minute spoken answer is roughly $0.12/month at list price.
- **Privacy:** TTS stays in your browser/OS. Recordings are sent to DeepSeek for transcription and are not stored by the app; the same trust boundary applies as the text Coach. Use a local option like whisper.cpp if you want audio to stay on the machine.
- No pronunciation scoring or phoneme feedback: STT only gives a transcript. Missing mic, unsupported browser, denied permission, empty/short clips, conversion failures and ASR errors are handled with visible messages.

## Data and backup

Progress lives in `data/german_b1_dev.db` (override with `DATABASE_PATH`). To back it up, stop the app, then copy that file. Deleting it resets progress; the next `./run.sh` recreates and reseeds the database.

## Tests and checks

```bash
mix test
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
```

Tests use a separate SQLite test database and mock DeepSeek with `Req.Test`, so no network or API key is needed.

## Project layout

- `lib/german_b1/study.ex` — settings, seeding, custom cards, browsing, queue, reviews, dashboard
- `lib/german_b1/scheduler.ex` — pure SM-2 variant scheduler
- `lib/german_b1/curriculum.ex` — fixed 12-week metadata
- `lib/german_b1/coach.ex` — optional DeepSeek chat client
- `lib/german_b1/speech.ex` — DeepSeek speech-to-text (ASR) client for the Coach microphone
- `lib/german_b1/audio.ex` — ffmpeg conversion to 16 kHz mono WAV
- `lib/german_b1_web/controllers/transcribe_controller.ex` — `POST /api/transcribe` upload endpoint
- `lib/german_b1_web/live/` — Today, Study, Cards, Progress, Coach LiveViews
- `assets/js/app.js` — LiveSocket plus browser TTS and push-to-talk voice hook
- `priv/static/assets/css/app.css` — hand-written design system
- `priv/seed/` — the 12 weekly card files
- `docs/superpowers/specs/` — design doc; `docs/superpowers/plans/` — implementation plan

## Honest limits

- 20 minutes a day is below the usual pace for reaching solid B1 from A2. This app makes those 20 minutes count with high-yield vocabulary, phrases and grammar recall, but real listening and speaking practice outside the app still matters.
- The 300 cards are authored study material, not an official B1 curriculum or an exam guarantee.
- Single-user local app with no login; it binds to localhost. Do not expose it to a network.
- Voice practice is listening plus dictation/roleplay through browser TTS and DeepSeek ASR; there is no pronunciation scoring, accent feedback, or audio history. TTS voice quality depends on your OS/browser, and mic capture requires `ffmpeg` plus a configured Coach key.
