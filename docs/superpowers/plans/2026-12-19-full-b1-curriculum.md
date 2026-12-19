# Full B1 Curriculum Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Expand B1 Kompass from 300 cards / 90 days to ~2,000 active vocabulary items (3 scheduled skill cards each), 35 grammar topics with lessons and exercises, and scheduled listening/speaking practice with flexible pacing.

**Architecture:** Keep the single `cards` + `card_states` SM-2 pipeline. Add two card kinds (`listen`, `speak`), a `wortschatz` track, `item_key` and `grammar_topic` fields, an item-centric seed loader that expands each vocabulary item into `produce`/`speak`/`listen` sibling cards, a static `GermanB1.Grammar` module for lessons, and pure `GermanB1.AnswerCheck` helpers. New LiveView routes/views (`/hoeren`, `/sprechen`, `/grammatik`, `/grammatik/:id`, filtered `/lernen?grammatik=slug`) reuse the existing StudyLive queue/review logic. Dashboard totals become dynamic; the 90-day target is removed.

**Tech Stack:** Elixir 1.20.5 / OTP 29, Phoenix LiveView 1.8.3, Ecto + `ecto_sqlite3`, Req + `Req.Test`, Jason, esbuild, browser SpeechSynthesis/MediaRecorder, ffmpeg + DeepSeek ASR (existing).

**Spec:** `docs/superpowers/specs/2026-12-19-full-b1-curriculum-design.md`

## Global Constraints

- Stack unchanged: no new dependencies, no new env vars, SQLite only, `:german_b1` local-only app.
- DeepSeek key stays server-side; never logged/rendered; tests mock HTTP with `Req.Test` and never hit the network. Tests touching `DEEPSEEK_API_KEY`/`Speech.configured?/0` are `async: false` and restore env in `on_exit`.
- Seed content is static and committed: exactly 2,000 vocabulary items (modules 1–8: 167 items each; modules 9–12: 166 each), 35 grammar topics with 8–10 exercise cards each, original 300 cards untouched (ids/content/states/history preserved; original tracks arbeit 96, alltag 96, behoerde 60, sprache 48).
- 3 derived cards per vocabulary item: `<id>-produce`, `<id>-speak`, `<id>-listen`, shared `item_key` = item id, track `wortschatz`; `listen` prompt = `"Höre und schreibe den Satz."`, answer = example sentence.
- `speak` cards are available only when `Speech.configured?/0` is true; otherwise dormant everywhere (queue, due counts, forecast, `new_left`, readiness, new-introduced count, totals/metrics).
- Legacy 48 `sprache` cards stay untagged (no `grammar_topic`); grammar topic totals/counts use only `grammar_topic`-tagged cards.
- `new_per_day` range 0–50, default 10 (still counts cards); `target_date` removed; elapsed day unbounded.
- Lesson text is rendered escaped (no raw HTML). Empty/blank transcript never submits a review; transcripts never auto-send.
- Work on branch `feat/full-b1`; commit after every task.

## Review Focus

1. **Existing DB upgrade with history:** migrating an existing `data/german_b1_dev.db` (has real `card_states`/`reviews`, target_date) and reseeding keeps existing 300 cards' state/reviews and external ids; re-running seed only updates content fields.
2. **Speak dormancy across key changes:** reviewed-but-due `speak` cards disappear from queue, due counts, forecast, `new_left`, readiness and all dashboard totals when `DEEPSEEK_API_KEY` is unset, then return intact when set again.
3. **Dictation grading edge cases:** case/punctuation/whitespace normalization, umlaut/ß strictness, empty input, correct→`good`, wrong/skip paths never double-rate or lose the card.
4. **Malformed seed content:** duplicate ids/terms/prompts, noun answer without article, example missing target/`example_form`, wrong module count, broken cloze blank count, unknown grammar topic, topic/module mismatch all fail validation loudly.
5. **Missing browser/ASR APIs and failures:** no `speechSynthesis` falls back without dead-end; mic permission denial/ASR error shows German error and keeps card; keyboard shortcuts ignore key events from input/textarea.

---

### Task 1: Schema foundation for vocabulary, skill cards and track

**Files:**
- Create: `priv/repo/migrations/20261219000002_add_skill_card_fields.exs`
- Modify: `lib/german_b1/study/card.ex`, `lib/german_b1/study.ex`, `lib/german_b1/curriculum.ex`
- Test: `test/german_b1/curriculum_test.exs`, `test/german_b1/study_test.exs`

**Interfaces:**
- Consumes: existing `Study.import_seed/1`, `Card`, `Curriculum`.
- Produces: `cards.item_key` / `cards.grammar_topic` nullable strings with indexes; `Card` schema fields `:item_key`, `:grammar_topic`; `Card.track` enum includes `:wortschatz`; `Card.kind` enum includes `:listen`, `:speak`; `Curriculum.tracks/0` order `[:wortschatz, :arbeit, :alltag, :behoerde, :sprache]`; `Curriculum.track_label(:wortschatz) == "Wortschatz"`; `Study.import_seed/1` persists `"item_key"`/`:item_key` and `"grammar_topic"`/`:grammar_topic`.

- [ ] **Step 1: Write failing tests**
  - `curriculum_test.exs`: update tracks assertion to the new order and add label assertion for `:wortschatz`.
  - `study_test.exs`: import a seed card with `"item_key" => "v0001"` and `"grammar_topic" => "perfekt"` and assert both persisted; `Study.create_card` accepts `"track" => "wortschatz"` and creates card with track `:wortschatz`; an unknown track fails changeset validation.

- [ ] **Step 2: Run tests to verify failure** — `mix test test/german_b1/curriculum_test.exs test/german_b1/study_test.exs` → failures on missing track/fields.

