# Mission-first German method — design

Date: 2026-12-29
Status: proposed
Supersedes the primary-plan emphasis (not the engine or content library) of
`2026-12-19-day-to-day-speaking-design.md`.

## Intent and why

The learner wants to speak German in real life — neighbours, people at a bar,
groceries, restaurants, travel — and later hold his own at work. The current
app is a scenario deck: 1,296 pre-made cards in four scenarios, a scenario-first
dashboard, one SRS queue, Dialoge, Coach, TTS and optional DeepSeek voice.
After two sessions (19 reviews, all `nachbarn`, no custom cards) the learner
stopped.

The learner describes himself this way:

- learns like he learns tech: read/watch a bit, then solve his own real problem;
- disengages when there is too much theory;
- has about 1 hour per day;
- has a hard deadline: renew his permanent residency at the Bürgeramt in
  six months.

`Fluent Forever` notes that match him: learn phrases/chunks, not isolated
words; direct German ↔ meaning (images/audio) instead of translation; recall
just before forgetting; pronunciation early (minimal pairs, backchaining, IPA
as a helper); personal cards beat pre-made ones; diverse input and real
conversation. Notes that do not fit: a top-down 2,500-word frequency course and
up-front theory — that is the same "study the system first" shape that makes
him drift.

So the method flips from "work through a deck" to "prepare for this week's real
situations": mission-first, practice by doing, zero theory pages, daily speech
from day one, and the 6-month Behörde deadline as a fixed anchor in the plan.

## Goals

