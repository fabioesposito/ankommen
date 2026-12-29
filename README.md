# Ankommen

A local Phoenix LiveView app for getting comfortable **speaking and understanding German in everyday situations**. It uses a mission-first method: each week you prepare one real situation (neighbours, bar, café, travel, work, authorities) in a 60-minute daily session — 10 min Töne, 25 min Chunks, 15 min Rollenspiel, 10 min Capture — and capture what you actually needed into your own image/audio cards. No grammar theory pages.

The seed library covers four scenarios:

- **Nachbarn & Hund** — small talk with neighbours, the weather, your dog and life in the building
- **Alltag** — restaurant, café, bar, hotel and travel: ordering, asking questions, booking, paying and small problems
- **Bürgeramt & Ausländerbehörde** — appointments, registration, documents, residence permit and polite follow-up questions
- **Fintech-Team** — stand-up, code review, deployments and incidents in a software team

**17 seeded missions** form a six-month arc: weeks 1–4 social/service basics, weeks 5–8 travel and invitations, weeks 9–16 work German, weeks 17–24 Behörde prep. A deadline mission (`Termin: Niederlassungserlaubnis`) defaults to six months after your start date, has an editable document checklist and a countdown, and its Behörde missions become the suggested plan in the final six weeks.

The seed deck has **1,368 cards**: 156 practical sentence/chunk items (each expanding to four scheduled cards: `produce`, `speak`, `understand`, `listen`), 248 scenario words (three cards each), 12 guided dialogues (3 per scenario, 8 turns each), 17 mission templates and a minimal-pair/sound cheat-sheet seed. Alltag gained a 12-phrase + 8-word bar/transit top-up. Cards are scheduled with an Anki-style SM-2 variant and all progress is stored in SQLite.

## Quick start

Requirements: Elixir 1.18+ with Erlang/OTP (tested with Elixir 1.20.5 / OTP 29). SQLite comes via the `exqlite` NIF; no separate database server is needed.

```bash
./run.sh
```

Open <http://localhost:4000>. The first run fetches dependencies, creates `data/ankommen_dev.db`, runs migrations, imports the scenario seed deck and builds assets. Later runs reuse the same database. Seeding replaces stale seed cards (old exam-deck cards and their states/reviews are deleted automatically) while keeping your own custom cards and their history.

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
- To back up, stop the container first (`docker compose stop app`), then copy `/app/data/ankommen_prod.db` out of the container (`docker compose cp app:/app/data/ankommen_prod.db ./backup.db`), then `docker compose start app`.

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

1. **Heute** shows `Tag N`, the current mission (title, situation, progress), the Behörde deadline countdown when set, the four session blocks and the next-mission hint:
   - **Töne (10 Min)** — minimal-pair listening drill and backchaining for the current mission's sentences.
   - **Chunks (25 Min)** — SRS queue: due reviews from any card plus new cards from the current mission (and your own personal cards first).
   - **Rollenspiel (15 Min)** — matching Dialoge and Coach roleplay for the current mission.
   - **Capture (10 Min)** — write down what you actually needed or heard as a personal card with an optional image; it enters SRS immediately and links to the current mission.
   - Also shows the weekly input tip, streak, card stats, 7-day due forecast and settings.
2. **Missionen** lists the seeded six-month arc and your own missions: mark current, done/reopen, set or clear a target date, open the detail page for checklist items and card picker (add/remove library or personal cards), and see per-mission progress.
3. **Töne** runs three minimal-pair rounds (hear one word, pick A/B), backchaining of up to two current-mission sentences (shortest suffix to full sentence), and a German sounds cheat sheet with IPA, examples and tips. A readable fallback stays usable when the browser has no speech synthesis. There is no pronunciation scoring.
4. **Lernen** shows one card at a time from the unified queue:
   - `Leertaste` or `Enter` reveals the answer; `1` Nochmal · `2` Schwer · `3` Gut · `4` Einfach rates the card.
   - Kinds: `produce` (English/context cue → German), `speak` (say the answer aloud), `understand` (hear a German sentence, then check its meaning) and `listen` (dictation of a German sentence).
   - Personal cards can show an uploaded image on the card front. Learning cards come back later in the same session; finished cards leave the queue. Keyboard shortcuts are ignored while typing in a field or focused button.