- [ ] **Step 3: Implement**
  - Migration: add `:item_key, :string` and `:grammar_topic, :string` to `:cards`; `create index(:cards, [:item_key])`; `create index(:cards, [:grammar_topic])`.
  - `Card`: add fields, extend `track` values to `[:wortschatz, :arbeit, :alltag, :behoerde, :sprache]`, `kind` values to `[:recognize, :produce, :cloze, :listen, :speak]`, cast `:item_key`/`:grammar_topic` in `seed_changeset/2` (not custom form).
  - `Study.normalize_seed_attrs/2`: add `item_key: seed_get(card, "item_key")`, `grammar_topic: seed_get(card, "grammar_topic")`. Add `"wortschatz" => :wortschatz` to `@track_strings`.
  - `Curriculum`: add `:wortschatz` and label; keep existing count functions for now (removed in Task 10).

- [ ] **Step 4: Run tests to verify pass** — same command, all pass (including full `mix test` unaffected).

- [ ] **Step 5: Commit** — `feat: add skill card schema fields and wortschatz track`

---

### Task 2: Item-centric seed loader and release wiring

**Files:**
- Create: `lib/german_b1/seed.ex`
- Modify: `lib/german_b1/release.ex`, `priv/repo/seeds.exs`
- Test: `test/german_b1/seed_test.exs`

**Interfaces:**
- Consumes: `Study.import_seed/1`, JSON files under `priv/seed/`.
- Produces:
  - `GermanB1.Seed.load_cards/0 :: [map()]` — concatenates `week_*.json` (sorted), `grammar_cards.json` (if present), and each `vocab/module_*.json` (sorted) flattened through `expand_vocab_item/1`; JSON maps remain string-keyed; raises on malformed JSON.
  - `GermanB1.Seed.expand_vocab_item(item :: map()) :: [map()]` — returns 3 string-keyed card maps in order `produce`, `speak`, `listen`. Common keys: `"week"` = item `"module"`, `"track"` = `"wortschatz"`, `"item_key"` = item `"id"`, `"example"` = item `"example"`, `"explanation"` = item `"explanation"`.
    - produce: `"id" => "<id>-produce"`, `"kind" => "produce"`, `"prompt" => item["prompt"]`, `"answer" => item["term"]`.
    - speak: `"id" => "<id>-speak"`, `"kind" => "speak"`, same prompt/answer as produce.
    - listen: `"id" => "<id>-listen"`, `"kind" => "listen"`, `"prompt" => "Höre und schreibe den Satz."`, `"answer" => item["example"]`.
  - `Release.seed!/0` and `priv/repo/seeds.exs` both use `Seed.load_cards/0` instead of their own glob/decoding.

- [ ] **Step 1: Write failing tests** in `test/german_b1/seed_test.exs`:
  - `expand_vocab_item` with fixture item `%{"id" => "v0001", "module" => 1, "type" => "noun", "term" => "die Frist", "prompt" => "the deadline", "example" => "Die Frist läuft am Freitag ab.", "explanation" => "die Frist, -en"}` asserts exact 3 ids/kinds/tracks/item_key/fields per Interfaces, listen answer equals example, listen prompt is exactly `"Höre und schreibe den Satz."`.
  - Import expanded cards via `Study.import_seed/1` creates 3 cards + 3 states, all `track == :wortschatz`; re-import is idempotent (`inserted: 0, updated: 3`).
  - `Seed.load_cards/0` includes legacy card id `"w01-arbeit-01"`; every returned card has a unique `"id"`.

- [ ] **Step 2: Run failing test** — `mix test test/german_b1/seed_test.exs` → module missing.

- [ ] **Step 3: Implement `GermanB1.Seed` and wiring** — seed root `Path.join(:code.priv_dir(:german_b1), "seed")`; `File.read!` + `Jason.decode!`; vocab files read via `Path.wildcard(Path.join([root, "vocab", "module_*.json"])) |> Enum.sort()`. Update both seeding entry points to call `GermanB1.Seed.load_cards/0`.

- [ ] **Step 4: Run tests** — `mix test test/german_b1/seed_test.exs` → PASS.

- [ ] **Step 5: Commit** — `feat: add vocab seed loader and expansion`

---

### Task 3: Grammar module, lessons and exercise cards

**Files:**
- Create: `lib/german_b1/grammar.ex`
- Create: `priv/seed/grammar_topics.json`, `priv/seed/grammar_cards.json`
- Test: `test/german_b1/grammar_test.exs`, `test/german_b1/grammar_content_test.exs`

**Interfaces:**
- Produces:
  - `GermanB1.Grammar.topics/0 :: [map()]` — list of string-keyed topic maps sorted by `{"module", "id"}`, each with non-empty `"id"`, `"module"` (integer 1..12), `"title"`, `"summary"`, `"sections"` (non-empty list of `%{"heading" => String.t(), "text" => String.t(), "examples" => [%{"de" => String.t(), "en" => String.t()}]}`).
  - `GermanB1.Grammar.get(id :: String.t()) :: map() | nil`.

- [ ] **Step 1: Write failing tests**
  - `grammar_test.exs`: 35 unique topic ids; modules in 1..12; each topic has non-empty title/summary/sections; every section has heading/text and at least one example with non-empty `de`/`en`; `Grammar.topics()` sorted by module; `Grammar.get(first["id"])` returns topic; `Grammar.get("does-not-exist") == nil`.
  - `grammar_content_test.exs`: decode `priv/seed/grammar_cards.json`; assert array; every card has non-empty `id` (`~r/^g-[a-z0-9_]+-\d{2}$/`), valid `grammar_topic` present in topics, `track == "sprache"`, `kind in ["cloze","produce","recognize"]`, `week` equals topic module, non-empty prompt/answer/example/explanation, no `___` in non-cloze prompts, cloze prompts contain exactly one `___`, answers never contain `___`; unique ids and unique prompts globally across these cards and legacy `week_*.json` prompts; each topic has 8..10 cards; total 280..350 cards.

