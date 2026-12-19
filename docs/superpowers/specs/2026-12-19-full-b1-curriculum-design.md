# B1 Kompass — full B1 vocabulary, grammar and skills expansion

Design doc, 2026-12-19

## Intent and why

The first version was scoped to 300 cards in a fixed 90-day / 20-minute plan. The
learner now wants a complete B1 curriculum independent of any time limit:

- **~2,000 active lexical items** (within the 1,500–2,400 range) that the learner can
  recall and produce, not just recognize.
- **Systematic B1 grammar**: all core B1 structures with a short lesson and practice
  cards per topic.
- **Structured listening and speaking practice** integrated into the same spaced
  repetition system, not just optional side features.

The existing app (Phoenix LiveView + Ecto/SQLite, SM-2 variant scheduler, browser
TTS, DeepSeek Coach with ASR) stays the foundation. The three situations — Behörde,
Arbeit, Alltag — remain central, but no longer constrain the deck to 300 cards.

## Goals

- A ~2,000-item vocabulary deck; each item is a headword or fixed chunk with German
  answer, English/context prompt, a natural German example sentence, and an
  explanation (gender/plural, verb forms, register).
- Each vocabulary item produces three independently scheduled cards:
  - `produce` — written active recall (English/context → German term),
  - `speak` — spoken active recall (same prompt → microphone → ASR transcript),
  - `listen` — sentence dictation (browser TTS plays the example sentence → typed).
- A grammar strand of ~35 B1 topics, each with a static short lesson (rules +
  examples, stored in the repo) and ~8–10 scheduled exercise cards (`cloze`,
  `produce`, `recognize`). A `/grammatik` overview and topic pages with a "Üben"
  action that starts a topic-filtered session.
- Unified SRS queue for all card kinds; dedicated Hören and Sprechen tabs run
  filtered sessions over `listen` / `speak` cards while sharing the daily new-card
  allowance.
- Keep the original 300 situation cards (external ids, progress and history
  untouched) as curated Redemittel integrated into the same curriculum modules.
- Flexible pacing: no 90-day target date and no frozen day counter. Elapsed day,
  dynamic totals and per-track/per-module progress replace the fixed 300 / 25 / 90
  denominators.
- Existing custom cards, scheduling, stats, TTS and Coach behavior keep working.

## Non-goals

- No accounts, multi-user, sync, mobile app or public deployment.
- No official exam simulation, certificate claim or "B1 ready" prediction.
- No new AI feature beyond reusing the existing DeepSeek ASR endpoint for `speak`
  cards. The deck is not generated or modified at runtime.
- No pronunciation/phoneme scoring (ASR gives a transcript only).
- No separate SRS/table for skill components: each `listen`/`speak` sibling is a
  normal card with its own `card_states` row; the scheduler is unchanged.
- No grammar exercise types beyond cards (no drag-and-drop, no free-text essay
  grading).

## Anti-goals

- Never block core vocabulary/grammar study when DeepSeek is not configured:
  speaking cards simply don't enter the queue and `/sprechen` shows setup hints.
- Do not silently discard review history for the existing 300 cards.
- Do not count cards or sight words as proof of B1; keep honest labels.
- Do not flood the learner: only the daily new-card allowance is capped; due reviews
  stay uncapped as before.

## Approaches considered

### 1. One SRS engine with skill-specific card kinds (chosen)

Vocabulary items, grammar exercises, dictation (`listen`) and spoken prompts (`speak`)
are all cards in the existing `cards` + `card_states` pipeline. New `/hoeren`,
`/sprechen`, `/grammatik` surfaces are filtered views/sessions over the same queue.

- Why: structured listening/speaking are genuinely spaced-repetition scheduled;
  one scheduler, one review log, one progress model; the existing TTS/ASR pieces
  are reused directly.
- Tradeoff: three cards per vocabulary item (~6,000 cards), so the daily allowance
  controls cards rather than words, and progress distinguishes items from cards.

### 2. Practice outside SRS

