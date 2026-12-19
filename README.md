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
- `lib/german_b1/coach.ex` — optional DeepSeek client
- `lib/german_b1_web/live/` — Today, Study, Cards, Progress, Coach LiveViews
- `priv/static/assets/css/app.css` — hand-written design system
- `priv/seed/` — the 12 weekly card files
- `docs/superpowers/specs/` — design doc; `docs/superpowers/plans/` — implementation plan

## Honest limits

- 20 minutes a day is below the usual pace for reaching solid B1 from A2. This app makes those 20 minutes count with high-yield vocabulary, phrases and grammar recall, but real listening and speaking practice outside the app still matters.
- The 300 cards are authored study material, not an official B1 curriculum or an exam guarantee.
- Single-user local app with no login; it binds to localhost. Do not expose it to a network.
- No audio playback, speech recognition or pronunciation scoring in v1.