- Missions are the main unit: one real situation at a time (e.g. "Beim Nachbarn
  klingeln", "Im Café bestellen", "Termin im Bürgeramt"), with a short
  situation description, its phrase/word set, an optional target date, and an
  optional checklist.
- One current mission drives new cards; due reviews from any card still show
  every day (SRS is never blocked by mission switching).
- Today becomes a 60-minute session with four blocks, in this order:
  1. **Töne (10 min)** — pronunciation warm-up for today's mission.
  2. **Chunks (25 min)** — SRS cards from the current mission + due reviews.
  3. **Rollenspiel (15 min)** — matching Dialoge and/or Coach roleplay, out
     loud (mic if DeepSeek key, typing otherwise).
  4. **Capture (10 min)** — write down what you actually needed/heard today as
     a personal card, optionally with a photo; it enters SRS immediately.
- Six-month arc of seeded missions mapped onto the existing library:
  weeks 1–4 social/service survival (neighbours, café/restaurant, dog/building,
  bar/restaurant), weeks 5–8 going further (hotel/travel, restaurant problems,
  invitations/neighbours), weeks 9–16 work German (stand-up, code review,
  deployment/incident, colleague small talk), weeks 17–24 Behörde deadline
  prep. One mission per week early on, user-adjustable.
- Behörde deadline mission: created for every profile with a default target
  date of 6 months from profile start (editable), countdown on Today, its own
  checklist (typical Niederlassungserlaubnis documents, fully editable) and
  final-6-weeks focus where its missions become the suggested current missions
  and Coach can play the clerk.
- Sound training without theory: minimal-pair listening drills (seeded German
  pairs), backchaining of the current mission's sentences, and one compact
  German-sounds cheat sheet with IPA + example audio. No IPA course.
- Personal cards: image + audio-first (TTS reads the German answer), created
  from Capture or Karten; they are prioritised in the new-card queue and can
  belong to a mission.
- Input habit supported lightly: one rotating weekly suggestion on Today/mission
  (series, podcast, YouTube with/without subtitles), no tracking required.
- Keep everything that already works: SM-2 scheduler and card states, strict
  seed validation, profiles, Dialoge, Coach, TTS/ASR, custom cards, library
  access to all four scenarios, all existing progress.

## Non-goals

- No pronunciation scoring, phoneme analysis or accent grading (STT transcript
  only, as today).
- No AI-generated images, image search or stock photos: images are uploads
  from the learner's own device.
- No grammar course, theory pages, exam simulation, certificate claim, or new
  language.
- No frequency-list engine and no 2,500-word course; seed missions slice the
  existing curated scenario vocabulary and capture fills gaps.
- No new scenarios, no rewritten seed dialogues, and no new authoring beyond
  the mission templates, sound-drill data and the agreed alltag top-up
  (12 phrases + 8 words for bar small talk and transit/travel; see below).
- No session log, timers, push reminders, streaks changes, mobile app, cloud
  sync, passwords, or new external services/dependencies.
- No media/subtitle integration or progress tracking for input.
- No real human audio recordings; TTS stays the listening voice.

## Anti-goals

- Do not make the learner study the system before saying anything.
- Do not lock a day behind all four blocks: on a short day, SRS + Töne must
  still work; blocks are launches, not gates.
- Do not delete or hide the existing scenario library, custom cards, review
  history or progress.
- Do not break offline/no-key use: everything except microphone and Coach works
  without `DEEPSEEK_API_KEY`.
- Do not present TTS, typed answers or self-checked drills as native-speaker
  ability.

## Approaches considered

### A. Real-life missions (chosen)

The app runs a weekly situation mission with the four-block hour, personal
image/audio capture, early sound training and the 6-month Behörde deadline.
Fits "solve my own problem" learning, zero theory, and gives a concrete reason
to speak every day.

- Tradeoff: needs a mission model, a Today redesign, uploads, a sound drill and
  mission-scoped queues; seed mission slices must be authored from existing
  content.

### B. Fluent Forever engine (rejected)

Frequency-first 2,500 words, full pronunciation course, personal image cards,
grammar as needed. Rejected: abstract start, effectively theory/deck study, and
it ignores the four real-life situations and the deadline.

### C. Input-first immersion (rejected)

Series/YouTube/subtitles mining plus conversation. Rejected: fun but weak on
structured speaking output and depends on a media habit the learner did not
mention.

## Method in detail

### Cadence

- ~60 min/day, 6–7 days/week; missed days are normal — SRS due cards simply
  reappear, streak keeps counting from actual reviews.
- One mission per week early (weeks 1–16), then the deadline mission's phases in
  the final 6 weeks. The arc is a suggestion: the learner can pick any mission
  as current, create their own, or stay on one for longer.
- Every day, capture is the bridge: whatever real conversation happened (or was
  missed) becomes a personal card that stays in SRS.

### The four blocks

1. **Töne (10 min).** A short warm-up: 2–3 minimal-pair discrimination rounds
   (hear one word, pick which; both directions), then backchain 1–2 sentences
   from the current mission: hear full sentence slow, repeat the last chunk,
   then the next chunk back to the start, then the whole sentence. Self-checked.
   One cheat sheet page lists German sounds with IPA and example audio, to be
   glanced at, never studied as a course.
2. **Chunks (25 min).** The existing SM-2 queue with two changes: new cards
   come from the current mission (and captured personal cards, first), while
   all due reviews from any card appear. Small workday budgets: default
   `new_per_day` 6 instead of 10.
3. **Rollenspiel (15 min).** Current mission links to its scenario's Dialoge
   and to Coach with a mission-specific opening/role (e.g. clerk checking
   documents). Speaking aloud is encouraged; mic when the key exists, typing
   otherwise; no grading.
4. **Capture (10 min).** Two fields — "Was willst du sagen?" (prompt/cue) and
   "Auf Deutsch" (answer), plus optional image — creates a personal card linked
   to the current mission and enters the new queue with priority.

### Six-month arc (seed missions)

Mission templates live in seed data and reference existing phrase/word item
ids by scenario slice; seed sync creates/repairs them per profile. Suggested
arc (titles are German, slices chosen by builder from existing items):

| Weeks | Missions (examples) |
|---|---|
| 1–4 | Nachbarn begrüßen & Wochenende; Hund & Haus; Café & Restaurant bestellen; Abend an der Bar |
| 5–8 | Hotel & Reise; Im Restaurant reklamieren/zahlen; Einladung & Hilfe im Haus; Small Talk mit Fremden |
| 9–16 | Stand-up-Update; Code Review & Nachfragen; Deployment & Incident; Kollegen-Small-Talk |
| 17–24 | Behörde: Unterlagen & Fragen; Termin & Anmeldung; Aufenthaltstitel verlängern; Nachfragen & Probleme; generalprobe mit Coach |

- Agreed content top-up in `priv/seed/scenarios/alltag.json`: 12 new phrase
  items (6 bar small talk/ordering, 6 train/airport/hotel transit) and 8 new
  words (bar + transit), taking alltag to 48 phrases and 68 words and the
  deck to 156 phrases (624 cards) + 248 words (744 cards) = 1,368 cards.
  Strict seed validation and seed tests are updated to the new per-scenario
  counts (48 phrases / 68 words for alltag, unchanged 36/60 for the other
  three; 156/248 totals). IDs follow existing conventions
  (`p-alltag-37…48`, `w-alltag-61…68`) and keep item groups/card expansion
  rules. Existing items are not deleted or renumbered.
- The Behörde deadline mission is a seed mission with `target_date` defaulting
  to profile start + 6 months, editable. Its checklist starts with typical
  renewal documents and is editable.
- When a target date is within 6 weeks, Today suggests the Behörde missions as
  current and Coach adds the clerk role; before that it sits as countdown in
  the mission list.

### What changes in the app

- **Today (`/`)** — becomes the mission session: current mission card (title,
  situation, optional countdown), the four blocks with suggested minutes and
  their links (Töne `/toene`, Lernen `/lernen`, Rollenspiel `/dialoge` /
  `/coach`, Capture form), due/new counts, next-mission hint, weekly input tip,
  settings and streak kept compact. The scenario grid moves off Today to
  `/szenarien` (kept as "Bibliothek").
- **Missions (`/missionen`, detail `/missionen/:id`)** — list arc missions and
  custom ones, mark current, mark done, set/clear target date, edit checklist,
  create custom mission, pick cards from the library or attach personal cards,
  edit title/situation. Progress per mission (cards seen/total). A mission
  marked done auto-advances `current_mission_id` to the next incomplete
  suggested mission in arc order (or clears it if none); due reviews stay
  available and a done mission can be reopened.
- **Töne (`/toene`)** — minimal-pair round + backchaining for current mission +
  sounds cheat sheet.
- **Lernen (`/lernen`)** — mission-scoped new cards (personal first), all due
  reviews, image shown on card fronts when present; existing `?scenario=`
  library sessions unchanged.
- **Karten (`/karten`)** — custom cards gain optional image upload; list shows
  image thumbnail; personal cards can be attached to missions.
- **Dialoge / Coach** — accept a mission context; Coach gets the mission's
  optional `coach_prompt` role (templates carry one; custom missions without
  the field fall back to the existing scenario prompt plus mission title and
  situation); Dialoge suggest the scenario match.
- **Navigation** — Heute, Missionen, Töne, Lernen, Dialoge, Coach, Karten,
  Fortschritt, Szenarien/Bibliothek.

### Data model

- `cards.image_path` (nullable string): uploaded image for custom cards only.
- `missions`: `id`, `profile_id` (cascade), `seed_key` (nullable; nil for user
  missions), `title`, `situation`, `scenario` (nullable enum), `arc` (string:
  `start` / `travel` / `work` / `behoerde` / `custom`), `target_date` (nullable
  date), `coach_prompt` (nullable text), `done_at` (nullable utc), `position`
  integer, timestamps.
- `mission_cards`: `mission_id`, `card_id`, `source` enum `[:seed, :user]`
  (unique mission/card pair, cascade on either).
- `mission_checklist_items`: `mission_id`, `label`, `done` boolean, `position`.
- `settings.current_mission_id` (nullable FK to missions, on delete set nil).
- Uploads: `data/uploads/<uuid>.<ext>` (env override `UPLOADS_PATH` not needed;
  derive next to `DATABASE_PATH`), served read-only under `/uploads/...`;
  accept jpeg/png/webp up to 5 MB; no processing, no EXIF stripping promise
  beyond what the upload library does.
- Seed files: `priv/seed/missions.json` (templates: seed_key, title, situation,
  scenario, arc, position, coach_prompt, item_keys, checklist, deadline flag),
  `priv/seed/sounds.json` (minimal pairs + cheat-sheet sounds/examples).
  Seed mission slicing logic stays server-side (module under `Ankommen`), not
  in the DB schema.
- Seed sync (called on profile creation, startup for existing profiles, and
  after seed card import; idempotent):
  - Create missing seed missions for the profile. Never overwrite an existing
    seed mission's title, situation, checklist, target date or coach prompt —
    learner edits win; template changes only apply to newly created missions.
  - Repair only `mission_cards` with `source: :seed` from the template
    (`item_key`s resolved to current cards); `source: :user` links are never
    touched; deleted seed cards cascade out of seed links; stale seed links are
    removed, missing ones added.
  - A mission removed from `missions.json` is kept (no data loss).
  - The deadline mission's `target_date` defaults to the profile's
    `settings.start_date` + 6 months on creation and is editable afterwards.

### Arc and deadline rules

- Suggested mission = first incomplete seed mission by `position`, skipping
  `arc: "behoerde"` missions unless the deadline mission's target date is
  within 6 weeks (then Behörde missions become suggested ahead of the rest).
- The deadline mission is a seed mission (`arc: "behoerde"`, deadline flag) that
  carries its own cards plus the document checklist and the countdown; other
  `arc: "behoerde"` missions are its prep sessions.
- Custom missions (`arc: "custom"`) sit at the end of the list; selecting any
  mission as current is always allowed.

### Queue and scheduling rules

- SM-2 scheduler, card state and review tables unchanged.
- Due reviews: all cards with due time reached, regardless of mission.
- New cards: `CardState.state == new` for cards linked to
  `settings.current_mission_id`, plus personal cards (linked to the active
  mission, another mission, or unlinked — unlinked personal cards still
  count), capped by `new_per_day`; personal cards sort before seed cards.
- Personal/custom cards stay private to the profile that created them, exactly
  as today (`cards.profile_id` belongs to the creator; no states or visibility
  for other profiles).
- No mission chosen yet → fall back to the existing all-cards queue (no
  dead-end).

### Error/edge cases

- No TTS available in browser: Töne and audio buttons fall back to text
  (existing pattern); backchaining shows the chunk text instead of audio.
- No `DEEPSEEK_API_KEY`: Rollenspiel uses typed Dialoge and Coach text; mic
  buttons stay hidden/explained as today.
- Upload rejected (wrong type, too big, missing): friendly German error, card
  still saves without image.
- TTS/upload files removed/missing: card renders without image, no crash.
- Target date passed and mission not done: countdown shows "überfällig", no
  lockout; mission stays available.
- Seed mission IDs missing after a seed edit: sync repairs or removes stale
  mission links without touching progress/custom cards.
- Profile with existing progress: migration/seed sync creates seed missions and
  sets the first incomplete one current; reviews untouched.
- Mission marked done with unsettled cards: due reviews still appear; done
  missions can be reopened.

### Verification

- Seed tests validate `missions.json` references (every item_key exists, arc
  order unique) and `sounds.json` shape.
- Context tests: seed mission creation/idempotent sync per profile; activation
  and done/reopen; queue scoping (due from all, new from current, personal
  priority); capture card with mission link and image; checklist toggles;
  target-date default/override; upload validation.
- LiveView tests: Today mission blocks/render, /missionen list and actions,
  /toene drill events, capture flow with/without image, study card with image,
  library scenario sessions still work, no-key fallbacks.
- `mix test`, `mix format --check-formatted`, `mix compile --warnings-as-errors`,
  `mix assets.build`.

## Honest limits

- TTS is synthetic; pronunciation is self-checked discrimination (minimal
  pairs) and repeating — no accent feedback.
- Images only on personal cards; seed cards keep their English cue (no mass
  image authoring).
- The top-up covers the common bar/transit lines only (~12 phrases + 8 words);
  it is not exhaustive travel or nightlife coverage — Capture fills the rest.
- Real conversation with people is still the point; the app is rehearsal and
  memory, not a substitute.
- LAN trust boundary and stored uploads are plaintext on the server as today.

## Left to the builder

- Exact item slices for each mission template (from existing phrase/word ids).
- Minimal-pair word list and cheat-sheet contents (checked for correctness).
- UI layout details, LiveView component split, upload implementation using
  Phoenix LiveView 1.1 `allow_upload`.
- Migration details for existing single profile.