- [ ] **Step 2: Run failing tests** — `mix test test/german_b1/grammar_test.exs test/german_b1/grammar_content_test.exs` → missing module/file.

- [ ] **Step 3: Implement `GermanB1.Grammar`** — read `Path.join(:code.priv_dir(:german_b1), "seed/grammar_topics.json")` with `Jason.decode!`; sort topics in `topics/0` by `{module, id}`; `get/1` looks up in `topics/0`.

- [ ] **Step 4: Author content**
  - Write 35 B1 grammar topics across modules 1–12 covering the structures listed in the design (tenses incl. Perfekt/Präteritum, modal verbs, cases, prepositions, article/adjective declension, connectors and subordinate clauses, relative clauses, um zu/damit, passive present, Konjunktiv II, verbs with prepositions, reflexive verbs, future, genitive, n-declension, register/Redemittel). Each lesson has 2–4 short sections with rules and German/English examples.
  - Write `grammar_cards.json` with 8–10 varied exercise cards per topic (`cloze`, `produce`, `recognize`), track `"sprache"`, week = topic module, id `g-<topic>-NN`. Prompts must not duplicate legacy prompts.

- [ ] **Step 5: Run tests** — `mix test test/german_b1/grammar_test.exs test/german_b1/grammar_content_test.exs` → PASS.

- [ ] **Step 6: Commit** — `feat: add B1 grammar topics and exercise cards`

---

### Task 4: Pure answer-checking helpers

**Files:**
- Create: `lib/german_b1/answer_check.ex`
- Test: `test/german_b1/answer_check_test.exs`

**Interfaces:**
- Produces:
  - `GermanB1.AnswerCheck.normalize(text :: String.t()) :: String.t()` — lowercase; replace every non-letter/digit/whitespace rune with a space (keep umlauts and ß); collapse whitespace; trim. (Implement with a regex over `\p{L}\p{N}` or equivalent Unicode-aware pattern.)
  - `AnswerCheck.dictation_correct?(input :: String.t(), expected :: String.t()) :: boolean` — `normalize(input) == normalize(expected)`; strict on umlauts/ß (`"Straße"` vs `"Strasse"` false).
  - `AnswerCheck.diff_tokens(expected :: String.t(), actual :: String.t()) :: [{:eq | :del | :ins, [String.t()]}]` — tokenize both with `normalize` + `String.split/1`, run `List.myers_difference(expected_tokens, actual_tokens)`, convert each `{op, words}` to `{op, words}` (drop empty).
  - `AnswerCheck.speak_hint(transcript :: String.t(), expected :: String.t()) :: %{matched: [String.t()], missing: [String.t()], all_matched: boolean}` — content words are expected normalized tokens excluding stopwords `["der","die","das","den","dem","des","ein","eine","einen","einem","einer","eines","und","oder","aber","ich","du","er","sie","es","wir","ihr","ist","bin","bist","sind","habe","hast","hat","haben","wird","werden","zu","mit","in","im","am","auf","für","von","bei","nach","aus","an","als","auch","nicht","kein","keine","mich","mir","sich","bitte"]`; matched = unique content words present in transcript token set (expected order); missing = remaining content words (expected order); `all_matched: missing == []`.

- [ ] **Step 1: Write failing tests** in `answer_check_test.exs`:
  - normalize: `"  Die Frist   läuft am FREITAG ab! "` → `"die frist läuft am freitag ab"`; punctuation/hyphen turns to space; `"Straße"` → `"straße"`.
  - dictation: correct ignores case/punctuation/extra spaces; umlaut mismatch `"Die Frist lauft"` vs `"Die Frist läuft"` false; `"Strasse"` vs `"Straße"` false; empty input false.
  - diff_tokens: `diff_tokens("Die Frist läuft ab.", "Die Frist laeuft ab.")` returns `[{:eq, ["die","frist"]}, {:del, ["läuft"]}, {:ins, ["laeuft"]}, {:eq, ["ab"]}]` (exact order from `myers_difference`; if adjacent ops coalesce, test with this input expecting `del` before `ins`).
  - speak_hint: expected `"Könnten Sie das bitte wiederholen?"`, transcript `"könnten sie das wiederholen"` → missing `["bitte"]`, `all_matched: false`; transcript includes `"bitte"` → `all_matched: true` and matched includes `"könnten"`, `"bitte"`, `"wiederholen"`; missing stopwords only never makes `missing`.

- [ ] **Step 2: Run failing test** — `mix test test/german_b1/answer_check_test.exs`.

- [ ] **Step 3: Implement `GermanB1.AnswerCheck`** with module attribute stopword list; `myers_difference` + flatten helper.

- [ ] **Step 4: Run test** → PASS.

- [ ] **Step 5: Commit** — `feat: add dictation and speaking answer checks`

---

### Tasks 5–8: Author vocabulary deck (12 module files)

Vocabulary items: fields `id` (`v0001`…`v2000`, globally sequential/padded 4 digits), `module` (equals file number), `type` in `noun|verb|adjective|adverb|function|phrase`, `term`, `prompt` (English/context, indicate register/situation where useful), `example` (natural German sentence), `explanation` (plural/verb forms/prefix/register), optional `example_form` (surface form in example when not contained in `term`). Nouns: `term` = article + noun (`"die Frist"`), explanation includes plural; verbs: infinitive term, explanation includes 3rd-person present + Perfekt and marks separable prefixes; fixed phrases count as `phrase`. Examples must contain the target: normalized `example` contains normalized `example_form` if present else normalized `term`. No duplicate ids or terms; prompts must be unambiguous. Cover Goethe B1 scope + Arbeit/Alltag/Behörde domain; all our own wording/examples.

