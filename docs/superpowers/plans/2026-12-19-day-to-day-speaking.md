# Day-to-Day Speaking Refocus Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make B1 Kompass a scenario-first day-to-day speaking app with four curated scenarios (Nachbarn & Hund, Alltag, Behörde, Fintech-Team), guided audio-first dialogue practice, focused Coach scenarios — and delete the old exam-oriented 2,000-word/grammar/300-card deck completely.

**Architecture:** Extend `cards` with `scenario`/`item_type`, add `understand` card kind, drop `grammar_topic`. `GermanB1.Seed` reads only `priv/seed/scenarios/*.json`, expands each scenario's phrase items to 4 skill cards and word items to 3 cards, and `Study.replace_seed/1` imports the new deck while deleting stale seed cards (and their states/reviews), preserving custom cards. Old deck JSON files, grammar module/routes/pages, archive references and their tests are deleted. Existing SM-2 engine, TTS/ASR hooks and LiveView patterns are reused; new `ScenarioLive` + `DialogueLive` screens, scenario-first Today/Progress and refocused Coach are added.

**Tech Stack:** Elixir 1.20.5 / OTP 29, Phoenix LiveView 1.8.3, Ecto + `ecto_sqlite3`, Req + `Req.Test`, Jason, esbuild, browser SpeechSynthesis/MediaRecorder, ffmpeg + DeepSeek ASR (existing).

**Spec:** `docs/superpowers/specs/2026-12-19-day-to-day-speaking-design.md`

## Global Constraints

- Scenario fixed order: `nachbarn=1`, `alltag=2`, `behoerde=3`, `arbeit=4`. Every card of a scenario (phrases and words) gets `week` = that index. Loader emits per scenario phrases in file order then words in file order; positions follow loader order.
- Content totals: 4 scenario files; per scenario **36 phrases**, **60 words** (inline, no old vocab references), **3 dialogues × 8 turns** (4 partner + 4 learner, alternating `partner` first, `you` last). Totals: 144 phrases → 576 cards (produce/speak/understand/listen), 240 words → 720 cards (produce/speak/listen); seed deck is **1,296 cards (384 item_keys) and nothing else**.
- Phrase fields: `id` (`p-<slug>-NN`), `prompt` (English situational cue), `english` (English meaning), `answer` (German utterance), `explanation`. Word fields: `id` (`w-<slug>-NN`), `type` (noun/verb/adjective/adverb/function/phrase), `term`, `prompt`, `example`, `explanation`, optional `example_form`. Dialogue fields: `id` (`d-<slug>-NN`), `title`, `goal`, `turns`; partner turn has `role/de/en`; learner turn has `role/cue/de/en`. Learner `cue` is shown before answering; `en` is the model translation shown only after check/reveal.
- Cards: `week` stays required 1..12; `scenario` values `nachbarn|alltag|behoerde|arbeit` (nil for custom); `item_type` values `phrase|vocab` (nil for custom); custom `source: :user` cards and their states/reviews are never deleted or rewritten. Old deck is deleted completely: no archive mode, no `include_general`, no general seed cards; `grammar_topic` column/code/routes/tests removed; old files `priv/seed/week_*.json`, `priv/seed/vocab/`, `priv/seed/grammar_*.json`, `lib/german_b1/grammar.ex`, grammar LiveViews/tests deleted.
- Seed sync: `GermanB1.Seed.seed!/0` loads/validates scenarios and calls `Study.replace_seed/1`, which imports updates/inserts and deletes every `source: :seed` card whose `external_id` is not in the new deck, explicitly deleting its `card_states` and `reviews`; custom cards/states/reviews stay. `Release.seed!/0` and `priv/repo/seeds.exs` call `Seed.seed!/0`.
- Queue: default queue = scenario cards (all four) + custom cards (`source: :user`); `scenario: slug` filter includes only that scenario (custom excluded); `item_type: "phrase" | "vocab"` further narrows; `speak` cards dormant when `Speech.configured?/0` false; `build_queue` allowance/count_new_introduced honor these rules.
- Progress: scenario vocab item seen/mature = its `produce` card (state != new / interval >= 21); phrase item seen = any of its skill cards non-new; phrase mature = all currently active skill cards (dormant speak excluded when unconfigured) non-new with interval >= 21; `Study.scenario_progress/0` reports per-scenario phrase/word counts + per-skill counts. Dialogues never write reviews/card states.
- Dialog speech: partner turns audio-first (German text hidden behind "Text anzeigen", English behind "Übersetzung"); no `speechSynthesis` reveals text instead of blocking; mic only when DeepSeek configured, typed textarea always available; tests `async: false` with env restore, mock HTTP, never call network; key server-side only.
- Work on a new worktree/branch from fresh `main` under `.worktrees/`; commit after every task. All UI copy German; no raw HTML from seed.

## Review Focus