5. **Dialoge** runs short guided conversations grouped by scenario (12 dialogues, 8 turns each); `/dialoge?scenario=<slug>` filters to one scenario:
   - Partner turns are **audio-first**: the German line plays via browser TTS with replay, slow replay (`Langsam`, rate 0.7), "Text anzeigen" and "Übersetzung" toggles.
   - Your turns show an English cue, then you answer by microphone (if `DEEPSEEK_API_KEY` is set) or by typing. `Prüfen` compares content words, shows what matched/missed and reveals the model German answer + English translation before you continue with **Weiter**.
   - Dialogues never write reviews or card states. Without a key, typed answers work fully; microphone setup is explained inline.
6. **Coach** offers optional DeepSeek roleplay for the four scenarios (Nachbarn & Hund, Alltag, Behörde, Fintech-Team) with short replies and gentle `Korrektur:` hints. `/coach?mission=<id>` starts directly in a mission's roleplay using its prompt; missions with a scenario reuse that scenario's starter.
7. **Szenarien** is the library: all four scenarios with progress and detail pages containing phrase list, dialogues, vocabulary list and quick actions: **Ganze Szene üben**, **Sätze üben**, **Wortschatz üben**.
8. **Hören** and **Sprechen** run focused sessions over `listen` and `speak` cards; both accept `?scenario=<slug>` (e.g. `/hoeren?scenario=nachbarn`). Speak cards are dormant when no DeepSeek key is configured.
9. **Karten** lets you search/filter all cards by text, track, kind, scenario, content type (Sätze/Wortschatz), module and state, and add your own cards with an optional image upload (jpeg/jpg/png/webp, max 5 MB).
10. **Fortschritt** shows scenario-first plan progress: per-scenario phrase/word coverage, skill breakdown (Produzieren, Sprechen, Verstehen, Hören), mature counts, custom cards separately, the 7-day due-review forecast and a 14-day activity chart.
11. Set **Neue Karten pro Tag** on Heute (0–50, default 6). `0` pauses only new cards; due reviews continue with no cap. Due reviews always come from all cards; the current mission only limits which new seed cards enter the queue. Filtered sessions (`?scenario=`, Hören, Sprechen) keep the old all-cards behavior.

Day boundaries and `Tag N` use UTC; `Tag N` is elapsed days since `start_date` and keeps counting.

## Curriculum and seed files

Scenario order is fixed: `nachbarn` → `alltag` → `behoerde` → `arbeit`.

| Strand | Per scenario | Total |
|---|---:|---:|
| Phrases (full utterances/chunks; 4 cards each: produce/speak/understand/listen) | 36 items (alltag: 48) | 156 items = 624 cards |
| Words (3 cards each: produce/speak/listen) | 60 items (alltag: 68) | 248 items = 744 cards |
| Dialogues (8 turns: 4 partner + 4 learner) | 3 dialogues | 12 dialogues |
| Mission templates | — | 17 missions |
| Sound drill seed | — | 13 minimal pairs + 12 sounds |

Alltag's top-up adds 12 phrases (`p-alltag-37`..`p-alltag-48`, bar and transit) and 8 words (`w-alltag-61`..`w-alltag-68`). Every scenario card uses `week` = scenario order (1–4); scenario UI shows the scenario title. Seed files live in `priv/seed/scenarios/<slug>.json` with metadata, inline `words`, `phrases` and `dialogues`; `priv/seed/missions.json` holds the 17 mission templates (arc, position, scenario, `coach_prompt`, `item_keys`, checklist, deadline flag); `priv/seed/sounds.json` holds minimal pairs and the sounds cheat sheet. Each dialogue learner turn has a `cue` (shown before answering) and `en` (model translation shown after check/reveal).

Validation is strict: exactly four scenarios, 36 phrases + 60 words + 3 dialogues each (alltag: 48 phrases + 68 words), globally unique ids/terms/prompts, noun articles and example target forms, derivation rules for phrase/word card groups, dialogue role/cue/en structure, unique mission seed keys/positions with one deadline mission, and non-empty sound seed fields. Seed mission sync creates missing missions whose item keys resolve to seed cards, repairs only `source: :seed` card links, and never overwrites learner edits to titles, situations, checklists, target dates or coach prompts; user card links are preserved. Editing the JSON files and restarting `./run.sh` updates seed cards without touching review history, custom cards or learner-edited missions; seed cards whose ids disappear are removed along with their states/reviews and seed mission links.

## Optional AI features

**Dialoge** microphones and **Coach** (including mission roleplay via `/coach?mission=<id>`) use DeepSeek via `DEEPSEEK_API_KEY`. Everything else — mission plan, learning, Töne, Hören, typed Dialoge, scenarios, cards, uploads, progress — works without a key.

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