Shared test file `test/german_b1/vocab_content_test.exs` (created in Task 5, extended by each task): helpers load `priv/seed/vocab/module_NN.json`; helper `validate_item!(item, module)` checks required non-empty fields, `id =~ ~r/^v\d{4}$/`, `module == expected`, allowed `type`, example contains normalized target form (`AnswerCheck.normalize`); for `type == "noun"` assert term starts with `"der "`, `"die "` or `"das "`. Each batch test asserts per-file item count, id range/sequence and validity; ids unique within batch; final Task 8 adds cross-deck tests (global 2,000 unique ids/terms, 12 files, `Seed.load_cards/0` yields 6,000 vocab cards plus 300 legacy + grammar cards with unique ids; derived listen answer == example; existing legacy deck test still passes).

### Task 5: Vocabulary modules 1–3 (501 items)

**Files:**
- Create: `priv/seed/vocab/module_01.json`, `module_02.json`, `module_03.json` (167 items each; ids v0001–v0167, v0168–v0334, v0335–v0501)
- Create: `test/german_b1/vocab_content_test.exs`

**Interfaces:**
- Consumes: `GermanB1.AnswerCheck.normalize/1`; seed format from spec/Task 2.

- [ ] **Step 1: Write batch test** in `vocab_content_test.exs`: test `"vocabulary modules 1–3 are valid and complete"` asserts files exist, each length 167, ids sequential within the range above, each item valid via `validate_item!`, module field matches, unique terms within batch; also light checks that module 1 nouns include articles.
- [ ] **Step 2: Run failing test** — `mix test test/german_b1/vocab_content_test.exs` → missing files.
- [ ] **Step 3: Author the 3 module files** (167 items each) following theme/scope above.
- [ ] **Step 4: Run test** → PASS; `mix test test/german_b1/seed_test.exs` still PASS.
- [ ] **Step 5: Commit** — `feat: add vocabulary modules 1-3`

### Task 6: Vocabulary modules 4–6 (501 items)

**Files:**
- Create: `priv/seed/vocab/module_04.json`, `module_05.json`, `module_06.json` (167 each; ids v0502–v0668, v0669–v0835, v0836–v1002)
- Modify: `test/german_b1/vocab_content_test.exs`

**Interfaces:** same as Task 5.

- [ ] **Step 1: Add failing batch test** `"vocabulary modules 4–6 are valid and complete"` (length 167 each, id ranges, validity, uniqueness).
- [ ] **Step 2: Run** `mix test test/german_b1/vocab_content_test.exs` → failure on missing files.
- [ ] **Step 3: Author modules 4–6**.
- [ ] **Step 4: Run test** → PASS.
- [ ] **Step 5: Commit** — `feat: add vocabulary modules 4-6`

### Task 7: Vocabulary modules 7–9 (500 items)

**Files:**
- Create: `priv/seed/vocab/module_07.json`, `module_08.json` (167 each; ids v1003–v1169, v1170–v1336), `module_09.json` (166; ids v1337–v1502)
- Modify: `test/german_b1/vocab_content_test.exs`

**Interfaces:** same as Task 5.

- [ ] **Step 1: Add failing batch test** `"vocabulary modules 7–9 are valid and complete"` (lengths 167, 167, 166; id ranges; validity; uniqueness).
- [ ] **Step 2: Run** → failure.
- [ ] **Step 3: Author modules 7–9**.
- [ ] **Step 4: Run test** → PASS.
- [ ] **Step 5: Commit** — `feat: add vocabulary modules 7-9`

### Task 8: Vocabulary modules 10–12 (498 items) + full-deck checks

**Files:**
- Create: `priv/seed/vocab/module_10.json`, `module_11.json`, `module_12.json` (166 each; ids v1503–v1668, v1669–v1834, v1835–v2000)
- Modify: `test/german_b1/vocab_content_test.exs`, `test/german_b1/seed_deck_test.exs`

**Interfaces:** consumes `Seed.load_cards/0`, `Seed.expand_vocab_item/1`.

- [ ] **Step 1: Add failing tests**
  - Batch test `"vocabulary modules 10–12 are valid and complete"` (length 166 each, ids, validity).
  - Full-deck test in `vocab_content_test.exs`: files `module_01..12.json` exist; total 2,000 items; all ids v0001..v2000 unique and `term` globally unique; 6,000 expanded cards with unique `"id"`s; each item expands to produce/speak/listen with shared `item_key`; listen answer equals example; `Seed.load_cards/0` includes legacy 300 cards unchanged (tracks/counts from spec) plus grammar cards plus 6,000 vocab cards, total ids unique.
  - In `seed_deck_test.exs`: keep legacy 300 assertions scoped to `week_*.json`; add full-deck import test `Study.import_seed(Seed.load_cards())` has `inserted == total` equal to sum of all seed cards and `CardState` count matches; re-import `inserted: 0`.
- [ ] **Step 2: Run** → failure.
- [ ] **Step 3: Author modules 10–12**.
- [ ] **Step 4: Run tests** — `mix test test/german_b1/vocab_content_test.exs test/german_b1/seed_deck_test.exs test/german_b1/seed_test.exs` → PASS. Note full-deck tests may need longer timeout; keep assertions fast (SQLite bulk import in one transaction).
- [ ] **Step 5: Commit** — `feat: complete 2000-item vocabulary deck`

---

### Task 9: Study queue filters, speak dormancy, card filters and grammar progress

**Files:**
- Modify: `lib/german_b1/study.ex`
- Test: `test/german_b1/study_queue_test.exs`, `test/german_b1/study_test.exs`

**Interfaces:**
- Produces:
  - `Study.build_queue(now \\ DateTime.utc_now(), opts \\ [])` — existing `build_queue/1` behavior preserved. `opts` supports `:kind => atom` and `:grammar_topic => String.t()`; both restrict due and new-card queries. Availability: unless `Speech.configured?()`, exclude `kind == :speak` cards from due query, new-card query, and `count_new_introduced/2` (review rows joined to their card); if explicit `kind: :speak` and unconfigured, returns `[]`.
  - `Study.list_cards/1` accepts filters `"kind"` (`"all"` or one of `produce|listen|speak|cloze|recognize`) and `"grammar_topic"` (`"all"` or slug); defaults include both keys; unknown values behave as all. Other filters unchanged.
  - `Study.grammar_progress/0 :: %{String.t() => %{seen: non_neg_integer(), total: non_neg_integer()}}` — for cards with non-nil `grammar_topic` joined to state: total per topic, seen count where `state != :new`; only topics with cards appear as keys.