Vocabulary/grammar in SRS; listening/speaking as unscheduled daily drills generated
from due cards.

- Why not: listening and speaking would never be rescheduled; weak retention.

### 3. Per-skill SRS state per word

Independent state for reading/listening/speaking per word.

- Why not: effectively the same three rows as option 1 but with a far more complex
  bespoke data model; option 1 already gives independent scheduling per sibling card.

## Curriculum structure

### Modules instead of calendar weeks

The existing `week` column (1–12) becomes the **module number** (1–12) and keeps the
existing 12 themes from `Curriculum` (`Ankommen & Grundlagen` … `Prüfungs- &
Alltagssimulation`). Modules are ordered curriculum units, not calendar weeks. UI
labels use "Modul" where "Woche" meant a calendar week; card ordering remains
`week ASC, position ASC, id ASC`.

- All new vocabulary items, grammar topics and existing situation cards are assigned
  to one module 1–12 matching the theme.
- Existing card `week` values and external ids stay valid; the 300 original cards are
  kept and their state/history is preserved on reseed.

### Vocabulary deck (~2,000 items)

- Target **2,000 lexical items** (within the requested 1,500–2,400 range).
- Inventory scope follows the Goethe-Zertifikat B1 word list as a coverage checklist,
  plus Arbeit/Alltag/Behörde domain terms. All translations, example sentences and
  explanations are authored for this app (the reference list is not copied with its
  examples).
- Item types: nouns (article in the answer, plural in explanation, e.g. answer
  `die Frist`, explanation `die Frist, -en`), verbs (infinitive answer; 3rd-person and
  Perfekt forms plus separable prefix noted in explanation), adjectives/adverbs,
  function words, and fixed phrases/chunks.
- Track: new track `wortschatz` for all vocabulary items. Existing tracks
  `arbeit`, `alltag`, `behoerde`, `sprache` remain for the 300 situation cards and
  grammar exercises (`sprache`).
- Each vocabulary item derives exactly three cards with stable external ids and a
  shared `item_key`:
  - `<id>-produce`: kind `produce`; `prompt` = English/context cue; `answer` = German
    term; `example` = German example sentence; `explanation` = forms/register note.
  - `<id>-speak`: kind `speak`; same prompt/answer/example/explanation as `produce`.
  - `<id>-listen`: kind `listen`; `prompt` = `"Höre und schreibe den Satz."`;
    `answer` = the item's German example sentence (this is also the TTS audio text);
    `example` = the same sentence; `explanation` = the item's explanation shown
    after reveal.
- Seed authoring format is item-centric to avoid triplicating data:
  `priv/seed/vocab/module_01.json` … `module_12.json`, each a JSON array of:
  ```json
  {
    "id": "v0001",
    "module": 1,
    "type": "noun",
    "term": "die Frist",
    "prompt": "the deadline (e.g. at the Behörde)",
    "example": "Die Frist für den Antrag läuft am Freitag ab.",
    "explanation": "die Frist, -en; die Frist läuft ab = the deadline expires."
  }
  ```
  Optional `example_form` declares the surface form of the target used in the
  example when it is inflected, separated or takes a different article (e.g.
  `"example_form": "stimmt ab"` for term `"abstimmen"`, `"der Frist"` for `"die
  Frist"`); it defaults to `term`. The validator requires `example` to contain the
  declared form (case-insensitive, punctuation/whitespace-normalized). This is the
  checkable "example uses the target" rule.
  A shared seed loader expands items into the three card maps before
  `Study.import_seed/1`; IDs are unique and deterministic.

### Grammar strand

- 35 B1 grammar topics across the 12 modules (e.g. Verbklammer/trennbare Verben,
  Perfekt, Präteritum, Modalverben, Dativ/Akkusativ, Wechselpräpositionen,
  Artikeldeklination, Adjektivendungen, Komparativ/Superlativ, Nebensätze mit
  weil/dass/wenn/obwohl/ob/indirekte Fragen, Relativsätze, um zu/damit, Passiv
  Präsens, Konjunktiv II, Verben mit Präpositionen, reflexive Verben, Futur,
  Konnektoren deshalb/trotzdem/trotz, Genitiv, n-Deklination, Finalsätze,
  Redemittel-Register).