1. **Old deck deletion with custom preservation:** migrating/reseeding an existing DB removes all old seed cards, their states and reviews, drops `grammar_topic`, preserves custom cards and their states/reviews, deletes old files/routes/tests, and no old deck data remains in seed, DB, UI or nav.
2. **Malformed scenario content:** wrong file set/counts, duplicate ids/terms/prompts across scenarios, bad phrase/word fields, word rule violations (noun article, example target), bad dialogue role order/missing cue/de/en, broken phrase-derived understand/listen relationships, unknown scenario tags all fail loudly at validation/load.
3. **Dialogue correctness:** always starts with partner turn, learner sees `cue` but not `en` before check/reveal; blank input never checks/advances; partial input shows missing words + model answer then continues only via Weiter; ASR errors keep the turn; typed fallback works without key; no review/card_state rows; speech synthesis missing reveals partner text.
4. **Audio/understand edge cases:** `understand` plays German `example` (never answer before reveal), `listen` plays answer; no `speechSynthesis` auto-reveals via hook; reveal/rate flows record exactly one review; wrong dictation still forced Again path.
5. **Queue/progress edges:** scenario filter excludes custom while default includes it; dormant speak cards excluded from active phrase maturity/skills and restored with key; scenario replace_seed removes stale seed cards for both old archive ids and removed scenario cards.

---

### Task 1: Delete old deck/grammar subsystem, schema focus migration and seed replacement

**Files:**
- Delete: `priv/seed/week_01.json` … `week_12.json`, `priv/seed/vocab/` (all 12 modules), `priv/seed/grammar_topics.json`, `priv/seed/grammar_cards.json`, `lib/german_b1/grammar.ex`, `lib/german_b1_web/live/grammar_live.ex`, `grammar_live.html.heex`, tests `grammar_test.exs`, `grammar_content_test.exs`, `grammar_live_test.exs`, `vocab_content_test.exs`, `seed_deck_test.exs`
- Create: `priv/repo/migrations/20261219000004_add_scenario_focus.exs`
- Modify: `lib/german_b1/study/card.ex`, `lib/german_b1/study.ex`, `lib/german_b1/seed.ex`, `lib/german_b1/release.ex`, `priv/repo/seeds.exs`, `lib/german_b1_web/router.ex`, `lib/german_b1_web/live/cards_live.ex`, `cards_live.html.heex`, `progress_live.ex`, `progress_live.html.heex`, `today_live.html.heex`, `lib/german_b1/curriculum.ex`, `lib/german_b1_web/components/layouts.ex`
- Test: `test/german_b1/study_test.exs`, `study_queue_test.exs`, `study_dashboard_test.exs`, `study/schemas_test.exs`, `seed_test.exs`, live tests for today/progress/cards.

**Interfaces:**
- Produces:
  - Migration: add `cards.scenario` string, `cards.item_type` string with indexes; `drop_if_exists index(:cards, [:grammar_topic])` then `remove :grammar_topic` from `:cards`. Settings/schema unchanged.
  - `Card`: fields/enums `scenario` `[:nachbarn,:alltag,:behoerde,:arbeit]`, `item_type` `[:phrase,:vocab]`, `kind` adds `:understand`; remove `grammar_topic`; cast scenario/item_type in `seed_changeset`.
  - `Study.replace_seed(cards) :: {:ok, %{inserted, updated, total, removed}} | {:error, changeset}` — import/update all cards (same validation/idempotency as `import_seed/1`), then delete all existing `Card` rows with `source: :seed` whose `external_id` is not in the new cards' `"id"`/`:external_id` list (same as `external_id` nil seed? none), deleting their `Review` and `CardState` rows in the same transaction; never touch `source: :user`; returns `removed` count. `import_seed/1` unchanged for subset tests.
  - `Study` removes `grammar_progress/0` and `grammar_topic` filter/browse/parse code, dashboard `grammar` field and any Grammar alias; `list_cards` filters drop `grammar_topic`.
  - `Seed.seed!/0`: validates/loads new seed (Task 2 loader; for this task may return `[]` when no scenario files) and calls `Study.replace_seed/1` (raises on error); `Release.seed!/0` and `priv/repo/seeds.exs` call `Seed.seed!/0`. Old `Seed` week/grammar/vocab loaders removed; keep `expand_vocab_item/1`? Replace with scenario loaders in Task 2; for Task 1 make `Seed.load_cards/0` return scenario cards only via scenario loader skeleton (empty list if no files) and keep `validate_cards!` compatible.
  - Router removes `live "/grammatik"` and `/grammatik/:id`; `/grammatik` returns 404. Nav removes Grammatik; nav becomes Heute, Lernen, Dialoge (`/dialoge` placeholder route can wait until Task 8; keep current routes until then or add only existing routes? Keep nav to existing pages in Task 1: Heute, Lernen, Hören, Sprechen, Karten, Fortschritt, Coach; Dialoge/Szenarien added in Tasks 7/8; tagline `"Deutsch für jeden Tag"`).
  - Templates remove grammar/vocab/module-era panels referencing removed dashboard fields (`dashboard.grammar`, `dashboard.vocab`? scenario vocab metrics added Task 9; Task 1 can keep dashboard `vocab`/`tracks`/`weeks` fields temporarily? To keep Task 1 bounded: remove only grammar fields/ui/filter; leave vocab/tracks/weeks fields but they will become scenario-only in Task 9. Ensure no Grammar references remain.) Cards template removes grammar_topic filter select/field; old vocab files gone so card filters only existing track/kind/week/state.
  - `Curriculum` can retain tracks/labels/weekdays for custom card category choices; remove `week_titles`/`week_title` only if no references remain (or keep until Task 9; delete unused old grammar/module UI? Keep labels for custom cards).