- [ ] **Step 1: Write failing tests**
  - Queue tests (`async: false`, save/restore `DEEPSEEK_API_KEY`):
    - `Study.build_queue(now, kind: :listen)` returns only due/new listen cards; still enforces shared daily new allowance (introduce a produce card today reduces allowance for listen filter).
    - `grammar_topic: "perfekt"` returns only cards tagged that slug.
    - Unconfigured env: import produce + listen + speak cards; queue excludes speak; `new_per_day: 1` picks first active card ordering week/position/id skipping speak; after reviewing a produce card today allowance consumed; with key set `"sk-test"`, speak cards appear in module/position order; when a speak card was marked review/due and key is removed, it disappears from queue; key restored returns it due.
    - `count_new_introduced` ignores speak review introduced today while unconfigured (can test via dashboard `new_introduced_today` in Task 10 or queue allowance after recording review directly; here assert remaining allowance via queue length).
  - Study browsing tests: seed produce/listen/grammar cards; `list_cards(%{"kind" => "listen"})` returns only listen; `list_cards(%{"grammar_topic" => "perfekt"})` only tagged; combined search works; `create_card` track wortschatz. `grammar_progress` returns `%{"perfekt" => %{seen: 1, total: 2}}` after marking one non-new; topic with zero cards absent.

- [ ] **Step 2: Run** `mix test test/german_b1/study_queue_test.exs test/german_b1/study_test.exs` → failure.

- [ ] **Step 3: Implement** — private `apply_queue_opts(query, opts)`; availability conditional via `Speech.configured?/0`; extend `normalize_filters/1`, `@default` keys, `filter_kind/2`, `filter_grammar_topic/2`; `grammar_progress/0` using `group_by`/conditional count or fetch tuples and reduce.

- [ ] **Step 4: Run tests** → PASS; ensure existing queue tests unchanged pass.

- [ ] **Step 5: Commit** — `feat: filter study queues and hide dormant speak cards`

---

### Task 10: Dynamic dashboard, flexible settings and Today/Progress UI

**Files:**
- Create: `priv/repo/migrations/20261219000003_drop_target_date.exs`
- Modify: `lib/german_b1/study/setting.ex`, `lib/german_b1/study.ex`, `lib/german_b1/curriculum.ex`, `lib/german_b1_web/live/today_live.ex`, `today_live.html.heex`, `progress_live.ex`, `progress_live.html.heex`
- Test: `test/german_b1/study_dashboard_test.exs`, `test/german_b1_web/live/today_live_test.exs`, `test/german_b1_web/live/progress_live_test.exs`, `test/german_b1/curriculum_test.exs`

**Interfaces:**
- Produces:
  - `Setting`: remove `target_date`; `new_per_day` default 10, validate 0..50; `Study.get_settings/1` inserts `new_per_day: 10, start_date: today`.
  - `Curriculum`: remove `week_counts/0`, `week_total/0`, `track_totals/0`, `seed_total/0`; keep tracks/labels/week titles/weekdays.
  - `Study.dashboard(now \\ DateTime.utc_now())` returns map with keys:
    - `settings`, `day` (`max(Date.diff(today, start_date) + 1, 1)`, no upper cap), `learning_due`, `review_due`, `due_reviews`, `new_introduced_today`, `new_left`, `reviews_today`, `total_reviews`, `streak`, `seed_seen`, `seed_total`, `seed_mature`, `custom_seen`, `custom_total`, `forecast`, `activity` (same shapes/labels as before, dynamic/dormant-filtered).
    - `tracks`: list in `Curriculum.tracks/0` order of `%{track, label, seen, total, unit}`; `unit: :items` for `:wortschatz` (`total` = distinct seed `item_key` on track wortschatz; `seen` = distinct `item_key` whose `kind == :produce` card state != `:new`), `unit: :cards` for others (seed cards seen/total). Dormant speak cards excluded when unconfigured.
    - `weeks`: 12 entries `%{week: 1..12, seen, total, title}` with dynamic active seed card counts per module.
    - `vocab`: `%{items_seen, items_total, items_mature, skills: [%{kind: :listen, label: "Hören", seen, mature, total}, %{kind: :speak, label: "Sprechen", seen, mature, total}]}` — items from `:produce` cards of track wortschatz with `item_key`; seen = state != new, mature = interval >= 21; skills counts by kind over active cards, same seen/mature/total rules.
    - `grammar`: `%{topics_started, topics_total, exercises_seen, exercises_total, exercises_mature}` — `topics_total = length(Grammar.topics())`, `topics_started` = distinct `grammar_topic` having at least one non-new card, exercises over active cards with non-nil `grammar_topic`.
    - No `target_passed`, `days_remaining`, `current_week`, `week_title` (templates updated accordingly).
  - Dormancy: when `Speech.configured?/0` is false, all dashboard row-based metrics exclude `kind == :speak`; `count_new_introduced` excludes speak reviews for that day; active totals shrink and restore when configured.