- `priv/seed/grammar_topics.json`: static topic objects:
  ```json
  {
    "id": "perfekt",
    "module": 2,
    "title": "Perfekt",
    "summary": "one-line goal",
    "sections": [
      {"heading": "Bildung", "text": "...", "examples": [{"de": "Ich habe ...", "en": "..."}]}
    ]
  }
  ```
  Rendered as text (escaped, no raw HTML). Loaded by a small `GermanB1.Grammar`
  module; no DB table.
- Exercise cards in `priv/seed/grammar_cards.json` as normal card objects with an
  extra `grammar_topic` slug; track `sprache`, module matching the topic, kinds
  `cloze`/`produce`/`recognize`, ~8–10 cards per topic (~300–350 total).
- The original 48 `sprache` cards (mixed grammar drills and Redemittel) stay
  untouched and untagged: they keep their ids/content in the legacy 300-card set,
  count only toward the existing `sprache` track, and are not included in grammar
  topic counts, lessons or topic-filtered sessions. Grammar progress and topic
  exercise totals come only from `grammar_topic`-tagged cards. Overlap in subject
  matter between legacy cards and new exercises is acceptable; prompts must remain
  globally unique.
- `/grammatik`: topics grouped by module with seen/total exercise counts and a short
  lesson page `/grammatik/:id` with "Üben" linking to a topic-filtered study session.

### Pacing and settings

- Remove the fixed 90-day plan: `settings.target_date` is dropped; the dashboard
  shows elapsed `Tag N` (unbounded) and no target-passed freeze logic.
- `new_per_day` stays the single control but range widens to **0–50**, default **10**
  (one vocabulary item = 3 cards; 10 cards/day ≈ 3 words/day plus grammar/Redemittel).
  Setting is validated; existing rows keep their value.
- Totals per track/module/vocabulary items are **dynamic**, computed from seed cards
  in the database (no hardcoded 300/25/96/48 constants).

## Study interactions

### Queue and filtered sessions

- `Study.build_queue/1` keeps due-first + new-allowance semantics, ordered by
  module/position. `speak` cards are available only when `Speech.configured?()` is
  true. When it is false, speak cards are **dormant everywhere**: excluded from due
  counts, the queue, forecast, `new_left`, "ready for today" and new-card
  introductions, regardless of their stored state (`new` or previously reviewed).
  They become active again, with state/history intact, once the key is configured;
  the rest of the app remains fully usable without AI.
- `/lernen` is the unified queue with kind-specific card fronts/backs.
- `/hoeren` = study session filtered to `kind = listen`; `/sprechen` = filtered to
  kind `speak` (shows setup instructions when ASR is not configured);
  `/grammatik/:id` "Üben" = filtered to `grammar_topic = id`. Filtered sessions use
  the same daily new allowance and review transaction; due/new selection order and
  SRS behavior are unchanged.
- Existing `recognize`/`produce`/`cloze` cards keep their current flow, TTS buttons
  and keyboard shortcuts.

### Listen (dictation)

- Front: prompt "Höre und schreibe den Satz.", a play button and best-effort autoplay
  of `answer` via browser TTS (German voice, existing rate 0.95); text input and
  "Prüfen"; "Antwort zeigen" skips.
- On check, compare normalized input vs `answer`: trim, collapse whitespace,
  lowercase, ignore punctuation; umlauts and ß must be spelled correctly. Correct →
  record rating `good` automatically and show the sentence as success. Incorrect →
  reveal the expected sentence with a simple word diff and record `again`.
- If speech synthesis is unavailable, the card reveals the sentence with normal
  rating buttons instead of dead-ending (`no-speech` class already exists).
- Listening has no hidden audio dependency: TTS is local; no API key required.

### Speak (spoken recall)

