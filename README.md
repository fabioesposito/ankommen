# B1 Kompass

A local Phoenix LiveView app for getting comfortable **speaking and understanding German in everyday situations**. It focuses on finding the words when you need them and understanding what people say back.

Four scenarios drive the whole study plan:

- **Nachbarn & Hund** — small talk with neighbours, the weather, your dog and life in the building
- **Alltag** — restaurant, café and hotel: ordering, asking questions, booking, paying and small problems
- **Bürgeramt & Ausländerbehörde** — appointments, registration, documents, residence permit and polite follow-up questions
- **Fintech-Team** — stand-up, code review, deployments and incidents in a software team

The seed deck has **1,296 cards**: 144 practical sentence/chunk items (each expanding to four scheduled cards: `produce`, `speak`, `understand`, `listen`), 240 scenario words (three cards each) and 12 guided dialogues (3 per scenario, 8 turns each). The old formal-B1 deck and grammar pages have been removed completely. Cards are scheduled with an Anki-style SM-2 variant and all progress is stored in SQLite.

## Quick start

Requirements: Elixir 1.18+ with Erlang/OTP (tested with Elixir 1.20.5 / OTP 29). SQLite comes via the `exqlite` NIF; no separate database server is needed.

```bash
./run.sh
```

Open <http://localhost:4000>. The first run fetches dependencies, creates `data/german_b1_dev.db`, runs migrations, imports the scenario seed deck and builds assets. Later runs reuse the same database. Seeding replaces stale seed cards (old exam-deck cards and their states/reviews are deleted automatically) while keeping your own custom cards and their history.

To use a different port: `PORT=4001 ./run.sh`. To make the local dev server reachable on your home LAN: `HOST_IP=0.0.0.0 ./run.sh` (or set `HOST_IP` in `.env`).

### Docker Compose

A production-style image is included. It builds the Elixir release, installs `ffmpeg` for Coach/Dialog voice input, runs migrations and seeds on start, and keeps SQLite in the named volume `b1_data`.

```bash
cp .env.example .env   # add SECRET_KEY_BASE; optional: add DEEPSEEK_API_KEY for Coach/Dialog voice
docker compose up --build -d
```

Open <http://localhost:4000> or, from another device on your home network, <http://<server-lan-ip>:4000>. Compose binds all interfaces by default (`HOST_IP=0.0.0.0`); set `HOST_IP=127.0.0.1` in `.env` to restrict access to the server machine only. Compose reads `.env` automatically for `DEEPSEEK_API_KEY`, `DEEPSEEK_MODEL`, `SECRET_KEY_BASE`, `HOST_IP` and `HOST_PORT` (host port, default 4000). Set your own `SECRET_KEY_BASE` (`mix phx.gen.secret`) before exposing the app on a LAN. LAN access is plain HTTP; anyone on the network can use the app without a password, so keep it to a trusted home network and do not expose it to the internet. Browser microphone features need HTTPS (localhost or a TLS reverse proxy); learning, TTS, typed Dialoge and Coach text work over plain HTTP.

```bash
docker compose logs -f app   # logs
docker compose down          # stop (keeps progress in the volume)
docker compose down -v       # stop AND delete the data volume (resets progress)
```

Makefile shortcuts:

| Target | What it does |
|---|---|
| `make up` | Build and start detached at <http://localhost:4000> |
| `make down` | Stop the container, keep the data volume |
| `make reset` | Stop and delete the data volume (resets progress) |
| `make logs` / `make ps` / `make shell` | Logs, status/health, shell |
| `make build` | Build the image |
| `make test` / `make check` | Run local ExUnit / full local check suite |

Notes:

- `SECRET_KEY_BASE` falls back to a local-only fixed default in `compose.yml`; set your own (`mix phx.gen.secret`) for LAN or any exposure beyond localhost.
- `ffmpeg` is installed in the image, so Coach and dialogue microphone input works in Docker without host setup.
- To back up, stop the container first (`docker compose stop app`), then copy `/app/data/german_b1_prod.db` out of the container (`docker compose cp app:/app/data/german_b1_prod.db ./backup.db`), then `docker compose start app`.

## Profiles

On first visit (and whenever you open `/profil`), the app asks **Wer lernt?**.
Create a profile with just a name — no password. The chosen profile is
remembered per browser for a year; the sidebar shows the current profile name
and links to `/profil` to switch or rename. Each profile has its own progress,
card schedule, review history, settings, streak and custom cards; the seed deck
is shared. If an existing single-user database is migrated, its progress is
assigned to a profile named `Mein Profil`, which you can rename on `/profil`.
Anyone who can reach the app on the LAN can pick, create or rename any profile.

## Daily use