Progress lives in `data/ankommen_dev.db` (override with `DATABASE_PATH`). Personal card images live next to it in `data/uploads/` (random filenames, jpeg/jpg/png/webp, max 5 MB) and are served read-only at `/uploads/:file`; they are included in the Docker volume `b1_data`. To back up, stop the app, then copy both the database file and the uploads directory. Deleting the database resets progress; deleting uploads leaves cards in place without images. The next `./run.sh` recreates and reseeds the database.

## Tests and checks

```bash
mix test
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
```

Tests use a separate SQLite test database and mock DeepSeek with `Req.Test`, so no network or API key is needed. Seed tests validate all four scenario files, the 1,368 derived cards, the 17 mission templates and sound seed, strict dialogue/phrase/word rules, seed replacement that removes stale seed cards while preserving custom cards and learner-edited missions, mission-scoped queue rules, uploads (type/size/traversal), Töne drills and mission context for Coach/Dialoge.

## Project layout

- `lib/ankommen/study.ex` — settings, seeding, custom cards, browsing, mission-scoped queue, reviews, dashboard and scenario progress
- `lib/ankommen/missions.ex` — per-profile missions: CRUD, seed sync/repair, arc/deadline suggestions, checklist, card links, progress
- `lib/ankommen/missions/` — `Mission`, `MissionCard`, `ChecklistItem` schemas
- `lib/ankommen/mission_seed.ex` — mission template loader/validator
- `lib/ankommen/sound_drill.ex` — minimal-pair rotation, backchaining segments and drill builder
- `lib/ankommen/uploads.ex` — local image storage for personal cards
- `lib/ankommen/input_ideas.ex` — weekly input suggestion rotation
- `lib/ankommen/scheduler.ex` — pure SM-2 variant scheduler
- `lib/ankommen/seed.ex` — scenario loader, validation, phrase/word expansion and seed replacement entrypoint
- `lib/ankommen/curriculum.ex` — track labels and weekday helpers
- `lib/ankommen/answer_check.ex` — dictation normalization/diff and speaking content-word hints
- `lib/ankommen/coach.ex` — optional DeepSeek chat client with four scenarios and mission contexts
- `lib/ankommen/speech.ex` — DeepSeek speech-to-text (ASR) client
- `lib/ankommen/audio.ex` — ffmpeg conversion to 16 kHz mono WAV
- `lib/ankommen_web/controllers/transcribe_controller.ex` — `POST /api/transcribe` upload endpoint
- `lib/ankommen_web/controllers/upload_controller.ex` — read-only `GET /uploads/:file`
- `lib/ankommen_web/live/` — Today, Missions, Mission, Tones, Study (Lernen/Hören/Sprechen), Dialogue, Scenario, Cards, Progress, Coach LiveViews
- `assets/js/app.js` — LiveSocket plus browser TTS, study keyboard hook, autoplay and push-to-talk voice hook
- `priv/static/assets/css/app.css` — hand-written design system
- `priv/seed/scenarios/` — the four scenario JSON files
- `priv/seed/missions.json`, `priv/seed/sounds.json` — mission arc templates and sound-drill seed
- `docs/superpowers/specs/` — design docs; `docs/superpowers/plans/` — implementation plans

## Honest limits

- 404 scenario items / 1,368 cards and 17 missions are a practical core for the four situations, not exhaustive coverage. The bar/transit top-up covers common lines only; Capture and your own cards fill the rest.
- Browser TTS is synthetic, not real human dialogue audio; voice quality depends on OS/browser. Listening to real speakers outside the app still matters. If the browser cannot speak, Töne falls back to readable pair words/IPA and the sounds table.
- Töne is self-checked listening discrimination and repeating, not pronunciation scoring; there is no phoneme feedback. Speaking in Karten/Study is transcript-based self-assessment. Without `DEEPSEEK_API_KEY`, microphones and speak cards are dormant while Dialoge and Coach text work.
- Images are uploaded by you for personal cards only; seed cards keep their English cues. There is no image search or AI image generation.
- Missions are per profile and personal cards stay private to the profile that created them. Seed mission templates are shared from `priv/seed/missions.json`; learner edits to a seeded mission survive later seed syncs.
- The old formal-B1 exam deck and grammar pages are removed; there is no archive or restore toggle.
- There is no session log, timer or push reminder; the 60-minute split is guidance and missed days just bring due reviews back.
- Multiple passwordless profiles on a home LAN: anyone on the network can access all profiles, and uploaded images are served unauthenticated from `/uploads/:file` under random filenames. Uploads are stored unencrypted on the server. Do not expose it to the internet. Microphone features require HTTPS (localhost or a TLS proxy) as noted in Sprechen.

## License

MIT — see [LICENSE](LICENSE).
