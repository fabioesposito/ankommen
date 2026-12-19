# B1 Kompass

A local Phoenix LiveView app for reaching a practical German B1 level at your own pace. It focuses on three situations plus systematic vocabulary, grammar, listening and speaking:

- **Behörde** — an appointment at the immigration office
- **Arbeit** — software-engineering meetings (stand-up, planning, code review, incidents)
- **Alltag** — everyday life in Germany (doctor, pharmacy, housing, shopping, bank)

The deck contains **2,000 active vocabulary items**, **35 B1 grammar topics** with short lessons and exercises, and the original **300 curated situation cards**. Each vocabulary item expands into three independently scheduled cards: written recall (`produce`), spoken recall (`speak`) and sentence dictation (`listen`). Cards are scheduled with an Anki-style SM-2 variant and all progress is stored in SQLite.

## Quick start

Requirements: Elixir 1.18+ with Erlang/OTP (tested with Elixir 1.20.5 / OTP 29). SQLite comes via the `exqlite` NIF; no separate database server is needed.

```bash
./run.sh
```

Open <http://localhost:4000>. The first run fetches dependencies, creates `data/german_b1_dev.db`, runs migrations, imports the seed deck (2,000 vocabulary items = 6,000 skill cards, 35 grammar topics with 280 exercise cards, plus the 300 situation cards) and builds assets. Later runs reuse the same database.

To use a different port: `PORT=4001 ./run.sh`.

### Docker Compose

A production-style image is included. It builds the Elixir release, installs `ffmpeg` for Coach/Sprechen voice input, runs migrations and seeds on start, and keeps SQLite in the named volume `b1_data`.

```bash
cp .env.example .env   # optional: add DEEPSEEK_API_KEY for Coach/Sprechen voice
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
- `ffmpeg` is installed in the image, so Coach and Sprechen microphone input works in Docker without host setup.
- To back up, stop the container first (`docker compose stop app`), then copy `/app/data/german_b1_prod.db` out of the container (`docker compose cp app:/app/data/german_b1_prod.db ./backup.db`), then `docker compose start app`.

## Daily use

1. **Heute** shows the elapsed day (`Tag N`, no fixed deadline), cards due today, new cards left, your streak, vocab/grammar summary and the 7-day due forecast. Click **Lernen starten**.
2. **Lernen** shows one card at a time from the unified queue:
   - `Leertaste` or `Enter` reveals the answer.
   - `1` Nochmal · `2` Schwer · `3` Gut · `4` Einfach rates the card.
   - Buttons work with the mouse too; the next interval is shown on each button.
   - Learning cards come back later in the same session; finished cards leave the queue.
   - Keyboard shortcuts are ignored while focus is in a text field.
3. **Hören** runs a focused session of `listen` dictation cards: a German sentence is played with browser TTS; type what you hear. Correct dictation (ignoring case, punctuation and extra spaces; umlauts and ß must be spelled correctly) automatically records `Gut`; wrong or skipped answers show the completed sentence and record `Nochmal`.
4. **Sprechen** runs a focused session of `speak` cards: say the German answer, the microphone records it, DeepSeek transcribes it into an editable box, and `Prüfen` highlights matched/missing words before you rate yourself. Blank recordings never submit a review. Requires `DEEPSEEK_API_KEY`; without it the tab explains setup and speak cards are dormant everywhere (not counted or queued).
5. **Grammatik** lists all 35 topics by module with lesson pages (rules and German/English examples) and an **Üben** button that starts a topic-filtered session.
6. **Karten** lets you search/filter all cards by text, track, kind, grammar topic, module and state, and add your own. Custom cards go to module 0 and are introduced before the curriculum.
7. **Fortschritt** shows plan progress (seed cards only): dynamic card totals, vocabulary items seen/mature, Hören/Sprechen skill counts, grammar topics/exercises, per-track and per-module coverage, the 7-day due-review forecast and a 14-day activity chart. Custom cards are counted separately.
8. Set **Neue Karten pro Tag** on Heute (0–50, default 10). `0` pauses only new cards; due reviews continue. There is no cap on due reviews — a backlog after missed days is worked through at your own pace.

Day boundaries use UTC. `Tag N` is the elapsed days since `start_date` and keeps counting; there is no target date or frozen 90-day counter.

## Curriculum

12 ordered modules (themes: *Ankommen & Grundlagen* through *Prüfungs- & Alltagssimulation*):

| Strand | Items / cards |
|---|---:|
| Wortschatz (2,000 active items, 3 cards each: produce/speak/listen) | 2,000 items / 6,000 cards |
| Grammatik (35 topics with lesson + 8 exercises each) | 35 topics / 280 exercises |
| Situative Redemittel (original 300 cards: Arbeit 96, Alltag 96, Behörde 60, Sprache 48) | 300 cards |

Vocabulary modules 1–8 contain 167 items each, modules 9–12 contain 166 items each. Each item has a German term (nouns with article and plural; verbs with principal forms), an English/context prompt, a natural German example and an explanation. Every item generates three independently scheduled sibling cards sharing an `item_key`: `produce` (English/context → German), `speak` (same prompt, spoken) and `listen` (dictation of the example sentence).

The legacy 300 situation cards keep their external ids, review history and scheduling state; the original 48 `sprache` cards remain as they were and are not part of grammar-topic counts.

Seed files live in `priv/seed/`:

- `week_01.json` … `week_12.json` — original 300 situation cards
- `vocab/module_01.json` … `module_12.json` — item-centric vocabulary entries expanded by `GermanB1.Seed` into 3 cards each
- `grammar_topics.json` — the 35 lessons (rules + examples)
- `grammar_cards.json` — grammar exercise cards tagged with `grammar_topic`

Editing them and restarting `./run.sh` updates seed cards in place without touching review history or custom cards.

## Optional AI Coach

The **Coach** tab runs short roleplays for Behörde, Arbeit and Alltag using DeepSeek. It is optional; learning, cards, progress, grammar, Hören and all non-speaking stats work fully without it.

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

- **Lernen / Hören:** `listen` cards play the German example sentence and show a replay button; `recognize` cards offer `Prompt hören`, `produce`/`cloze`/`speak` offer `Antwort hören` after reveal, and `Beispiel hören` plays the German example sentence. English answers and blanked cloze prompts are never spoken.
- **Coach:** assistant roleplay replies have a `Vorlesen` button; it speaks the German reply, not the `Korrektur:` note.
- Speech uses rate `0.95`, prefers a `de-DE` German voice (on macOS: Anna), and cancels any previous utterance when you press another listen button. Voice quality and availability depend on your browser and OS.

### Sprechen (STT, optional)

In **Sprechen** (`/sprechen`) and the Coach chat, a microphone button (`Aufnehmen` / `Stoppen`) records up to 60 seconds and sends the clip to DeepSeek's speech-to-text endpoint (`POST /v1/tools/asr`) using the same `DEEPSEEK_API_KEY`. In Sprechen the transcript lands in an editable box for review — it is **never sent automatically** and never auto-rates.

- Requires `DEEPSEEK_API_KEY` (`.env`) and `ffmpeg` installed on the server for audio conversion (`brew install ffmpeg`; already present on this Mac).
- Browser requirements: `MediaRecorder` and `getUserMedia` (Chrome, Edge, Firefox, Safari). Microphone access needs a secure context; `http://localhost` counts, but access from another machine over plain HTTP would not. Allow microphone permission when prompted; if access is denied, the app shows `Bitte Mikrofonzugriff erlauben.`
- Server flow: upload (≤ 10 MB) → `ffmpeg` converts to 16 kHz mono 16-bit PCM WAV → DeepSeek ASR (German supported, auto-detected, batch/no streaming, ≤ 120 s per request) → transcript appended/returned to the UI. Temporary files are deleted after each request.
- DeepSeek ASR cost at the time of writing: **$0.116 per hour of audio** list price ($0.058 limited-time), billed per second. A daily 2-minute spoken answer is roughly $0.12/month at list price.
- **Privacy:** TTS stays in your browser/OS. Recordings are sent to DeepSeek for transcription and are not stored by the app; the same trust boundary applies as the text Coach. Use a local option like whisper.cpp if you want audio to stay on the machine.
- No pronunciation scoring or phoneme feedback: STT only gives a transcript; the speaking hint compares content words and you rate yourself. Missing mic, unsupported browser, denied permission, empty/short clips, conversion failures and ASR errors are handled with visible messages.