1. **Heute** shows the elapsed day (`Tag N`, no fixed deadline), due cards, new cards left, your streak, the four scenarios with phrase/word progress, the 7-day due forecast and settings. Click **Lernen starten** or **Dialoge üben**.
2. **Lernen** shows one card at a time from the unified queue:
   - `Leertaste` or `Enter` reveals the answer; `1` Nochmal · `2` Schwer · `3` Gut · `4` Einfach rates the card.
   - Kinds: `produce` (English/context cue → German), `speak` (say the answer aloud), `understand` (hear a German sentence, then check its meaning) and `listen` (dictation of a German sentence).
   - Learning cards come back later in the same session; finished cards leave the queue. Keyboard shortcuts are ignored while typing in a field or focused button.
3. **Dialoge** runs short guided conversations grouped by scenario (12 dialogues, 8 turns each):
   - Partner turns are **audio-first**: the German line plays via browser TTS with replay, slow replay (`Langsam`, rate 0.7), "Text anzeigen" and "Übersetzung" toggles.
   - Your turns show an English cue, then you answer by microphone (if `DEEPSEEK_API_KEY` is set) or by typing. `Prüfen` compares content words, shows what matched/missed and reveals the model German answer + English translation before you continue with **Weiter**.
   - Dialogues never write reviews or card states. Without a key, typed answers work fully; microphone setup is explained inline.
4. **Szenarien** lists all four scenarios with progress and links to detail pages containing the phrase list, dialogues, vocabulary list and quick actions: **Ganze Szene üben**, **Sätze üben**, **Wortschatz üben**.
5. **Hören** and **Sprechen** run focused sessions over `listen` and `speak` cards; both accept `?scenario=<slug>` (e.g. `/hoeren?scenario=nachbarn`). Speak cards are dormant when no DeepSeek key is configured.
6. **Karten** lets you search/filter all cards by text, track, kind, scenario, content type (Sätze/Wortschatz), module and state, and add your own cards.
7. **Fortschritt** shows scenario-first plan progress: per-scenario phrase/word coverage, skill breakdown (Produzieren, Sprechen, Verstehen, Hören), mature counts, custom cards separately, the 7-day due-review forecast and a 14-day activity chart.
8. **Coach** offers optional DeepSeek roleplay for the same four scenarios (Nachbarn & Hund, Alltag, Behörde, Fintech-Team) with short replies and gentle `Korrektur:` hints.
9. Set **Neue Karten pro Tag** on Heute (0–50, default 10). `0` pauses only new cards; due reviews continue with no cap.

Day boundaries and `Tag N` use UTC; `Tag N` is elapsed days since `start_date` and keeps counting.

## Curriculum and seed files

Scenario order is fixed: `nachbarn` → `alltag` → `behoerde` → `arbeit`.

| Strand | Per scenario | Total |
|---|---:|---:|
| Phrases (full utterances/chunks; 4 cards each: produce/speak/understand/listen) | 36 items | 144 items = 576 cards |
| Words (3 cards each: produce/speak/listen) | 60 items | 240 items = 720 cards |
| Dialogues (8 turns: 4 partner + 4 learner) | 3 dialogues | 12 dialogues |

Every scenario card uses `week` = scenario order (1–4); scenario UI shows the scenario title. Seed files live in `priv/seed/scenarios/<slug>.json` with metadata, inline `words`, `phrases` and `dialogues`. Each dialogue learner turn has a `cue` (shown before answering) and `en` (model translation shown after check/reveal).

Validation is strict: exactly four scenarios, 36 phrases + 60 words + 3 dialogues each, globally unique ids/terms/prompts, noun articles and example target forms, derivation rules for phrase/word card groups, and dialogue role/cue/en structure. Editing the JSON files and restarting `./run.sh` updates seed cards without touching review history or custom cards; seed cards whose ids disappear are removed along with their states/reviews.

## Optional AI features

Both **Dialoge** microphones and **Coach** use DeepSeek via `DEEPSEEK_API_KEY`. Everything else — learning, Hören, typed Dialoge, scenarios, cards, progress — works without a key.

```bash
cp .env.example .env
# edit .env: set DEEPSEEK_API_KEY=...
./run.sh
```

- `DEEPSEEK_MODEL` defaults to `deepseek-flash` (you can set `deepseek-v4-pro`).
- The API key stays in the server process and is never sent to the browser, logged or stored in the database.
- Coach chat is not saved; reloading the page starts fresh.
- Corrections are practice hints, not exam grading. The app shows a friendly error if the API is unreachable or the key is rejected.

## Hören & Sprechen

### Hören (TTS)

Listening controls use your browser/OS German voice via `window.speechSynthesis` — free, local, no API key. They are hidden automatically if the browser has no speech synthesis; understand/dialogue cards then reveal text instead of dead-ending.