- [ ] **Step 1: Update/add failing tests**
  - `curriculum_test.exs`: drop count tests; keep titles/labels/tracks/weekdays.
  - `study_dashboard_test.exs`: replace fixture deck builder to take explicit list/explicit modules (no `week_counts`); tests for:
    - defaults: `day == 1`, `settings.new_per_day == 10`, `seed_total == 0`, tracks include `%{track: :wortschatz, unit: :items, total: 0}` plus 4 others; 12 weeks entries with total 0 and titles; no target fields.
    - settings: accepts `0`, `50`; rejects `51` and `-1`; update persists.
    - elapsed day: start_date 120 days before `now` → `day == 121` (no freeze).
    - seed metrics with mixed cards including vocab item (produce/speak/listen) and grammar-tagged card: `seed_total`, seen/mature, vocab items seen/mature (produce only), listen/speak skill counts, grammar exercise counts/topics_started, track dynamic totals/units, week dynamic totals. Custom cards separate.
    - `new_left` capped by active new cards; speak cards not counted/introduced/queued when unconfigured; with key set speak counts appear; removing key hides reviewed speak due card from due counts/forecast/new_left/metrics.
    - streak/activity/forecast behavior preserved (adapt old tests).
  - LiveView tests: Today renders `Tag 1` (and `Tag 121` without `/90`), no `/ 300`, no `Zielzeitraum`, no `/ 90`, settings input `max="50"`, saving 50 works, error text mentions `0 bis 50`; Progress renders `Tag N`, `Karten gesehen`, dynamic totals, track names incl. `Wortschatz`, 12 module rows, `Vokabeln` items seen/total/mature, `Hören`/`Sprechen` rows, `Grammatik` topics/exercises, custom-card note, no `300er`, no `Zielzeitpunkt`/target date.
- [ ] **Step 2: Run** affected tests → failures.
- [ ] **Step 3: Implement**
  - Migration remove `:target_date` from `:settings` (verify `mix ecto.migrate` runs cleanly against existing dev DB; if SQLite adapter needs table rebuild, use `create table` copy/recreate pattern in same migration).
  - Setting schema/Study settings as Interfaces.
  - Rewrite `Study.dashboard/1` with row query selecting source/track/kind/week/grammar_topic/item_key/state/interval_days/due_at, applying dormancy filter; compute maps; keep streak/forecast/activity helpers.
  - Update `TodayLive` error copy/validation; templates per Interfaces (Today: day badge `Tag {@dashboard.day}`, lede `"Dein Weg durch Behörde, Arbeit und Alltag."`, remove target note/target date display, settings `max="50"`, keep track list showing unit label e.g. `"1.234 / 2.000 Wörter"` for items and `"x / y Karten"` for cards; Progress: all new sections with `progress_bar` components, module rows 1..12 with module title from `Curriculum.week_title/1`, vocab/grammar panels, activity/forecast unchanged).
- [ ] **Step 4: Run tests** — `mix test test/german_b1/study_dashboard_test.exs test/german_b1_web/live/today_live_test.exs test/german_b1_web/live/progress_live_test.exs test/german_b1/curriculum_test.exs` → PASS; run full `mix test` to find any leftover 300/90 assertions and update them.
- [ ] **Step 5: Commit** — `feat: dynamic dashboard and flexible pacing`

---

### Task 11: Study sessions for listen/speak/grammar filters, JS hooks and nav

**Files:**
- Modify: `lib/german_b1_web/router.ex`, `lib/german_b1_web/live/study_live.ex`, `study_live.html.heex`, `lib/german_b1_web/components/layouts.ex`, `lib/german_b1_web/components/study_components.ex`, `assets/js/app.js`, `priv/static/assets/css/app.css`
- Test: `test/german_b1_web/live/study_live_test.exs`, `test/german_b1_web/live/today_live_test.exs` (nav assertions if any)

