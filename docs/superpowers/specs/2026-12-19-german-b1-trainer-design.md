# B1 Kompass — German B1 in 90 days

Design doc, 2026-12-19

## Intent and why

A single-user, local study app for reaching a practical B1 level in German within three months, starting from rusty A2 with **20 minutes of study per day**. The learner needs German for three concrete situations:

1. **Behörde** — an appointment at the immigration office (Aufenthaltstitel, documents, questions, polite requests).
2. **Arbeit** — software-engineering work meetings (stand-up, planning, code review, incidents, opinions, disagreement).
3. **Alltag** — everyday life in Germany (doctor, pharmacy, housing, shopping, bank, transport, neighbours).

The app is used daily on a laptop via a browser. The main loop is Anki-style spaced repetition with a fixed, high-yield 12-week curriculum. Progress must survive restarts and be stored in SQLite. An optional AI roleplay coach adds speaking practice without becoming the core of the app.

The original request was Gleam + Lustre; the user switched the stack to **Elixir + Phoenix**. The product goals are unchanged.

## Goals

- A daily 20-minute session that is obvious to start and finish.
- 300 curated seed cards in a 12-week curriculum aligned to the three situations, with a working Anki-style scheduler.
- Persistent SQLite storage of cards, scheduling state, review history, settings and derived progress stats.
- Progress screens that show daily load, streaks, per-track coverage, forecast and curriculum position.
- Ability to add custom cards.
- Optional DeepSeek roleplay coach for the three situations, with the API key kept server-side; the app works fully without AI.
- One command to run locally; clean tests for scheduler, persistence, queue building and key LiveView flows.

## Non-goals

- No accounts, login, multi-user support, cloud sync or public deployment.
- No native mobile app, no browser extension, no desktop wrapper.
- No speech recognition, audio recording, pronunciation scoring, OCR or image cards.
- No official exam simulation or certification claim.
- No AI-generated deck written directly into the database and no AI-driven scheduling.
- No Postgres, Docker, Redis or other infrastructure for a single local user.

## Anti-goals

- AI must never be required to study or to see progress.
- Never expose the DeepSeek key to the browser, templates, logs or database.
- Do not call the user "B1 ready" from card counts; label completion honestly as plan progress.
- Do not flood a 20-minute user with unbounded new cards. Due reviews are not artificially capped: they are the learner's existing backlog and are worked down at their own pace.

## Constraints and environment