- Reuses the existing push-to-talk hook (`VoiceInput` in `assets/js/app.js`) and
  `POST /api/transcribe` (ffmpeg + DeepSeek ASR) generalized so the hook works in
  study cards, not only Coach. Transcript is never auto-submitted as a review.
- Front: English/context prompt, microphone button; after recording the transcript
  appears in an editable box. On "Prüfen", compare normalized transcript tokens with
  the expected `answer` (ignoring punctuation/case, counting required content words)
  and show matched/missing words as a hint alongside the full answer; the learner
  picks the rating (suggested default: `good` when all content words match, else
  `again`). No pronunciation scoring is implied.
- Without DeepSeek key: `/sprechen` explains how to configure it (as Coach does);
  in `/lernen` speak cards are not queued.

### Cards and browsing

- `Karten` search/filter gains kind filter (`alle`, `produce`, `listen`, `speak`,
  `cloze`, `recognize`) and grammar-topic filter; track filter includes `wortschatz`;
  table shows kind and (for vocabulary) the shared item id is discoverable via
  search across prompt/answer/example/explanation. Pagination/filters adapt to ~6,600
  cards; custom card creation unchanged.

## Progress and dashboard

- `Heute` and `Fortschritt` replace `/300`, `/90` and hardcoded totals:
  - `Tag N`, streak, due reviews, new cards left, reviews today/total as today;
  - "Karten gesehen / Gesamt" and "Reif" over all seed cards dynamically;
  - **Wortschatz**: lexical items seen / 2,000 (an item is seen when its `produce`
    card is no longer `new`; mature when that card's interval ≥ 21 days), plus
    per-skill lines for `Hören` and `Sprechen` (cards seen/mature);
  - **Grammatik**: topics started / 35, plus exercise cards seen;
  - per-track coverage with dynamic totals (Wortschatz shows items; other tracks
    show cards) and per-module progress with dynamic totals;
  - 7-day forecast and 14-day activity unchanged; custom cards still separate.
- No projected "B1 readiness", target date or day denominator. Honest label
  "Plan-Fortschritt".

## Data model changes

Migration on SQLite (existing tables preserved):

- `cards`: add nullable `item_key` (string, indexed) and `grammar_topic` (string,
  indexed). Existing `week` semantics become module number; allowed range stays
  1–12. Ecto enums extend: new `kind` values `listen`, `speak`; new `track` value
  `wortschatz`. Custom cards still default `week 0`, kind `produce`, track user's
  choice (including `wortschatz`).
- `settings`: drop `target_date`; `new_per_day` validation 0–50, default 10.
  `start_date` retained.
- `card_states`, `reviews`: unchanged; each sibling card gets its own `card_states`
  row and reviews work identically.
- Seed loading: a `GermanB1.Seed` loader used by both `Run`/`mix run priv/repo/seeds.exs`
  and `Release.seed!` reads existing `week_*.json`, `grammar_cards.json`,
  `vocab/module_*.json` (expanded to 3 cards/item) and validates every seed entry
  before calling `Study.import_seed/1`. Seeding stays idempotent and never touches
  `card_states`/`reviews` of existing cards; new cards get fresh `new` state.
- `GermanB1.Grammar` loads/validates `grammar_topics.json` at startup/on use and
  exposes topics, lookup and topic-level counts from `Study`.

## Testing and verification

- Scheduler tests unchanged.
- Seed content tests:
  - original 300 situation cards still valid and counts unchanged (tracks
    arbeit 96, alltag 96, behoerde 60, sprache 48 for that file set);
  - vocabulary: exactly 2,000 items, unique item ids, 12 module files, each item
    has all fields, valid type/module, nouns have an article in `term`, examples
    contain the term (inflected forms allowed where explained), expansion yields
    exactly 6,000 cards with unique external ids and shared `item_key`; derived
    `listen` answer equals example;
  - grammar: exactly 35 topics, ids referenced by ≥1 card, every exercise has valid
    kind/cloze (exactly one `___`), card module matches topic module, 8–10 cards per
    topic;
  - full-deck `import_seed` idempotency and state/history preservation across
    re-import, including derived cards.
- Context tests: dynamic dashboard totals, elapsed day without upper bound,
  settings 0–50 validation, queue ordering includes/excludes speak based on ASR
  configuration, filtered queue by kind/grammar topic, review persistence unchanged.
- LiveView tests: listen card autoplay/check flow (correct → good review, wrong →
  again + expected sentence), manual fallback without TTS; speak flow with mocked
  ASR transcript and self-rating, setup hint without key; `/grammatik` overview and
  topic page + Üben link; filtered `/hoeren` and `/sprechen` sessions; Cards kind /
  grammar filters; updated Today/Progress copy with no `/300` or `/90`.
- Content/UI checks: German prompts/answers render escaped; no hardcoded `300`, `25`
  or `90` remains in planning logic/UI except content references.
- Verification commands: `mix format --check-formatted`,
  `mix compile --warnings-as-errors`, `mix test`, `mix assets.build`; boot server
  and smoke-test routes + one typed/listen/speak review round-trip against SQLite.

## Content authoring and sources

- Vocabulary inventory is a curated B1 list (Goethe B1 Wortliste as coverage
  checklist plus work/immigration/everyday terms), ~2,000 items distributed across
  12 modules (roughly 165–170 items/module).
- Examples/explanations are authored study material committed as static JSON;
  offline generation/tooling may be used to draft, but committed seeds are the
  source of truth and pass the validation tests above. No runtime AI writes cards.
- Existing `week_*.json` files remain editable and re-seedable as today.

## Honest limits

- ~2,000 items is the core B1 inventory, not every word on an official list;
  completion is never presented as "B1 ready".
- Listening uses browser/OS TTS (voice quality/availability varies); dictation
  accuracy checks spelling only, with no audio playback history.
- Speaking is transcript-based self-assessment; no pronunciation scoring, accent
  feedback or auto-grading. Speaking requires a DeepSeek API key; without it the app
  remains fully usable for reading, listening and grammar.
- The 7,000-card apparent size is intentional: three skill cards per word and
  independent SRS states; daily workload is controlled by `new_per_day` and due
  reviews can be large, as before.
- Single-user local app on localhost; no auth.

## Calls made (so they can be checked)

- Target 2,000 lexical items (middle of 1,500–2,400); 3 derived cards per item
  (`produce`, `speak`, `listen`), all scheduled by the existing SM-2 scheduler; new
  track `wortschatz`.
- Keep the original 300 cards and their IDs/history; modules reuse the 12 themes
  and `week` column, but calendar weeks and the 90-day target are removed.
- 35 grammar topics with static lessons in `grammar_topics.json` and ~8–10 exercise
  cards each under track `sprache` with `grammar_topic` slug.
- Listening = typed dictation of the item's example sentence via browser TTS;
  speaking = ASR transcript + content-word hint + self-rating; speak cards only
  queued when DeepSeek is configured.
- Settings `new_per_day` 0–50, default 10, still counts cards.
- Legacy `sprache` grammar cards stay untagged; grammar topic totals use only new
  `grammar_topic`-tagged cards.
- Unconfigured speak cards are dormant in every metric (queue, due counts, forecast,
  readiness, new allowance), not only when `new`.
- Example-uses-target validation uses optional `example_form` (default `term`)
  matched case-insensitively with normalized whitespace/punctuation.
- Filtered sessions (`/hoeren`, `/sprechen`, grammar Üben) share the unified queue
  logic and daily new allowance.
- Original design's non-goals updated: speech input/output and Docker/voice features
  already exist; this doc adds scheduled speaking/listening and grammar lessons.

## Left to the builder

- Exact wording/selection of the 2,000 vocabulary items, 35 grammar lessons and
  exercise cards within the rules above.
- Exact module distribution per topic/word, component structure, CSS for new
  Listen/Speak/Grammatik screens, and diff rendering details.
- Normalization edge cases (umlauts, punctuation, ß) and content-word matching
  thresholds, covered by unit tests.
- Pagination/filter query shapes and migration implementation details.