**Interfaces:**
- Consumes: `Study.build_queue/2`, `Speech.configured?/0`, `Speech.error_message/1`, `AnswerCheck.dictation_correct?/2`, `diff_tokens/2`, `speak_hint/2`.
- Produces:
  - Routes: `live "/hoeren", StudyLive, :listen`, `live "/sprechen", StudyLive, :speak`; `/lernen` reads optional params `"grammatik"` slug.
  - `StudyComponents.kind_badge/1` labels for `:listen` ("Hören") and `:speak` ("Sprechen") plus existing labels; CSS badges for new kinds/tracks.
  - `StudyLive` behavior:
    - scope from action: `:study` + no `"grammatik"` param → `:all`; `:listen` → kind listen; `:speak` → kind speak; `:study` + params["grammatik"] → grammar_topic slug. `page_title`/eyebrow: "Lernen", "Hören", "Sprechen" or topic title (grammar filter shows `Grammatik: <title>` when found; unknown slug shows empty completion with back link).
    - Listens: front shows prompt, play button `data-speak={@current.card.answer}` labeled "Abspielen", hook container `phx-hook="AutoplaySpeech"` with `data-autoplay={@current.card.answer}` and `data-card-id={@current.card.id}`, form `phx-submit="check_listen"` with input `name="answer"` required autocomplete off, submit "Prüfen", button `phx-click="reveal"` "Antwort zeigen". Event `"check_listen"` with `%{"answer" => text}`: if dictation correct → `Study.review_card(id, :good, now)` and advance normally; else set `listen_miss: %{input: text, expected: card.answer, diff: AnswerCheck.diff_tokens(card.answer, text)}`, `revealed: true` (no review yet). Template when `listen_miss` shows expected sentence, diff tokens with classes (eq/del/ins), warning "Nicht ganz — schreib den Satz noch einmal.", and a single Again button (`phx-click="rate" phx-value-rating="1"`, label "Nochmal", preview from `previews`). Skip path uses existing reveal → back with normal rating grid. Any rating clears `listen_miss`/`revealed` and advances (learning re-append logic unchanged). Normalization/check never records duplicate reviews.
    - Speaking: when scope kind speak and `not Speech.configured?()` show setup section (id `speak-setup`, steps copy `.env.example` → `.env`, `DEEPSEEK_API_KEY=…`, restart with `./run.sh`, note key stays server-side), no queue/cards. When configured: front shows prompt + container `phx-hook="VoiceInput"` containing hidden mic button `data-mic-button`, `<span class="voice-status" data-voice-status>`, and form `phx-submit="check_speak"` with `phx-change="transcript_change"`, textarea `name="transcript"` bound to `@transcript`, submit "Prüfen", button `phx-click="reveal"` "Antwort zeigen", note about DeepSeek transcription. Events: `"transcript"` `%{"text" => text}` appends trimmed text to `@transcript` separated by single space (ignores blank); `"transcript_change"` sets `@transcript`; `"voice_error"` sets flash error (message default "Sprachaufnahme fehlgeschlagen."); `"check_speak"` with blank transcript puts flash error "Bitte nimm zuerst etwas auf." and stays; otherwise sets `revealed: true`, `speak_hint: AnswerCheck.speak_hint(transcript, card.answer)` (no rating yet); back shows answer/example/explanation, matched/missing word hint, suggestion line ("Empfehlung: Gut" when `all_matched`, else "Empfehlung: Nochmal"), and normal rating grid (learner clicks rating; existing `rate` path). Any rating clears `speak_hint`/`transcript`.
    - Existing produce/cloze/recognize flows, previews, session counts, completion, hints unchanged.
    - Keyboard: replace `phx-window-keydown="handle_key"` with a `phx-hook="StudyKeys"` on `#study-page`; JS hook attaches window keydown listener, ignores events when `event.target` is `INPUT`/`TEXTAREA`/`SELECT`/contentEditable or when ctrl/meta/alt pressed, otherwise calls `this.pushEvent("handle_key", {key: event.key})` (preventDefault for Space/Enter/1-4 as before). Existing server `handle_key` handles reveal/rating.
  - JS hooks in `assets/js/app.js`: add `StudyKeys` (mounted/destroyed listener) and `AutoplaySpeech` (mounted/updated: if card id changed and `speechSupported` and `data-autoplay` nonempty, call `speakText`; no replay of same card id); register both in `hooks`.
  - Navigation (`layouts.ex`): nav items `Heute /`, `Lernen /lernen`, `Hören /hoeren`, `Sprechen /sprechen`, `Grammatik /grammatik`, `Karten /karten`, `Fortschritt /fortschritt`, `Coach /coach` with sequence numbers 01..08; brand subtitle `"Dein Weg bis B1"`.
  - CSS in `priv/static/assets/css/app.css`: styles for `.listen-form`, `.listen-feedback`, `.diff-del`, `.diff-ins`, `.diff-eq`, `.speak-hint`, `.speak-matched`, `.speak-missing`, `.study-page textarea`, badges `.badge-track-wortschatz`, `.badge-kind-listen`, `.badge-kind-speak`.

- [ ] **Step 1: Write failing LiveView tests** (`async: false`; save/restore env):
  - Listen: seed a listen card (via `Seed.expand_vocab_item` or explicit); `/hoeren` renders prompt, "Abspielen", input, "Prüfen"; submitting correct answer via `render_submit(view, "check_listen", %{"answer" => " die frist läuft am freitag ab! "})` creates one review rating 3/prev new, advances/completes; wrong answer via `render_submit` shows expected sentence + diff + only "Nochmal" Again path and creates no review yet; clicking rate 1 creates one review rating 1; "Antwort zeigen" then rate works; `handle_key` still works for reveal/rate on normal card, and `check_listen` with wrong input then rate does not create duplicate review.
  - Speak: without `DEEPSEEK_API_KEY`, `/sprechen` shows `speak-setup` with instructions and no prompt/mic; with key `"sk-test"` and a speak card, `/sprechen` renders prompt + mic + textarea; `render_hook`? push event "transcript" via `render_hook`/`render_click`? Use `render_hook(view, "transcript", %{"text" => "Könnten Sie das wiederholen"})` or `view |> element(...) |> render_hook` where appropriate; assert transcript in textarea; blank `check_speak` flashes error and does not reveal/review; `check_speak` with transcript shows answer, hint missing/matched words, suggestion "Nochmal"/"Gut", then clicking rate 3 records review. Simulate voice_error event shows German error and keeps card. Test main `/lernen` excludes speak cards when unconfigured and includes when configured.
  - Filtered session: `/lernen?grammatik=perfekt` queues only perfekt-tagged cards; unknown topic shows no cards/completion; `/hoeren` only listen cards; `/sprechen` only speak cards.
  - Layout nav contains links `/hoeren`, `/sprechen`, `/grammatik`.
- [ ] **Step 2: Run** — `mix test test/german_b1_web/live/study_live_test.exs` → failures.
- [ ] **Step 3: Implement** LiveView, template, components/routes, JS hooks, CSS, nav.
- [ ] **Step 4: Run tests** — `mix test test/german_b1_web/live/study_live_test.exs` and full `mix test` → PASS (update legacy study tests only if markup assertions break, e.g. reveal still shows `Antwort zeigen` on produce cards). Run `mix assets.build` → succeeds.
- [ ] **Step 5: Commit** — `feat: add scheduled listen, speak and grammar study sessions`

---

### Task 12: Grammatik overview and topic pages

**Files:**
- Create: `lib/german_b1_web/live/grammar_live.ex`, `lib/german_b1_web/live/grammar_live.html.heex`
- Modify: `lib/german_b1_web/router.ex`
- Test: `test/german_b1_web/live/grammar_live_test.exs`

**Interfaces:**
- Consumes: `Grammar.topics/0`, `Grammar.get/1`, `Study.grammar_progress/0`, `Curriculum.week_title/1`.
- Produces:
  - Routes `live "/grammatik", GrammarLive, :index`, `live "/grammatik/:id", GrammarLive, :show`.
  - Index: lists all 35 topics grouped by module (1..12, module title from `Curriculum.week_title/1`), each with title, summary, progress bar seen/total (default `%{seen: 0, total: 0}` if absent), link to `/grammatik/:id`.
  - Show: for existing topic renders title, summary, module label, lesson sections (headings, text, examples with `de` + `en` escaped), progress, link "Üben" to `/lernen?grammatik=<id>` (id `practice-link`), back link `/grammatik`. Unknown id renders friendly "Thema nicht gefunden." with back link, no crash.