- `listen` cards play the German sentence for dictation; `understand` cards play the German audio and reveal the English meaning only after reveal; `recognize` cards offer `Prompt hören`; `produce`/`cloze`/`speak` offer `Antwort hören` after reveal.
- Speech uses rate `0.95` (slow dialogue replay `0.7`), prefers a `de-DE` German voice (on macOS: Anna), and cancels any previous utterance when you press another listen button.

### Sprechen (STT, optional)

Microphone buttons in **Sprechen**, **Dialoge** and **Coach** record up to 60 seconds and send the clip to DeepSeek's speech-to-text endpoint (`POST /v1/tools/asr`) using `DEEPSEEK_API_KEY`. Transcripts go to an editable box for review; they are **never sent automatically** and never auto-rate.

- Requires `DEEPSEEK_API_KEY` (`.env`) and `ffmpeg` installed on the server for audio conversion (`brew install ffmpeg`; already present on this Mac).
- Browser requirements: `MediaRecorder` and `getUserMedia` (Chrome, Edge, Firefox, Safari). Microphone access needs a secure context; `http://localhost` counts, but plain HTTP from another machine would not. If access is denied, the app shows `Bitte Mikrofonzugriff erlauben.`
- Server flow: upload (≤ 10 MB) → `ffmpeg` converts to 16 kHz mono 16-bit PCM WAV → DeepSeek ASR (German supported, auto-detected, batch/no streaming, ≤ 120 s per request) → transcript appended/returned to the UI. Temporary files are deleted after each request.
- DeepSeek ASR cost at the time of writing: **$0.116 per hour of audio** list price ($0.058 limited-time), billed per second.
- **Privacy:** TTS stays in your browser/OS. Recordings are sent to DeepSeek for transcription and are not stored by the app; the same trust boundary applies as the text Coach. Use a local option like whisper.cpp if you want audio to stay on the machine.
- No pronunciation scoring or phoneme feedback: STT only gives a transcript; the app compares words and you rate yourself. Missing mic, unsupported browser, denied permission, empty/short clips, conversion failures and ASR errors are handled with visible messages.

## Data and backup

Progress lives in `data/german_b1_dev.db` (override with `DATABASE_PATH`). To back it up, stop the app, then copy that file. Deleting it resets progress; the next `./run.sh` recreates and reseeds the database.

## Tests and checks

```bash
mix test
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
```

Tests use a separate SQLite test database and mock DeepSeek with `Req.Test`, so no network or API key is needed. Seed tests validate all four scenario files, the 1,296 derived cards, strict dialogue/phrase/word rules and seed replacement that removes stale seed cards while preserving custom cards.

## Project layout

- `lib/german_b1/study.ex` — settings, seeding, custom cards, browsing, queue filters, reviews, dashboard and scenario progress
- `lib/german_b1/scheduler.ex` — pure SM-2 variant scheduler
- `lib/german_b1/seed.ex` — scenario loader, validation, phrase/word expansion and seed replacement entrypoint
- `lib/german_b1/curriculum.ex` — track labels and weekday helpers
- `lib/german_b1/answer_check.ex` — dictation normalization/diff and speaking content-word hints
- `lib/german_b1/coach.ex` — optional DeepSeek chat client with four day-to-day scenarios
- `lib/german_b1/speech.ex` — DeepSeek speech-to-text (ASR) client
- `lib/german_b1/audio.ex` — ffmpeg conversion to 16 kHz mono WAV
- `lib/german_b1_web/controllers/transcribe_controller.ex` — `POST /api/transcribe` upload endpoint
- `lib/german_b1_web/live/` — Today, Study (Lernen/Hören/Sprechen), Dialogue, Scenario, Cards, Progress, Coach LiveViews
- `assets/js/app.js` — LiveSocket plus browser TTS, study keyboard hook, autoplay and push-to-talk voice hook
- `priv/static/assets/css/app.css` — hand-written design system
- `priv/seed/scenarios/` — the four scenario JSON files
- `docs/superpowers/specs/` — design docs; `docs/superpowers/plans/` — implementation plans

## Honest limits

- 384 scenario items / 1,296 cards are a practical core for the four situations, not exhaustive coverage. Custom cards let you add your own phrases.
- Browser TTS is synthetic, not real human dialogue audio; voice quality depends on OS/browser. Listening to real speakers outside the app still matters.
- Speaking is transcript-based practice/self-assessment, not pronunciation scoring. Without `DEEPSEEK_API_KEY`, microphones and speak cards are dormant while Dialoge work with typed answers.
- The old formal-B1 exam deck and grammar pages are removed; there is no archive or restore toggle.
- Multiple passwordless profiles on a home LAN: anyone on the network can access all profiles. Do not expose it to the internet. Microphone features require HTTPS (localhost or a TLS proxy) as noted in Sprechen.