- [ ] **Step 1: Write/update failing tests**
  - `schemas_test.exs`: PRAGMA expects `cards.scenario`, `cards.item_type` present and `grammar_topic` absent; Setting unchanged; Card schema enum accepts scenario/item_type/understand, no grammar_topic.
  - `study_test.exs`: `replace_seed/1`: import synthetic old seed cards (`w01-arbeit-01` etc) with reviews/card_states + a custom card with review/state; call replace with new card set; assert old seed cards/states/reviews deleted (`removed` count), new cards inserted/updated, custom card + state + review intact; re-run replace idempotent `removed: 0`; remove grammar_progress/list filter tests; add `list_cards` no grammar filter.
  - `seed_test.exs`: remove old legacy/grammar/vocab load tests; assert old seed files/grammar module/live files don't exist (or simply no grammar route test in router/live test); assert `Seed.load_cards()` currently `[]` until scenarios added (adjust later); `Seed.seed!/0` on empty deck prunes old seed cards preserving custom.
  - Live tests: remove grammar route tests; update Today/Progress/Cards tests to not expect grammar panels/links/filters; assert `/grammatik` route no longer matches (router test / live test expecting 404 or `Phoenix.Router.route_info` nil). Adapt test fixtures: seed cards must have active scenario attr for queue inclusion once Task 1 updates availability? Plan: perform queue availability in Task 1 too: default queue includes cards with `scenario in active` or `source: :user`; existing study_queue_test fixtures need `"scenario"` default added to `seed_card` helper so tests remain meaningful. Update fixtures accordingly.
- [ ] **Step 2: Run** affected tests → failures/compile errors.
- [ ] **Step 3: Implement** deletion, migration, schema/context changes, `replace_seed`, seed entrypoints, template/nav/route cleanup, remove old test files, update fixtures/tests. Remove old deck cleanup in actual dev DB is covered by smoke Task 11.
- [ ] **Step 4: Run** `mix test` and `mix compile --warnings-as-errors` → PASS (no Grammar module/code/route/test warnings).
- [ ] **Step 5: Commit** — `refactor: remove old exam deck and grammar subsystem`

---

### Task 2: Scenario seed loader, expansion and validation

**Files:**
- Modify: `lib/german_b1/seed.ex`
- Test: `test/german_b1/seed_test.exs`, `test/german_b1/scenario_content_test.exs` (create)