- [ ] **Step 1: Write failing tests**: index lists topic titles from `Grammar.topics()` and module groupings, links; seed 2 grammar cards for first topic with one marked `:review` → index shows `1 / 2`; show page renders section heading/text/example German+English, escaped HTML (seed/topic text test uses normal content; assert raw tags not injected by a fixture string `<script>`? Since topics static, test that HEEx uses `{}` escaping via to_string assertion on page with a card? Keep basic content assertion), Üben link href `/lernen?grammatik=<id>`; unknown id shows `Thema nicht gefunden`.
- [ ] **Step 2: Run** — `mix test test/german_b1_web/live/grammar_live_test.exs` → fails (route missing).
- [ ] **Step 3: Implement LiveViews/template/routes** — assign `progress: Study.grammar_progress()` on index; on show assign topic/not_found/progress; use `progress_bar` component.
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** — `feat: add grammar overview and lesson pages`

---

### Task 13: Karten filters for kind/grammar topic and wortschatz custom cards

**Files:**
- Modify: `lib/german_b1_web/live/cards_live.ex`, `cards_live.html.heex`
- Test: `test/german_b1_web/live/cards_live_test.exs`

**Interfaces:**
- Consumes: `Study.list_cards/1` filters `"kind"`, `"grammar_topic"`; `Grammar.topics/0`.
- Produces: `CardsLive` default filters include `"kind" => "all"`, `"grammar_topic" => "all"`; `filter` event merges those keys; template has selects for kind (alle/Produzieren/Hören/Sprechen/Lücke/Erkennen), grammar topics (alle + `title` options), track select includes Wortschatz, week label shows "Modul"; kind badges render new kinds; custom card form track select includes Wortschatz.

- [ ] **Step 1: Write failing tests**: extend fixture with a listen card and a grammar-tagged card; filter by `"kind" => "listen"` shows only listen card; filter by grammar_topic slug shows only tagged card; reset clears kind/grammar filters; select markup contains kind/grammar options; creating custom card with `"track" => "wortschatz"` succeeds and shows track label.
- [ ] **Step 2: Run** — `mix test test/german_b1_web/live/cards_live_test.exs` → failure.
- [ ] **Step 3: Implement** `CardsLive` assigns `grammar_topics` on mount; filter merge includes new keys; template selects/options/labels; update `@default_form` unchanged except select option.
- [ ] **Step 4: Run tests** → PASS.
- [ ] **Step 5: Commit** — `feat: add kind and grammar filters to card browser`

---

### Task 14: README, full test pass and smoke check

**Files:**
- Modify: `README.md`
- Test: full suite + manual smoke

**Interfaces:** none new.

- [ ] **Step 1: Update README** — replace 300-card/90-day/20-minute/12×25 claims with: ~2,000 active vocabulary items (each with produce/speak/listen SRS cards), original 300 situation cards kept, 35 grammar topics + lessons/exercises, scheduled Hören (browser TTS dictation) and Sprechen (DeepSeek ASR self-assessed) practice, Grammatik route, flexible pacing (`new_per_day` 0–50 default 10, no target date), new seed files/layout (`priv/seed/vocab/module_*.json`, `grammar_topics.json`, `grammar_cards.json`), updated honest limits (speaking needs key, dictation spelling-only, no pronunciation scoring, core inventory not all official words). Keep Docker/run/test/backup sections accurate.
- [ ] **Step 2: Run full checks**:
  - `mix format --check-formatted` (run `mix format` first if needed)
  - `mix compile --warnings-as-errors`
  - `mix test`
  - `mix assets.build`
  All must exit 0.
- [ ] **Step 3: Smoke-test migrated existing DB and fresh DB** — run a temporary copy of existing `data/german_b1_dev.db` via `DATABASE_PATH` (do not destroy the real file): run migrations/seeds (`DATABASE_PATH=... mix run priv/repo/seeds.exs` after `mix ecto.migrate` with same env) and verify via `sqlite3`/`mix run` that old card `w01-arbeit-01` state/reviews survived, card count matches 300 legacy + grammar + 6,000 vocab, listen/speak/grammar cards exist, re-run seeds reports 0 inserted; boot server on `PORT=4010` with temp DB and check `curl -s -o /dev/null -w '%{http_code}'` returns 200 for `/`, `/lernen`, `/hoeren`, `/sprechen`, `/grammatik`, `/karten`, `/fortschritt`, `/coach`, and one `/grammatik/<id>`; stop server.
- [ ] **Step 4: Commit** — `docs: update README for full B1 curriculum`

## Self-Review

- **Spec coverage:** schema/enums/track (T1), seed loader + expansion (T2), vocabulary 2,000 items/6,000 cards (T5–T8), grammar module/topics/exercises/pages (T3, T12), answer checking/dictation/speaking helpers (T4), queue filters + speak dormancy + grammar progress (T9), dynamic dashboard/settings/flexible pacing/Today/Progress (T10), listen/speak sessions/JS hooks/nav/CSS (T11), Cards filters (T13), README/verification (T14). Legacy 300 preservation tested in T1/T3/T8/T14; spec non-goals/limits reflected.
- **Type consistency:** `build_queue/2` opts keys match T9/T11; dashboard fields match T10 templates/tests; `AnswerCheck` signatures used in T11 and content tests; `Grammar.topics/0`/`get/1`, `Seed.load_cards/0`/`expand_vocab_item/1`, `Study.grammar_progress/0` consistent across tasks.
- **Review Focus mapped:** #1 T14 + T1/T8 idempotency; #2 T9/T10/T11; #3 T4/T11 listen tests; #4 T3/T5–T8 content tests; #5 T11 JS hooks/events and existing component tests.