- macOS laptop; Elixir 1.20.5, Erlang/OTP 29, Phoenix installer 1.8.3, Node and SQLite are installed.
- Phoenix 1.8 app with LiveView, Bandit, Ecto and `ecto_sqlite3`.
- Default stack calls: Phoenix generator with `--database sqlite3`, LiveView, no Tailwind (hand-written CSS bundled by esbuild), no mailer, no gettext, no LiveView dashboard, no generated AGENTS.md. `req` is added for DeepSeek.
- Local HTTP server; default Phoenix URL `http://localhost:4000`.
- SQLite file under `data/`, default `data/german_b1_<env>.db`, overridable with `DATABASE_PATH`. Tests use their own throwaway SQLite database/file.
- All timestamps and "days" are UTC for consistency. Day boundary is UTC midnight. This is a deliberate simplification; no timezone database dependency.
- DeepSeek configuration: env vars `DEEPSEEK_API_KEY` (optional) and `DEEPSEEK_MODEL` (default `deepseek-flash`, the current chat model in DeepSeek's docs; `deepseek-v4-pro` is also valid). A gitignored `.env` is loaded by `./run.sh` if present; `.env.example` documents the vars.
- Daily routine: `./run.sh` loads `.env` if present, prepares deps/assets/database/migrations/seeds idempotently, then starts the server.

## Approaches considered

### A. Phoenix LiveView + Ecto SQLite3 (chosen)

One Elixir/Phoenix app. LiveViews handle dashboard, study queue, browsing, progress and coach chat. Scheduling and persistence live in a `Study` context; the scheduler is a pure module. DeepSeek is called from the server with `Req`. SQLite is the only datastore.

- **Why:** least moving parts, no separate API layer, server-side key handling, stateful study queue fits LiveView naturally, quick to build and test.
- **Tradeoff:** UI state lives in LiveView processes; acceptable for a single local user. LiveView interactivity needs the Phoenix JS client and WebSocket connection, which the generated app provides.

### B. Phoenix JSON API + separate JS SPA

- **Why not:** adds a second language/build chain and a duplicated data model; the original Lustre SPA was dropped, and this app has no public API consumers.

### C. Desktop wrapper (Tauri or similar)

- **Why not:** adds packaging/signing tooling for no benefit over opening `localhost:4000` in a browser tab.

## Product design

### Name and look

Working name: **B1 Kompass** ("Dein Weg durch Behörde, Arbeit und Alltag").

Visual direction: a warm, editorial study journal, not a generic SaaS dashboard.

- Warm paper background, near-black ink text, German red as primary accent, muted gold as secondary accent, one deep slate/ink tone for structure.
- Serif display type for German prompts and examples (system serif stack: Iowan Old Style / Palatino / Georgia); clean system sans for UI controls; small monospace labels for metadata and counts.
- Strong typographic hierarchy, numbered day badge, generous whitespace, focus on one action per screen.
- No external fonts, CDNs or images; works offline and loads fast.
- Responsive: sidebar navigation on desktop, compact top/bottom navigation on narrow screens.
- Subtle motion only (CSS transitions on reveal and progress bars); respect `prefers-reduced-motion`.

### Navigation and screens

Five destinations plus inline settings:

- **Heute** (`/`) — daily home.
- **Lernen** (`/lernen`) — focused review session.
- **Karten** (`/karten`) — browse/search/filter and add custom cards.
- **Fortschritt** (`/fortschritt`) — progress metrics and forecast.
- **Coach** (`/coach`) — optional DeepSeek roleplay.

#### Heute (dashboard)

Text sketch:

```
B1 KOMPASS                                    Tag 12 / 90

Guten Tag. Heute stehen 18 Karten an.          [ Lernen starten ]
Noch 4 neue Karten · 14 Wiederholungen · 0 Lernkarten

Streak 5 Tage        Gelernt 48 / 300        Reif 21
Behörde ███░░░ 12/60   Arbeit ██░░░░ 9/96   Alltag ███░░░ 17/96   Sprache ██░░░░ 10/48

Diese Woche: Woche 2 — Termine & Vergangenheit
Fällige Wiederholungen (7 Tage): Mo 14 · Di 22 · Mi 19 · Do 25 · Fr 21 · Sa 12 · So 9

Einstellungen: Neue Karten pro Tag [5 ▾]  [Speichern]
Ziel: 19.03.2027
```

- Shows greeting, day number of 90, target date, due review count, learning-due count, new cards left today, reviews done today.
- Primary CTA "Lernen starten" (goes to `/lernen`). Disabled/label changes to a reassuring "Für heute geschafft" state when nothing is due and no new cards remain.
- Streak, seed cards seen / 300, mature seed count, progress bar per track for seed cards. Custom cards are not mixed into the 300-card plan figures.
- Current curriculum week and theme; 7-day scheduled-review forecast (learning/review cards only, no projected new cards) labelled "Fällige Wiederholungen".
- Inline settings form: new cards per day (0–10, default 5). Saving updates the setting; 0 pauses new cards while reviews continue.
- If the target date has passed: the day counter freezes at "Tag 90 / 90", the label reads "Zielzeitraum erreicht — weiter üben", and `target_date` is never auto-extended. Reviews, streak and queue keep working normally.

#### Lernen (study session)

Session header shows remaining in queue, reviewed today, and a "Beenden" link back to Heute.

Card flow:

1. **Front:** track badge, week badge, card kind hint. Prompt large and centered. Button "Antwort zeigen" (Space/Enter).
2. **Back:** answer prominently, then example sentence (with German prompt styling), then optional explanation/hint. Four rating buttons with next-interval previews:
   - `1 Nochmal` (Again)
   - `2 Schwer` (Hard)
   - `3 Gut` (Good)
   - `4 Einfach` (Easy)
3. Rating persists immediately, advances to the next queued card, and never loses progress on refresh.
4. When the queue is empty: completion state with counts for the session and "Zur Übersicht" / "Nochmal prüfen" (refetch due + remaining new cards).

Keyboard shortcuts (active only on the study screen): Space/Enter reveals; 1–4 rate when revealed. Clicking works everywhere; shortcuts are displayed as hints. Ignore key events when focus is in an input/textarea.

Queue semantics:

- On mount, build queue = due `learning`/`review` cards with `due_at <= now` (ordered by due time, then id) followed by up to remaining new-card allowance from `new` cards ordered by `week ASC, position ASC, id ASC`.
  - Custom cards use `week = 0`, so they are introduced before curriculum cards.
  - There is no per-session or per-day cap on due reviews. The only daily cap is the new-card allowance. A large backlog is shown honestly and can be worked through across as many sessions as the learner likes; the completion state appears only when the queue is empty.
- On each rating, update scheduling in DB, insert a review log row, remove the card from the queue, then re-append the card at the end of the queue only if its new state is still `learning` (this covers Again/Hard, and Good while still in a learning step). Graduated/review cards leave the queue.
- Session state lives in the LiveView assigns; refreshing rebuilds from the database. If a learning card is still scheduled in the future and not yet due, rebuilding may omit it until due; that is acceptable.
- Daily new-card allowance = `max(new_per_day - new_cards_introduced_today, 0)`, where "introduced today" counts reviews with `prev_state = "new"` and `reviewed_at` since UTC midnight.

#### Karten (browse + custom cards)

- Search by text across prompt/answer/example.
- Filter by track, week (0/custom, 1–12, all), and state (all/new/learning/review).
- List/table shows prompt, answer (expandable or directly visible), track, week, kind, state, due date. Pagination or simple limit (e.g. 50 per page) with counts.
- "Eigene Karte" form: track, prompt, answer, example (optional), explanation (optional). Prompt and answer required. On save, creates a custom card (`source = "user"`, `week = 0`, `kind = "produce"`, next position), shows confirmation, and appears in list. Validation errors shown inline.

#### Fortschritt (progress)

- Day X of 90 (X frozen at 90 after the target date, with "Zielzeitraum erreicht — weiter üben"), target date, days remaining.
- Streak, reviews today, total reviews, seed cards seen / 300, mature seed cards (interval >= 21 days), plus custom cards seen / total as a separate line.
- All plan metrics (seen / 300, mature, per-track coverage, per-week completion) count `source = "seed"` cards only, with denominators 300 / 60 / 96 / 96 / 48 / 25 per week. Custom cards never appear in those numerators or denominators.
- Per-track seed coverage and per-week seed completion (seen / 25).
- 7-day upcoming **scheduled review** forecast (learning/review cards only, overdue grouped into today; no projected new cards) labelled "Fällige Wiederholungen", and 14-day review activity bar chart (CSS bars).
- Honest labels such as "Plan-Fortschritt" and "Karten gesehen"; no exam pass prediction.

#### Coach (optional AI roleplay)

- If no API key is configured: page explains how to set `DEEPSEEK_API_KEY` in `.env` and restart; rest of app unaffected.
- If configured: choose one of three scenarios:
  - **Behörde:** Aufenthaltstitel appointment — greet, explain purpose, answer questions about documents, ask for clarification.
  - **Arbeit:** software team meeting — stand-up update, explain a blocker, agree/disagree politely, ask for repetition.
  - **Alltag:** everyday situation — doctor, apartment viewing or similar practical conversation.
- Selecting a scenario starts a fresh chat with a fixed German starter message from the counterpart and a short English hint about the goal.
- User types German (or mixed) replies; chat is not persisted in SQLite and resets on reload. Last 12 messages are sent as context.
- DeepSeek system prompt: patient B1 German roleplay partner; stay in role; simple, short German (2–4 sentences, B1 level); do not switch to English unless asked; end each reply with a line `Korrektur: ...` correcting the learner's last German message briefly (or `Korrektur: —` when fine). The UI visually separates the roleplay reply and the correction if the line is present.
- Loading state while waiting, friendly error message on failure (history preserved), "Neu starten" button, disabled send while pending.
- No streaming required.

### Curriculum

12 weeks × 25 cards = **300 seed cards**. Per week:

- 8 Arbeit
- 8 Alltag
- 5 Behörde
- 4 Sprache (grammar and Redemittel)

Totals: 96 Arbeit, 96 Alltag, 60 Behörde, 48 Sprache.

At the default 5 new cards/day, all 300 cards are introduced in 60 days; the remaining 30 days consolidate reviews and leave room for Coach practice and custom cards. The user can raise the limit up to 10 or lower it if reviews exceed 20 minutes.

Each week has a theme; cards must match it:

| Week | Theme | Focus examples |
|---|---|---|
| 1 | Ankommen & Grundlagen | Vorstellung, Präsens, W-Fragen, erste Büro-/Alltagsphrasen |
| 2 | Termine & Vergangenheit | Perfekt, Stand-up-Status, Anmeldung |
| 3 | Wohnen & Fälle | Dativ/Akkusativ, Wechselpräpositionen, Aufenthaltstitel-Unterlagen |
| 4 | Meinung & Nebensätze | Modalverben, weil/dass, Arzt/Apotheke |
| 5 | Höflichkeit & Gewohnheiten | trennbare Verben, Imperativ, E-Mails/Slack, Bank/Post |
| 6 | Vergleichen & Bedingungen | Komparativ, wenn/obwohl, Code-Review, Einkaufen/Reisen |
| 7 | Probleme & Erklärungen | Präteritum (sein/haben/Modalverben), deshalb/trotzdem, Incidents, Wohnungssuche/Formulare |
| 8 | Wünsche & Vorschläge | Konjunktiv II (könnte/würde/sollte), Meeting-Vorschläge, Restaurant/Nachfragen |
| 9 | Prozesse & Gesundheit | Relativsätze, Passiv Präsens, Deployment/Prozesse, Arzttermin/Antrag |
| 10 | Diskutieren & Telefonieren | Verben mit Präpositionen, Widersprechen, Behörden-Telefonat, Alltagsprobleme |
| 11 | Zusammenfassen & Ziele | damit/um zu, indirekte Fragen, Präsentation, Meinung/Gefühle |
| 12 | Prüfungs- & Alltagssimulation | Wiederholung, Rollenspiel Behörde/Meeting/Alltag, Redemittel |

Card types (`kind`):

- `recognize`: German prompt → English meaning (e.g., "die Frist" → "the deadline").
- `produce`: English/context prompt → German answer (e.g., "Can you repeat that, please? (polite)" → "Könnten Sie das bitte wiederholen?").
- `cloze`: German sentence with exactly one `___` blank → missing word/phrase.

Every card has `prompt`, `answer`, `example` (natural German example sentence using the target language, ideally work/immigration/everyday context; can be the completed cloze sentence), and `explanation` (short English hint, grammar note or register warning). Content rules:

- Target high-frequency B1 vocabulary, chunks and Redemittel relevant to the three situations; no obscure words.
- Natural, correct German with umlauts and ß; answers unambiguous; English prompts indicate register (formal/informal) where it matters.
- Mix of types per week, weighted to production for meeting/immigration phrases.
- No duplicate prompts in the seed deck; each week delivers its stated track counts.
- It is acceptable that cards are authored as part of the build; they are study material, not official exam content.

Seed files: `priv/seed/week_01.json` … `week_12.json`, each a JSON array of objects:

```json
{
  "id": "w01-arbeit-01",
  "week": 1,
  "track": "arbeit",
  "kind": "produce",
  "prompt": "Can you repeat that, please? (polite)",
  "answer": "Könnten Sie das bitte wiederholen?",
  "example": "Könnten Sie das bitte wiederholen? Ich habe den letzten Satz nicht verstanden.",
  "explanation": "Könnten ist Konjunktiv II von können — the standard polite form in meetings."
}
```

- `id` is a stable external id used for idempotent seeding (`wNN-<track>-<NN>`).
- `position` is assigned from the order in the file (0-based).
- Seeding is idempotent: existing seed cards are updated by content fields without touching state or reviews; new cards are inserted with a fresh `new` card state. Custom cards are never touched.

### Scheduling rules (Anki-style SM-2 variant)

Pure module (`GermanB1.Scheduler`) with state struct/map:

- `state`: `"new" | "learning" | "review"`
- `due_at`: UTC datetime (nil for new)
- `interval_days`: integer, 0 until graduated, >= 1 in review
- `ease`: float, default 2.5, floor 1.3
- `repetitions`: integer, default 0
- `lapses`: integer, default 0
- `step`: integer, default 0

Ratings: `again = 1`, `hard = 2`, `good = 3`, `easy = 4`.

Learning step delays: step 0 = **1 minute** (Again) / **6 minutes** (Hard repeat), step 1 = **10 minutes** (Good/Hard).

Transitions (all times computed from `now`):

| Current | Rating | New state | Step | Interval days | Due | Other |
|---|---|---|---|---|---|---|
| new | again | learning | 0 | 0 | now + 1m | — |
| new | hard | learning | 0 | 0 | now + 6m | — |
| new | good | learning | 1 | 0 | now + 10m | — |
| new | easy | review | 0 | 4 | now + 4d | reps + 1 |
| learning step 0 | again | learning | 0 | 0 | now + 1m | — |
| learning step 1 | again | learning | 0 | 0 | now + 1m | — |
| learning step 0 | hard | learning | 0 | 0 | now + 6m | — |
| learning step 1 | hard | learning | 1 | 0 | now + 10m | — |
| learning step 0 | good | learning | 1 | 0 | now + 10m | — |
| learning step 1 | good | review | 0 | `max(1, interval_days)` (new => 1, lapsed keeps reduced interval) | now + interval d | reps + 1 |
| learning any | easy | review | 0 | `max(4, interval_days)` | now + interval d | reps + 1 |
| review | again | learning | 0 | `max(1, round(interval * 0.2))` | now + 1m | lapses + 1, ease = max(1.3, ease - 0.2) |
| review | hard | review | 0 | `max(1, round(interval * 1.2))` | now + interval d | ease = max(1.3, ease - 0.15), reps + 1 |
| review | good | review | 0 | `max(1, round(interval * ease))` | now + interval d | reps + 1 |
| review | easy | review | 0 | `max(1, round(interval * ease * 1.3))` | now + interval d | ease + 0.15, reps + 1 |

Clarifications:

- For review `easy`, use the current ease before the +0.15 increase when computing the interval.
- `interval_days` on lapsed cards carries the reduced interval through learning, so graduation after a lapse does not reset a mature card to 1 day (unless the reduced interval is 1).
- Ease floor is always 1.3.
- A "preview" function returns the next interval label for each rating (e.g., "1 Min", "10 Min", "1 Tag", "4 Tage", "12 Tage"), used on the rating buttons. Labels are in German, singular/plural correct (`1 Tag`, `2 Tage`).
- Interval arithmetic uses days = 86,400 seconds.

### Data model

SQLite via Ecto. Tables:

**cards**

- `id` integer primary key
- `external_id` string, nullable, unique index (seed cards only)
- `prompt` text not null
- `answer` text not null
- `example` text null
- `explanation` text null
- `track` string not null, one of `"arbeit" | "alltag" | "behoerde" | "sprache"`
- `kind` string not null, one of `"recognize" | "produce" | "cloze"` (custom cards default `"produce"`)
- `week` integer not null (1–12 for seed cards; 0 for custom)
- `position` integer not null default 0
- `source` string not null, one of `"seed" | "user" | "ai"` (only `seed`/`user` created in v1)
- `inserted_at`, `updated_at`

**card_states**

- `id` integer primary key
- `card_id` integer not null, unique, FK → cards (on delete cascade)
- `state` string not null default `"new"`
- `due_at` UTC datetime null
- `interval_days` integer not null default 0
- `ease` float not null default 2.5
- `repetitions` integer not null default 0
- `lapses` integer not null default 0
- `step` integer not null default 0
- `introduced_at` UTC datetime null (set on first rating)
- `inserted_at`, `updated_at`

**reviews**

- `id` integer primary key
- `card_id` integer not null, FK → cards (on delete cascade)
- `rating` integer not null (1–4)
- `prev_state` string not null
- `new_state` string not null
- `reviewed_at` UTC datetime not null
- `interval_after` integer not null default 0
- index on `reviewed_at`, index on `(card_id, reviewed_at)`

**settings**

- Single row keyed `id = 1`.
- `new_per_day` integer not null default 5 (validated 0–10)
- `start_date` date not null (set to UTC date on first setup/seed)
- `target_date` date not null (start_date + 90 days)
- `inserted_at`, `updated_at`

All seed cards get a `card_states` row at seed time with defaults (`new`). Custom cards get the same on creation. The single settings row is created on first use/seed if missing.

### Context and code structure

- `GermanB1.Study` — public context API:
  - cards CRUD/list/filter/search; add custom card; seed import
  - `get_settings/0`, `update_settings/1`
  - `build_queue/1` (now) returning cards with state + previews
  - `review_card/3` (card id, rating, now) transactional: update state, insert review, return updated card+state
  - `dashboard/1` (now) returning all Today/Progress metrics
  - integrity: rating validates 1..4, card must exist, custom card changeset validates required fields/enums.
- `GermanB1.Scheduler` — pure functions: `new_state/0`, `apply/3` (state + rating + now), `preview/2` (labels), helpers for interval formatting. No Ecto or clock calls inside.
- `GermanB1.Coach` — `configured?/0`, `scenarios/0`, `reply/2` (scenario id + messages) using `Req` to DeepSeek; parses reply; returns `{:ok, text}` or `{:error, reason}`. No DB writes.
- Schemas: `GermanB1.Study.Card`, `CardState`, `Review`, `Setting`.
- Web:
  - `GermanB1Web.Layouts` / `app.html.heex` and `app.css` for shell/navigation.
  - LiveViews: `TodayLive` (`/`), `StudyLive` (`/lernen`), `CardsLive` (`/karten`), `ProgressLive` (`/fortschritt`), `CoachLive` (`/coach`).
  - Shared function components for badges, progress bars, rating buttons, card display.
  - Router with `live "/"`, `live "/lernen"`, etc.; no auth plugs beyond generated browser pipeline.
- Generated Phoenix pieces that are unused (mailer, gettext, dashboard, default PageController, default assets) are removed to keep the app small.

### DeepSeek integration

- Verified against current DeepSeek docs (2026-12-19): OpenAI-compatible `POST https://api.deepseek.com/chat/completions` with model `deepseek-flash` (overridable via `DEEPSEEK_MODEL`, e.g. `deepseek-v4-pro`), `messages`, `temperature`, `max_tokens`, `stream: false`, and `thinking: %{type: "disabled"}` for low-latency roleplay. Parser reads `choices[0].message.content`.
- Read key at call time; never log request headers or key. Error reasons shown to the user are generic and useful: missing key, timeout/network, rate limit/unauthorized, invalid response.
- Timeout around 30 seconds; limit messages to last 12; max tokens enough for a short roleplay reply + correction (around 400).
- Tests mock HTTP (e.g., `Req.Test`) and never call the real API.

## Testing and verification

- `mix test`: ExUnit suite using a throwaway SQLite database.
  - Scheduler unit tests: every table row transition, ease floor, lapse interval carry, preview labels/plurals, day arithmetic.
  - Context tests: seeding 300 cards idempotently, custom card creation/validation, queue ordering (due first, custom week 0, week/position ordering), daily new allowance, review transaction writes log + state, streak and forecast calculations, settings validation.
  - LiveView tests: Today renders metrics and settings update works; Study reveals, rates via clicks/keyboard events, persists across remount, completion state; Cards filters/search and custom card creation; Coach shows setup hint without key and mocked conversation flow with key; Progress renders without crashing.
  - Coach test with mocked HTTP success and failure.
- Verification commands before completion: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test`, `mix assets.build`, boot server and smoke-test routes (HTTP 200 and a real review round-trip against SQLite confirmed by querying the DB).
- Seed verification test: exact 300 cards, 25 per week, correct per-track counts per week, unique ids/prompts, required fields present, cloze prompts contain exactly one `___`, tracks/kinds/weeks in allowed ranges.

## Delivery and run experience

- Repository initialized in `/Users/fabio.esposito/workspace/german` (currently empty, not a git repo), code under project root.
- `./run.sh` is the single entry point: loads `.env` if present, gets deps, creates/migrates DB, runs idempotent seeds, builds assets, starts `mix phx.server`. README explains first run, URL, `DEEPSEEK_API_KEY`, data file location/backup, and `mix test`.
- `.gitignore` excludes `_build`, `deps`, `data/*.db*`, `.env`, logs and generated temp files.
- `docs/superpowers/specs/` holds this design; implementation plan lives alongside in `docs/superpowers/plans/`.

## Risks and honest limits

- 20 minutes/day is below the typical time needed to move from A2 to solid B1; the app maximizes high-yield input, recall and formulaic speaking practice, but real listening/speaking exposure outside the app is still needed.
- The seed deck is authored study material, not an official B1 curriculum or exam guarantee.
- AI roleplay is optional practice; replies may contain mistakes, so the UI includes a brief note that corrections are practice hints, not certified grading.
- UTC day boundaries can make "today" roll over at an unusual local hour; acceptable for v1.
- Single-user local HTTP with no auth: bound to localhost and not intended for exposure to a network.

## Calls made (so they can be checked)

- 300 seed cards (25/week, 12 weeks) rather than 360; 5 new/day default, adjustable 0–10.
- No cap on due reviews; only new cards are capped. A backlog is worked through at the learner's pace.
- Plan metrics count seed cards only; custom cards are reported separately.
- The 7-day forecast covers scheduled learning/review due dates only, not projected new cards.
- After the target date the day counter freezes at 90 and the target date is not auto-extended.
- Tracks: `arbeit`, `alltag`, `behoerde`, `sprache`; custom cards use week 0 and come first.
- SM-2 variant with 1m/6m/10m learning steps and Again/Hard/Good/Easy; interval previews shown.
- Single AI feature: roleplay coach (no AI card generation, no persistence of chat).
- Hand-written CSS, no Tailwind/daisyUI; custom typography with system fonts.
- No auth, no audio, no deployment tooling.

## Left to the builder

- Writing all 300 seed cards and choosing the exact wording.
- Exact visual styling within the stated direction, component structure and CSS details.
- Specific Ecto query shapes, migration details, pagination size, and test helpers.
- Exact DeepSeek request/response details after checking current docs.