**Interfaces:**
- Consumes: `AnswerCheck`, existing `Study.import_seed`/`replace_seed`.
- Produces:
  - `Seed.scenario_order/0 :: [:nachbarn, :alltag, :behoerde, :arbeit]`; `Seed.load_scenarios/0 :: [map()]` reads `priv/seed/scenarios/*.json` sorted by `scenario_order`; raises on malformed JSON.
  - `Seed.expand_phrase_item(item, scenario, week) :: [map()]` — 4 string-keyed cards order produce/speak/understand/listen; common `id` `"#{item["id"]}-<kind>"`, `week`, `track: "wortschatz"`, `item_key: item["id"]`, `scenario: scenario`, `item_type: "phrase"`, `explanation`, `example: item["answer"]`; produce/speak prompt=item["prompt"], answer=item["answer"]; understand prompt `"Höre zu und verstehe: Was bedeutet das?"`, answer=item["english"], example=item["answer"]; listen prompt `"Höre und schreibe den Satz."`, answer=item["answer"], example=item["answer"].
  - `Seed.expand_word_item(word, scenario, week) :: [map()]` — 3 cards produce/speak/listen (like `expand_vocab_item` but with `week`, `scenario`, `item_type: "vocab"`, `track: "wortschatz"`, `item_key: word["id"]`; listen prompt/answer from `example`, example=example).
  - `Seed.validate_scenario!(scenario :: map()) :: :ok` — checks id in scenario_order; title/subtitle/description non-empty; exactly 36 phrases with fields id (`p-<slug>-\d{2}`), prompt, english, answer, explanation non-empty; 60 words valid (id `w-<slug>-\d{2}`, type in allowed types, term/prompt/example/explanation non-empty, noun article, example contains target/`example_form` as words, optional example_form non-empty); exactly 3 dialogues (id `d-<slug>-\d{2}`, title/goal non-empty, 8 turns alternating start partner/end you; partner non-empty de/en; learner non-empty cue/de/en); unique ids/terms/prompts within file. Raises `ArgumentError` with descriptive messages.
  - `Seed.validate_scenarios!(scenarios :: [map()]) :: :ok` — exactly 4 scenarios in fixed scenario_order ids; each `validate_scenario!/1`; global uniqueness of item ids, word terms and prompts/answers across all files (phrase prompts and word prompts; phrase produces/speaks share prompt only within same item).
  - `Seed.validate_cards!(cards)` updated for new deck: unique card ids; required fields; seed cards only allowed tracks/kind/week 1..12; every card has scenario in scenario_order and item_type in `"phrase"|"vocab"`; phrase groups (4 kinds, produce/speak match, understand answer/example match, listen answer==example==produce.answer); word groups (3 kinds produce/speak/listen match); prompt uniqueness per item groups + other cards (phrase/vocab items don't share prompts except produce/speak siblings; listen prompt shared instruction ignored); cloze rules no longer relevant? keep generic cloze checks for completeness.
  - `Seed.load_cards/0` — reads scenarios, calls `validate_scenarios!`, expands per scenario in fixed order: phrase cards in phrase order then word cards in words order, week scenario index 1..4; returns list (must be exactly 1,296 when 4 files present). `Seed.seed!/0` calls `load_cards/0` then `Study.replace_seed/1` raising on error; returns counts.
  - `Seed.selected_words(scenario_slug) :: [map()]` (or `Seed.scenario_by_slug(slug)`) helper used by scenario UI for word lists/dialogue metadata; `Seed.get_scenario(slug) :: map | nil`; `Seed.get_dialogue(id) :: %{scenario: scenario, dialogue: dialogue} | nil`.
- [ ] **Step 1: Write failing tests** in `seed_test.exs`:
  - Fixture builders for valid scenario map (helper generating 36 phrases/60 valid words/3×8-turn dialogues for given slug) and `valid_scenarios` for 4 slugs with unique ids/terms/prompts. `validate_scenarios!` returns :ok; mutations raise for wrong id set/order, missing phrase field/count, duplicate phrase id/prompt, word count/type/noun article/example target, dialogue count/turn count/role order/missing cue or en, global duplicate word term/prompt.
  - `expand_phrase_item` exact 4 cards fields; `expand_word_item` exact 3 cards; `load_cards/0` returns [] when scenario dir absent (or test after files? Task 2 tests unit only; full load in content task 6).
  - `validate_cards!` accepts valid generated groups from expansion; rejects missing understand kind, understand answer mismatch, wrong item_type group mix, unknown scenario, duplicate card id.
  - `Seed.get_scenario/1`, `get_dialogue/1` lookups return nil for unknown.
- [ ] **Step 2: Run** → failures undefined functions.
- [ ] **Step 3: Implement** loader/validation/expanders/helpers in `seed.ex`.
- [ ] **Step 4: Run** `mix test test/german_b1/seed_test.exs` → PASS; full `mix test` remains green (no scenario files yet; tests not calling `Seed.load_cards` except [] or Task 2 tests adjust; if old test asserts load_cards empty keep until content added then update in Task 6).
- [ ] **Step 5: Commit** — `feat: add scenario seed loader and validation`

---

### Tasks 3–6: Author scenarios (files `priv/seed/scenarios/<slug>.json`)

Shared `test/german_b1/scenario_content_test.exs` (Task 3 creates, later tasks extend): helper loads file and calls `Seed.validate_scenario!/1`, asserts seed-specific content coverage. Full-deck validation (`Seed.load_cards/0`, 1,296 cards, seed sync) is added in Task 6 after all 4 files exist. Each scenario file:

- metadata `id`, `title`, `subtitle`, `description`;
- 36 phrases: natural spoken German utterances with English cue `prompt`, English meaning `english`, `answer`, `explanation` (register/usage); ids `p-<slug>-01`…`36`;
- 60 words: id `w-<slug>-01`…`60`, type, term, prompt, example, explanation (+example_form if inflected); practical vocabulary for the scenario; no duplicate terms/prompts across the whole deck;
- 3 dialogues: id `d-<slug>-01`…`03`, title, goal, 8 turns alternating partner/you, learner turns include `cue` (English instruction), German model `de`, English translation `en`; natural follow-up questions to train understanding.

### Task 3: `nachbarn` (Nachbarn & Hund)

**Files:** Create `priv/seed/scenarios/nachbarn.json`, `test/german_b1/scenario_content_test.exs`
- [ ] Step 1: Write failing test `"nachbarn scenario is valid and complete"`: file exists, `Seed.validate_scenario!`, 36/60/3 counts, phrases include greeting/weekend/weather/dog/neighbour topics (e.g. assert joined phrase text contains `Hund`, `Wochenende` or `Nachbar`).
- [ ] Step 2: Run `mix test test/german_b1/scenario_content_test.exs` → missing file.
- [ ] Step 3: Author `nachbarn.json` (36 phrases, 60 words, 3 dialogues: Treppenhaus, im Park mit Hund, im Hof).
- [ ] Step 4: Run test → PASS.
- [ ] Step 5: Commit — `feat: add Nachbarn & Hund scenario`

### Task 4: `alltag` (Restaurant, Café & Hotel)

**Files:** Create `priv/seed/scenarios/alltag.json`; modify `scenario_content_test.exs`
- [ ] Step 1: Add failing test `"alltag scenario is valid and complete"` (36/60/3 + coverage: phrase text includes food/order/bill/hotel booking terms e.g. `Rechnung`, `Tisch`, `Zimmer`).
- [ ] Step 2: Run → missing file.
- [ ] Step 3: Author `alltag.json` (café order, restaurant with question about dish + bill, hotel check-in/problem; 60 words; 36 phrases).
- [ ] Step 4: Run test → PASS.
- [ ] Step 5: Commit — `feat: add Alltag scenario`

### Task 5: `behoerde` (Bürgeramt & Ausländerbehörde)

**Files:** Create `priv/seed/scenarios/behoerde.json`; modify `scenario_content_test.exs`
- [ ] Step 1: Add failing test `"behoerde scenario is valid and complete"` (36/60/3 + coverage: Anmeldung/Termin/Unterlagen/Aufenthaltstitel terms).
- [ ] Step 2: Run → missing file.
- [ ] Step 3: Author `behoerde.json` (Bürgeramt Anmeldung, Ausländerbehörde missing document, polite clarification/requests; 60 words; 36 phrases).
- [ ] Step 4: Run test → PASS.
- [ ] Step 5: Commit — `feat: add Behörde scenario`

### Task 6: `arbeit` (Fintech-Team) + full-deck checks

**Files:** Create `priv/seed/scenarios/arbeit.json`; modify `scenario_content_test.exs`, `seed_test.exs`
- [ ] Step 1: Add failing tests: `"arbeit scenario is valid and complete"` (36/60/3 + coverage: stand-up/blocker/deployment/review/fintech/meeting terms); `"scenario deck loads to 1296 cards and seed sync replaces old cards"` asserting 4 files; `Seed.load_cards/0` length 1,296; 576 phrase + 720 word cards (`item_type`), 384 unique item_keys; week mapping 1..4 per scenario; scenario order in card list (scenario 1 phrases then words then scenario 2); no cards without scenario/item_type; global vocab count; `Study.replace_seed(Seed.load_cards())` on a DB containing a stale old seed card `w01-arbeit-01` with review + custom card/review removes old card rows/reviews, inserts 1,296, re-run removed 0; old seed file paths absent (`priv/seed/week_*.json`, `vocab/`, `grammar_*` globs empty).
- [ ] Step 2: Run → failures.
- [ ] Step 3: Author `arbeit.json` (stand-up/blocker, code review/planning, incident/asking for help; 60 words; 36 phrases).
- [ ] Step 4: Run `mix test test/german_b1/scenario_content_test.exs test/german_b1/seed_test.exs` and full `mix test` → PASS. Update Task 2/1 tests asserting `Seed.load_cards == []` (now 1,296).
- [ ] Step 5: Commit — `feat: add Fintech-Team scenario and complete scenario deck`

---

### Task 7: Understand card UI and scenario/item-type study filters

**Files:** Modify `lib/german_b1_web/live/study_live.ex`, `study_live.html.heex`, `components/study_components.ex`, `assets/js/app.js`, `priv/static/assets/css/app.css`
**Test:** `test/german_b1_web/live/study_live_test.exs`

**Interfaces:**
- Consumes: `Study.build_queue/2` opts `:scenario`, `:item_type`; `Seed.get_scenario/1`.
- Produces:
  - `StudyComponents.kind_label(:understand) == "Verstehen"` + badge CSS.
  - `StudyLive` accepts query params `scenario` and `item_type` on `/lernen` and `scenario` on `/hoeren`/`/sprechen`: scope filter opts; header eyebrow `"Szenario"` and title `"Szenario: <title>"` when scenario param valid/known; unknown scenario empty completion.
  - `understand` card front: prompt, `AutoplaySpeech` hook with `data-autoplay={@current.card.example}` and `data-card-id`, "Abspielen" `data-speak={@current.card.example}`, "Antwort zeigen"; back: answer (English), example text, explanation, "Nochmal hören" `data-speak={@current.card.example}`, normal rating grid. No typing form.
  - `listen` unchanged for phrase dictation; no-TTS fallback (`AutoplaySpeech` pushes reveal when `!speechSupported`) covers understand/listen.
- [ ] **Step 1: Write failing tests** in `study_live_test.exs`:
  - Seed real scenario cards (`Seed.load_cards()` heavy; seed small subset or full 1,296 import fine, or direct cards): default `/lernen` includes scenario cards + custom; `/lernen?scenario=nachbarn` only nachbarn (no custom); `/lernen?scenario=nachbarn&item_type=phrase` only phrase cards; `/lernen?item_type=vocab` only vocab; unknown scenario completion; `/hoeren?scenario=nachbarn` only listen of scenario.
  - Understand card: seed single understand card (`item_type: phrase, scenario: nachbarn`) / page shows "Höre zu und verstehe", hook `AutoplaySpeech` `data-autoplay=<German example>`, "Abspielen"/"Antwort zeigen", refutes English answer before reveal; reveal shows English answer, German example, "Nochmal hören", rating buttons; rating records one review rating.
- [ ] **Step 2: Run** → failures.
- [ ] **Step 3: Implement** scope query param merging, understand branch, kind label/CSS; template branch for no-typing; update existing study tests fixtures with active scenario if needed.
- [ ] **Step 4: Run** study tests + full suite → PASS; `mix assets.build`.
- [ ] **Step 5: Commit** — `feat: add understand cards and scenario study filters`

---

### Task 8: Scenario pages (`/szenarien`, `/szenarien/:slug`) + progress helper

**Files:** Create `lib/german_b1_web/live/scenario_live.ex`, `scenario_live.html.heex`; modify `lib/german_b1/study.ex`, `router.ex`, `layouts.ex` (add Szenarien & Dialoge nav links if Dialoge route added Task 9; add Szenarien now, Dialoge nav in Task 9 or placeholders now? Add nav links once routes exist: Szenarien here, Dialoge in Task 9)
**Test:** `test/german_b1/study_test.exs`, `test/german_b1_web/live/scenario_live_test.exs`

**Interfaces:**
- Produces `Study.scenario_progress/0 :: %{slug => %{phrase_total, phrase_seen, phrase_mature, word_total, word_seen, word_mature, skills: [%{kind, label, seen, mature, total}]}}` for four scenario slugs in fixed order; counts from active scenario seed cards (dormant speak excluded when unconfigured); phrase seen = any of its phrase item cards non-new; phrase mature = all active skill cards for that item non-new interval >=21; word seen/mature from produce card; skills counts for 4 phrase kinds produce/speak/understand/listen; empty/no cards returns zeros.
- Routes `live "/szenarien", ScenarioLive, :index`, `live "/szenarien/:slug", ScenarioLive, :show`.
  - Index: four scenarios in fixed order with title, subtitle, description, phrase/word seen/total, links `/szenarien/<slug>`, link to `/dialoge` (route added Task 9; use href anyway).
  - Show valid slug: title/subtitle/description, progress, action links `Ganze Szene üben` → `/lernen?scenario=<slug>`, `Sätze üben` → `/lernen?scenario=<slug>&item_type=phrase`, `Wortschatz üben` → `/lernen?scenario=<slug>&item_type=vocab`, `Dialoge` → `/dialoge`; phrases list (prompt, answer, english, explanation escaped); dialogues list (title, goal, link `/dialoge/<id>`); words list (term, prompt, example, explanation). Unknown slug: "Szenario nicht gefunden" + `/szenarien` link.
- [ ] **Step 1: Write failing tests** for `scenario_progress` (states/maturity/dormant speak) and ScenarioLive index/show/unknown/links/escaped content.
- [ ] **Step 2: Run** → failures.
- [ ] **Step 3: Implement** helper + LiveView/template/route/nav link Szenarien.
- [ ] **Step 4: Run tests** → PASS; full suite.
- [ ] **Step 5: Commit** — `feat: add scenario overview and detail pages`

---

### Task 9: Guided Dialoge (`/dialoge`, `/dialoge/:id`)

**Files:** Create `lib/german_b1_web/live/dialogue_live.ex`, `dialogue_live.html.heex`; modify `router.ex`, `layouts.ex` (add Dialoge nav), `assets/js/app.js` (slow replay rate), `priv/static/assets/css/app.css`
**Test:** `test/german_b1_web/live/dialogue_live_test.exs`

**Interfaces:**
- Consumes: `Seed.load_scenarios/0` or `Seed.get_dialogue/1`; `AnswerCheck.speak_hint/2`; `Speech.configured?/0`; `VoiceInput`/`AutoplaySpeech`.
- Produces routes `live "/dialoge", DialogueLive, :index`, `live "/dialoge/:id", DialogueLive, :show`.
  - Index: 12 dialogues grouped by four scenarios with title/goal and links `/dialoge/<id>`.
  - Show live assigns: `dialogue`, `scenario`, `turn_index`, `input` "", `feedback` nil, `show_text` false, `show_translation` false, `asr_configured`, `completed` false. History shows completed turns (partner audio-first, learner turns with model answer + cue? User's prior answer/cue maybe show after done); current turn rendered per role.
  - Partner current turn: AutoplaySpeech element with data-autoplay `de` and data-card-id `"<dialogue-id>-<turn-index>"`, "Abspielen" (`data-speak`), "Langsam" (`data-speak` + `data-rate="0.7"`), toggles "Text anzeigen"/"Text verbergen" and "Übersetzung"/"Übersetzung verbergen"; German text only when show_text, English only when show_translation. "Weiter" button `phx-click="next_turn"` advances. `"reveal"` event sets show_text true (AutoplaySpeech no-TTS fallback).
  - Learner current turn: shows `cue`; if feedback nil shows textarea `name="transcript"` bound to input (`phx-change="transcript_change"`), "Prüfen" (`phx-submit="check_answer"`), "Antwort zeigen" (`phx-click="reveal_answer"`), and if asr_configured: VoiceInput hook container (#dialogue-voice) with hidden mic `data-mic-button` + `data-voice-status`; else short note "Mikrofon benötigt DEEPSEEK_API_KEY — du kannst tippen." No mic. Events: `transcript` appends trimmed text, `voice_error` flashes message keeps turn, `check_answer` blank → flash "Bitte nimm zuerst etwas auf oder tippe eine Antwort." and no feedback; nonblank → zero to 4 ratings? compute hint = `AnswerCheck.speak_hint(input, expected_de)`; set feedback `%{matched, missing, all_matched}`; never auto-advance and never writes DB. After feedback: shows matched/missing lists, model German `de`, English `en`; "Weiter" button `next_turn`. `reveal_answer` sets feedback with empty matched/missing and reveals model answer/en. `next_turn` increments turn_index, resets input/feedback/show flags; after final learner turn completed → "Dialog beendet" + "Nochmal starten" (`restart`) + links. `restart` resets to turn 0.
  - JS: `[data-speak]` handler reads optional `data-rate` (parseFloat or 0.95); add `data-rate="0.7"` for slow buttons; other speak behavior unchanged.
- [ ] **Step 1: Write failing tests** (`async: false`, env restore): index 12 dialogues; show partner audio-first hidden text/reveal toggle/translation toggle/Weiter; learner turn cue visible/en hidden; blank check flash/no feedback/no reviews; partial check shows missing/matched/model de+en/Weiter; full walkthrough completes "Dialog beendet" with Review count 0 and CardState unchanged; no key shows typed note, no mic button, typed path works; key set shows VoiceInput/mic, transcript hook appends, voice_error flash keeps turn; reveal_answer reveals; restart resets; `"reveal"` event reveals partner text.
- [ ] **Step 2: Run** → failures.
- [ ] **Step 3: Implement** LiveView/template/route/nav/CSS/JS rate.
- [ ] **Step 4: Run tests** + full suite → PASS; `mix assets.build`.
- [ ] **Step 5: Commit** — `feat: add guided audio-first dialogue practice`

---

### Task 10: Scenario-first Today, Progress, Cards filters and nav cleanup

**Files:** Modify `study.ex` (dashboard), `today_live.ex`, `today_live.html.heex`, `progress_live.ex`, `progress_live.html.heex`, `cards_live.ex`, `cards_live.html.heex`, `layouts.ex`
**Test:** `study_dashboard_test.exs`, `today_live_test.exs`, `progress_live_test.exs`, `cards_live_test.exs`, `study_test.exs`

**Interfaces:**
- Produces:
  - `Study.dashboard/1`: replace old vocab/grammar/tracks/weeks fields with scenario-focused fields (keep `settings, day, learning_due, review_due, due_reviews, new_introduced_today, new_left, reviews_today, total_reviews, streak, seed_seen, seed_total, seed_mature, custom_seen, custom_total, forecast, activity` plus `scenarios: [%{slug, title, phrase_seen, phrase_total, phrase_mature, word_seen, word_total, word_mature, skills: [...]}]` in fixed order using `scenario_progress/0` + scenario titles; all seed counts scenario-only; dormant speak handled in totals/queue readiness consistent with `build_queue`; no `grammar`/archive fields).
  - Nav final order: Heute `/`, Lernen `/lernen`, Dialoge `/dialoge`, Szenarien `/szenarien`, Hören `/hoeren`, Sprechen `/sprechen`, Karten `/karten`, Fortschritt `/fortschritt`, Coach `/coach`; no Grammatik; tagline "Deutsch für jeden Tag".
  - Today: scenario cards grid (4 with progress/link, "Dialoge" link), lede day-to-day copy, day badge `Tag N`, primary stat cards, forecast; settings form unchanged new_per_day 0..50; no old vocab/grammar/track/module panels; no archive.
  - Progress: stats (Streak, Karten gesehen scenario total, Reif, Heute wiederholt), scenario progress panels/cards with phrase/word seen+mature and skill breakdown (Produzieren/Sprechen/Verstehen/Hören), custom cards panel separate, forecast/activity; no old module/track/grammar/vocab panels or archive; no `/300`/`/90`.
  - Cards: filters add scenario select (Alle + 4 scenario titles) and item_type select (Alle, Sätze = phrase, Wortschatz = vocab); card row meta shows scenario label + item type label where present; old grammar filter gone; custom cards scenario nil only under Alle (and track filter unchanged).
- [ ] **Step 1: Write/update failing tests**:
  - Dashboard: scenario metrics per scenario from phrase/word cards, dormant speak behavior, custom separate, forecast/streak; no grammar/vocab/track/weeks fields expected by old tests removed.
  - Today/Progress: 4 scenario cards/links, Dialoge/Szenarien nav present, no Grammatik link, no old panels/archive, progress numbers, settings new_per_day still works.
  - Cards: scenario/item_type filters (fallback `all`), card row scenario label, no grammar filter, custom only under all.
- [ ] **Step 2: Run** → failures.
- [ ] **Step 3: Implement** dashboard/UI/templates/nav/filters; adapt test fixtures to active scenario cards.
- [ ] **Step 4: Run full suite** → PASS.
- [ ] **Step 5: Commit** — `feat: make Today, Progress and Cards scenario-first`

---

### Task 11: Refocus Coach on the four scenarios

**Files:** Modify `lib/german_b1/coach.ex`; Test: `coach_test.exs`, `coach_live_test.exs`
**Interfaces:** `Coach.scenarios/0` returns 4 maps in order `nachbarn`, `alltag`, `behoerde`, `arbeit` with day-to-day titles/subtitles/goals/starters; system prompt practical day-to-day roleplay (short natural German 2–3 sentences, one follow-up question, gentle `Korrektur:`), existing endpoint/model/last-12/error behavior unchanged.
- [ ] Step 1: Update failing tests: 4 scenario ids/titles/goals/starters; prompt contains day-to-day guidance/`Korrektur:`; mocked HTTP success/failure tests use new ids; CoachLive tests select first scenario id and render 4 scenarios.
- [ ] Step 2: Run → failures.
- [ ] Step 3: Implement scenario maps/system prompt changes.
- [ ] Step 4: Run tests → PASS.
- [ ] Step 5: Commit — `feat: focus Coach scenarios on everyday speaking`

---

### Task 12: README, full checks and migration/seed smoke on existing DB

**Files:** Modify `README.md`
- [ ] **Step 1: Update README** — day-to-day speaking focus; four scenarios (Nachbarn & Hund, Alltag, Behörde, Fintech-Team); 144 phrase items = 576 cards (produzieren/sprechen/verstehen/hören), 240 words = 720 cards, 12 dialogues; new `/dialoge` + `/szenarien`; Verstehen understand cards; dialog typed fallback/mic key; Coach 4 scenarios; old exam deck/grammar pages completely removed; first-run seed imports 1,296 cards; remove old counts/paths (`week_*.json`, `vocab/`, `grammar_*`, `/grammatik`, 6,580 cards, archive/`include_general`); honest limits (browser TTS not human audio, no pronunciation scoring, core scenario content not exhaustive).
- [ ] **Step 2: Full checks**: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test`, `mix assets.build` all exit 0; ensure no references remain to Grammar module, `/grammatik`, old seed paths, `include_general`, or old deck tests/code.
- [ ] **Step 3: Smoke migrate/seed a copy of existing `data/german_b1_dev.db`** (temp `DATABASE_PATH`): run `mix ecto.migrate`, `mix run priv/repo/seeds.exs`; verify old seed cards/states/reviews removed, custom cards/reviews preserved (insert a synthetic custom card+review before seeding or check if existing custom cards), card counts 1,296 (576 phrase + 720 vocab cards; 384 item_keys), re-seed reports 0 inserted, old columns/grammar files absent; boot server on free port and curl 200 for `/`, `/lernen`, `/hoeren`, `/sprechen`, `/szenarien`, `/szenarien/nachbarn`, `/dialoge`, `/dialoge/<id>`, `/karten`, `/fortschritt`, `/coach`; verify `/grammatik` 404; stop server. Optionally apply seed to actual dev DB only after confirming it is the user's local dev data (user explicitly approved deleting old deck there).
- [ ] **Step 4: Commit** — `docs: update README for day-to-day speaking focus`

## Self-Review

- **Spec coverage:** schema/migration/delete old deck/grammar/replace_seed/queue defaults (T1), scenario loader/validation/expand/helpers (T2), four scenario packs 36 phrases+60 words+3 dialogues each (T3–T6), understand UI + scenario study filters/no-TTS (T7), scenario pages + `scenario_progress` (T8), guided Dialoge audio-first/cue-vs-en/typed/mic/no reviews (T9), scenario-first Today/Progress/Cards/nav (T10), Coach refocus (T11), README/checks/old-DB smoke (T12).
- **Type consistency:** `Seed.expand_phrase_item/3`, `expand_word_item/3`, `get_scenario/1`, `get_dialogue/1`, `load_scenarios/0`, `validate_scenario!/1`, `validate_scenarios!/1`, `seed!/0` match T1/T2/T6/T7/T8/T9; `Study.replace_seed/1`, queue opts `scenario`/`item_type`, `Study.scenario_progress/0` match T1/T7/T8/T10; fields `cards.scenario`/`item_type`, kind `understand`, dropped `grammar_topic` consistent across tasks; Nav final order consistent T8–T10.
- **Review Focus mapped:** #1 T1/T6/T12; #2 T2/T3–T6; #3 T9; #4 T7/T9; #5 T1/T7/T8/T10.