## Data and backup

Progress lives in `data/german_b1_dev.db` (override with `DATABASE_PATH`). To back it up, stop the app, then copy that file. Deleting it resets progress; the next `./run.sh` recreates and reseeds the database.

## Tests and checks

```bash
mix test
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
```

Tests use a separate SQLite test database and mock DeepSeek with `Req.Test`, so no network or API key is needed. Seed content tests validate all 2,000 vocabulary items, 6,000 derived cards, 35 grammar topics, 280 exercises and the preserved 300 situation cards.

## Project layout

- `lib/german_b1/study.ex` — settings, seeding, custom cards, browsing, queue filters, reviews, dashboard and grammar progress
- `lib/german_b1/scheduler.ex` — pure SM-2 variant scheduler
- `lib/german_b1/seed.ex` — loads seed JSON files and expands vocabulary items into produce/speak/listen cards
- `lib/german_b1/curriculum.ex` — fixed 12-module metadata (themes, tracks, weekdays)
- `lib/german_b1/grammar.ex` — static grammar topics and lessons
- `lib/german_b1/answer_check.ex` — dictation normalization/diff and speaking content-word hints
- `lib/german_b1/coach.ex` — optional DeepSeek chat client
- `lib/german_b1/speech.ex` — DeepSeek speech-to-text (ASR) client
- `lib/german_b1/audio.ex` — ffmpeg conversion to 16 kHz mono WAV
- `lib/german_b1_web/controllers/transcribe_controller.ex` — `POST /api/transcribe` upload endpoint
- `lib/german_b1_web/live/` — Today, Study (Lernen/Hören/Sprechen), Grammar, Cards, Progress, Coach LiveViews
- `assets/js/app.js` — LiveSocket plus browser TTS, study keyboard hook, autoplay and push-to-talk voice hook
- `priv/static/assets/css/app.css` — hand-written design system
- `priv/seed/` — legacy weekly JSON files, item-centric vocab module files and grammar files
- `docs/superpowers/specs/` — design docs; `docs/superpowers/plans/` — implementation plans

## Honest limits

- ~2,000 vocabulary items are a curated core B1 inventory, not every word on an official list; the app makes no exam guarantee and never labels you "B1 ready".
- The deck's ~6,580 scheduled cards are intentional: three skill cards per vocabulary item and independent SRS states. Daily workload is controlled by the new-card allowance; due reviews can be large.
- Listening uses browser/OS TTS dictation and checks spelling only; no audio history. TTS voice quality depends on your OS/browser.
- Speaking is transcript-based self-assessment via DeepSeek ASR; no pronunciation scoring or accent feedback. Without `DEEPSEEK_API_KEY`, Sprechen and speak cards are dormant while the rest of the app remains fully usable.
- The original 300 situation cards and 48 Sprache cards are preserved for continuity, so some grammar subject matter overlaps with the new grammar exercises.
- Single-user local app with no login; it binds to localhost. Do not expose it to a network.
