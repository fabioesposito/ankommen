# Mission-First German Method Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn B1 Kompass from a pre-made scenario deck into a mission-first, 60-minute daily German method with weekly real-life missions, image/audio personal cards, early sound drills, mission-scoped SRS, and a six-month Bürgeramt deadline.

**Architecture:** Keep the Phoenix LiveView + SQLite + SM-2 engine and the existing scenario deck. Add a `missions` layer (per-profile missions linked to cards, checklist, target date), scope new cards in the unfiltered queue to the current mission while keeping due reviews and all filtered/library sessions unchanged, add local image uploads for personal cards, add a `/toene` drill, and reshape `/` into the four-block session.

**Tech Stack:** Elixir 1.18+ / Phoenix 1.8 / Phoenix LiveView 1.1 / Ecto + SQLite (`exqlite`) / ExUnit / Phoenix.LiveViewTest / existing browser TTS (`data-speak`).

**Spec:** `docs/superpowers/specs/2026-12-29-mission-first-method-design.md`

## Global Constraints

- No new dependencies; no new npm packages.
- UI copy in German, matching existing tone; routes under the existing `live_session :app` auth hook.
- `new_per_day` default becomes **6** (range 0..50); due reviews never capped.
- Seed deck after top-up: **1,368 cards** = 156 phrases (4 cards each = 624) + 248 words (3 cards each = 744); per scenario: nachbarn/behoerde/arbeit 36 phrases + 60 words, alltag **48 phrases + 68 words**.
- Top-up IDs: `p-alltag-37`..`p-alltag-48`, `w-alltag-61`..`w-alltag-68`; existing items are never deleted or renumbered.
- Deadline mission seed key: `"behoerde-deadline"`, target date defaults to `settings.start_date + 6 months`, editable; Behörde missions become suggested when `days_until <= 42`.
- Seed sync never overwrites learner edits to seeded missions; only `mission_cards` rows with `source: :seed` are repaired; user links are preserved; missions removed from `missions.json` are kept.
- Personal/custom cards are private to the creator profile (`cards.profile_id`), exactly as today.
- Uploads: jpeg/jpg/png/webp only, max 5 MB, random filename in `data/uploads` (`config :german_b1, :uploads_dir` override), served read-only at `/uploads/:file`; no processing, no image search.
- No pronunciation scoring, no phoneme analysis, no STT grading; TTS only via existing `data-speak` click handler.
- Keep existing routes `/lernen`, `/hoeren`, `/sprechen`, `/szenarien`, `/dialoge`, `/karten`, `/fortschritt`, `/coach`, and all existing progress/review data.
- Platform: macOS, BSD tools; use `mix format --check-formatted` (never `sed -i`).

## Review Focus

Each line is pinned by a test in the named task:

1. **TTS unavailable in browser** — `/toene` still gives readable fallback instructions and text pair/hints instead of dead audio-only controls. (Task 9)
2. **Bad upload file (wrong extension / >5 MB)** — friendly German flash, card still saves without image; traversal/unknown filename in `/uploads/:file` returns 404. (Task 5)
3. **Seed re-sync after editing a seeded mission / attaching personal cards / editing seed files** — learner title, situation, checklist, target date, coach prompt and user card links survive; stale seed links repair only. (Task 3)
4. **No current mission, deleted mission, or overdue target date** — queue falls back to all-cards, Today has no dead-end, countdown shows overdue without lockout. (Tasks 3, 4, 8)
5. **Another profile's mission/card/upload ID used in a URL or event** — treated as not found, no title/situation/checklist/card leak. (Tasks 2, 6, 7, 10)

---

### Task 1: Alltag bar/transit top-up and per-scenario seed validation

**Files:**
- Modify: `priv/seed/scenarios/alltag.json`
- Modify: `lib/german_b1/seed.ex`
- Test: `test/german_b1/seed_test.exs`, `test/german_b1/scenario_content_test.exs`

**Interfaces:**
- Produces: `Seed.validate_scenario!/1` accepts counts per slug: `alltag` 48 phrases / 68 words, other slugs 36 / 60; `Seed.load_cards/0` returns 1,368 cards.
- Produces: alltag item keys `p-alltag-37`..`p-alltag-48` (6 bar small talk/ordering + 6 train/airport/hotel transit) and `w-alltag-61`..`w-alltag-68` (bar + transit words), consumed later by mission templates.

- [ ] **Step 1: Write the failing tests**

In `test/german_b1/seed_test.exs`:
- Change `scenario/1` and `valid_scenarios/0` so `alltag` builds 48 phrases and 68 words (others 36/60). Update card total assertion to `length(cards) == 1368`.
- Add assertions: `validate_scenario!` rejects alltag with 36 phrases (`~r/48 phrases/`) and 60 words (`~r/68 words/`), and accepts 36/60 for nachbarn.

In `test/german_b1/scenario_content_test.exs`:
- `assert_valid_scenario/1` uses per-slug counts and asserts alltag `length(phrases) == 48`, `length(words) == 68`.
- Deck test asserts `1_368` cards, `624` phrase cards, `744` vocab cards, unique `item_key` count `404`; per-scenario card totals: nachbarn 324, alltag **396**, behoerde 324, arbeit 324; card offsets in order: alltag starts at `Enum.at(cards, 324)["id"] == "p-alltag-01-produce"`, behoerde at `720`, arbeit at `1044`; nachbarn word start still `144`.
- Add content assertions: alltag answer text contains a bar/drink phrase and a transit phrase (e.g. `"Bar"`/`"Bier"` and `"Bahn"`/`"Flughafen"` or `"Zug"` — pick from the authored items).

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/seed_test.exs test/german_b1/scenario_content_test.exs`
Expected: FAIL on alltag counts (36 != 48) and total cards.

- [ ] **Step 3: Author the top-up content**

Append to `priv/seed/scenarios/alltag.json`:
- 12 phrase objects with ids `p-alltag-37`..`p-alltag-48`, each with `prompt`, `english`, `answer`, `explanation`; 6 bar lines (order drinks, ask for the bill/tab, ask what's recommended at the bar, say "just a small beer", ask to pay by card, say cheers) and 6 transit/travel lines (where is the platform, is this train to X, when does the next train leave, ask about a delay, ask where check-in is, ask about luggage). All unique prompts/answers; German natural, B1-ish.
- 8 word objects with ids `w-alltag-61`..`w-alltag-68`, each with `id`, `type` (one of `noun verb adjective adverb function phrase`), `term`, `prompt`, `example`, `explanation`; nouns start with `der/die/das`; `example` must contain the target form (`example_form` if used) as whole words. Cover bar + transit (e.g. das Bier, die Rechnung, die Bar, der Zug, der Bahnsteig, der Flughafen, die Verspätung, das Gepäck or similar).

In `lib/german_b1/seed.ex`:
- Replace hard-coded 36/60 in `validate_phrases!/2` and `validate_words!/2` with a per-slug map `@counts %{"alltag" => {48, 68}, _ => {36, 60}}` and error messages `"Invalid scenario #{slug}: expected #{expected} phrases"` / `"... #{expected} words"`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/seed_test.exs test/german_b1/scenario_content_test.exs test/german_b1_web/live/scenario_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add priv/seed/scenarios/alltag.json lib/german_b1/seed.ex test/german_b1/seed_test.exs test/german_b1/scenario_content_test.exs
git commit -m "feat(seed): add alltag bar and transit top-up"
```

---

### Task 2: Mission schema, migration, CRUD context and default tempo

**Files:**
- Create: `priv/repo/migrations/20261229000001_add_missions_and_images.exs`
- Create: `lib/german_b1/missions/mission.ex`
- Create: `lib/german_b1/missions/mission_card.ex`
- Create: `lib/german_b1/missions/checklist_item.ex`
- Create: `lib/german_b1/missions.ex`
- Modify: `lib/german_b1/study/card.ex` (`image_path` field + cast/validate)
- Modify: `lib/german_b1/study/setting.ex` (default 6, `current_mission_id`)
- Modify: `lib/german_b1/study.ex` (`get_settings/2` default `new_per_day: 6`)
- Modify: `lib/german_b1/profiles.ex` (`create_profile/1` default `new_per_day: 6`)
- Test: `test/german_b1/missions_test.exs` (new); update `test/german_b1/profiles_test.exs`, `test/german_b1_web/controllers/profile_controller_test.exs`, `test/german_b1/study_dashboard_test.exs` where default 10 is asserted (change to 6)

**Interfaces:**
- Produces schemas: `GermanB1.Missions.Mission` (`profile_id`, `seed_key`, `title`, `situation`, `scenario` Ecto.Enum `[:nachbarn, :alltag, :behoerde, :arbeit]` nullable, `arc` string, `target_date` date nullable, `coach_prompt` string nullable, `done_at` utc_datetime nullable, `position` integer, `has_many :mission_cards`, `has_many :checklist_items`); `MissionCard` (`mission_id`, `card_id`, `source` enum `[:seed, :user]`); `ChecklistItem` (`mission_id`, `label`, `done` boolean, `position`). `Setting` gets `belongs_to :current_mission, Mission`; `Card` gets `field :image_path, :string`.
- Produces `GermanB1.Missions` functions (all profile-scoped):

```elixir
list_missions(profile_id) :: [%Mission{}]   # order position, id; preload checklist_items, mission_cards
get_mission(profile_id, id) :: %Mission{} | nil   # nil for other profile's id
current_mission(profile_id) :: %Mission{} | nil
set_current(profile_id, mission_id) :: {:ok, %Mission{}} | {:error, :not_found}
create_mission(profile_id, attrs) :: {:ok, %Mission{}} | {:error, %Ecto.Changeset{}}
  # attrs: "title" (required, trimmed, max 120), "situation" (required, trimmed, max 500);
  # arc "custom", scenario nil, position = max(position)+1
update_mission(profile_id, mission_id, attrs) :: {:ok, %Mission{}} | {:error, changeset}
  # allowed: "title", "situation", "target_date" ("" or nil clears), "coach_prompt"
add_card(profile_id, mission_id, card_id, source \\ :user) :: {:ok, %MissionCard{}} | {:error, :not_found | %Ecto.Changeset{}}
  # card must be seed card or created by profile; unique (mission_id, card_id)
remove_card(profile_id, mission_id, card_id) :: :ok
add_checklist_item(profile_id, mission_id, label) :: {:ok, %ChecklistItem{}} | {:error, changeset}
toggle_checklist_item(profile_id, mission_id, item_id) :: {:ok, %ChecklistItem{}} | {:error, :not_found}
delete_checklist_item(profile_id, mission_id, item_id) :: :ok
progress(profile_id, mission_id) :: %{seen: non_neg_integer, total: non_neg_integer}
  # cards linked to mission; seen = card state != :new; dormant speak cards still counted as today
mission_card_list(profile_id, mission_id) :: [%Card{}]   # preload state for profile, order week, position, id
available_cards(profile_id, mission_id, q \\ "", limit \\ 20) :: [%Card{}]
  # produce-kind seed cards + profile's own cards, not already linked to mission, q matches prompt/answer/example, limit
```

- Produces migration: `cards.image_path`; `missions`; `mission_cards` (unique index `[:mission_id, :card_id]`, cascade delete both FKs); `mission_checklist_items`; `settings.current_mission_id` references `missions` on_delete `:nilify_all`.

- [ ] **Step 1: Write failing tests** (`test/german_b1/missions_test.exs`)

Cover:
- `create_mission/2` creates custom mission with arc `"custom"`, trimmed title/situation, increasing position; rejects blank title/situation.
- `set_current/2` updates setting; unknown or other-profile mission id returns `{:error, :not_found}` and leaves setting unchanged.
- `get_mission/2` returns nil for another profile's mission (build second profile via fixture).
- `update_mission/3` edits title/situation/target_date (ISO string or `Date`), clears target date with `""`, rejects invalid date; foreign mission returns error/not_found.
- `add_card/4` links a seed card and a personal card of the profile; rejects a card belonging to another profile with `:not_found`; duplicate returns changeset error; `remove_card/3` unlinks; `mission_card_list/2` returns cards with profile state preloaded; `progress/2` returns seen/total (mark one state `:learning`).
- Checklist: add trims label / rejects blank; toggle flips `done`; delete removes; foreign mission/item returns `:not_found`.
- `available_cards/3` returns seed produce cards + own cards, excludes cards already linked and other profiles' cards, filters by query.

Update existing default assertions: `test/german_b1/profiles_test.exs` (`new_per_day == 6`), `profile_controller_test.exs`, `study_dashboard_test.exs` line asserting default 10.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/missions_test.exs`
Expected: FAIL (`GermanB1.Missions` undefined / migration missing).

- [ ] **Step 3: Implement migration, schemas, context and default changes**

Migration `20261229000001_add_missions_and_images.exs` in `change/0`:
- `alter table(:cards) do add :image_path, :string end`
- `create table(:missions)` with `profile_id` references `profiles` on_delete `:delete_all`, `seed_key :string`, `title :string, null: false`, `situation :text, null: false`, `scenario :string`, `arc :string, null: false, default: "custom"`, `target_date :date`, `coach_prompt :text`, `done_at :utc_datetime`, `position :integer, null: false, default: 0`, timestamps; index `[:profile_id, :position]`; unique index `[:profile_id, :seed_key]` (SQLite allows multiple NULLs).
- `create table(:mission_cards)` with `mission_id` and `card_id` references on_delete `:delete_all`, `source :string, null: false, default: "user"`, timestamps; unique index `[:mission_id, :card_id]`; index `[:card_id]`.
- `create table(:mission_checklist_items)` with `mission_id` references on_delete `:delete_all`, `label :string, null: false`, `done :boolean, null: false, default: false`, `position :integer, null: false, default: 0`, timestamps; index `[:mission_id]`.
- `alter table(:settings) do add :current_mission_id, references(:missions, on_delete: :nilify_all) end`.

Implement changesets with trims/validations; `Missions` query helpers scope every query through `profile_id`; checklist order by position, id; `add_card` validates card visibility: seed cards or `card.profile_id == profile_id`; use `Ecto.Multi` or transaction for complete operations; `available_cards` filters `c.kind == :produce` and `(c.source == :seed and c.scenario in active scenarios) or (c.source == :user and c.profile_id == profile_id)`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/missions_test.exs test/german_b1/profiles_test.exs test/german_b1/study_dashboard_test.exs test/german_b1_web/controllers/profile_controller_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add priv/repo/migrations/20261229000001_add_missions_and_images.exs lib/german_b1/missions.ex lib/german_b1/missions lib/german_b1/study/card.ex lib/german_b1/study/setting.ex lib/german_b1/study.ex lib/german_b1/profiles.ex test/german_b1/missions_test.exs test/german_b1/profiles_test.exs test/german_b1/study_dashboard_test.exs test/german_b1_web/controllers/profile_controller_test.exs
git commit -m "feat(missions): add mission schema, context and tempo default"
```

---

### Task 3: Seed mission templates, sync rules, arc/suggestion logic and hooks

**Files:**
- Create: `priv/seed/missions.json`
- Create: `lib/german_b1/mission_seed.ex`
- Modify: `lib/german_b1/missions.ex` (seed sync, suggested/deadline/overview/complete/reopen)
- Modify: `lib/german_b1/profiles.ex` (call `Missions.seed_for_profile/1` inside `create_profile/1` transaction after settings + card states)
- Modify: `lib/german_b1/study.ex` (`import_seed/1` and `replace_seed/1`: after card changes call `Missions.seed_all/0`; in `replace_seed/1` delete `mission_cards` rows for stale card ids before deleting cards)
- Test: `test/german_b1/missions_seed_test.exs` (new)

**Interfaces:**
- Produces `GermanB1.MissionSeed.load/0 :: [map]` (decoded non-empty validated list from `priv/seed/missions.json`), `GermanB1.MissionSeed.validate!/1 :: :ok` (raises `ArgumentError` on bad shape).
- Produces `GermanB1.Missions` additions:

```elixir
seed_for_profile(profile_id) :: :ok
  # idempotent; sees settings; creates missing seed missions whose template has >= 1 item_key
  # resolving to an existing seed card; repairs only source :seed mission_cards; sets
  # current_mission_id to suggested_mission if setting is nil
seed_all() :: :ok
suggested_mission(profile_id, today \\ Date.utc_date()) :: %Mission{} | nil
deadline_mission(profile_id) :: %Mission{} | nil          # seed_key "behoerde-deadline"
days_until(%Mission{target_date: date}, today) :: integer | nil
overview(profile_id, today \\ Date.utc_date()) ::
  %{current: %Mission{} | nil, suggested: %Mission{} | nil, deadline: %Mission{} | nil, deadline_days: integer() | nil}
complete(profile_id, mission_id, now \\ DateTime.utc_now()) :: {:ok, %Mission{}} | {:error, :not_found}
  # sets done_at; if it was current, auto-advance current_mission_id to suggested_mission(profile_id, Date.utc_date(now)) or nil
reopen(profile_id, mission_id) :: {:ok, %Mission{}} | {:error, :not_found}
```

- Produces `priv/seed/missions.json` shape:

```json
{"missions": [{
  "seed_key": "...", "title": "...", "situation": "...",
  "scenario": "nachbarn|alltag|behoerde|arbeit", "arc": "start|travel|work|behoerde",
  "position": 1, "coach_prompt": "...", "item_keys": ["p-..."], "checklist": [], "deadline": false
}]}
```

Templates (positions fixed; slice `item_keys` from existing item keys — alltag bar/transit missions must use the Task 1 top-up ids where relevant; each mission 3–6 item keys; `coach_prompt` is an English system-prompt role description ending with the same `Korrektur:` instruction style as `Coach`):
1 start `start-nachbarn-begruessen` — Nachbarn begrüßen (nachbarn)
2 start `start-hund-haus` — Hund & Haus (nachbarn)
3 start `start-cafe-restaurant` — Café & Restaurant bestellen (alltag)
4 start `start-bar-abend` — Abend an der Bar (alltag, includes top-up bar items)
5 travel `travel-hotel-reise` — Hotel & Reise (alltag, includes top-up transit items)
6 travel `travel-restaurant-reklamieren` — Im Restaurant reklamieren & zahlen (alltag)
7 travel `travel-einladung-haus` — Einladung & Hilfe im Haus (nachbarn)
8 travel `travel-smalltalk` — Small Talk mit Fremden (nachbarn/alltag)
9 work `work-standup` — Stand-up-Update (arbeit)
10 work `work-code-review` — Code Review & Nachfragen (arbeit)
11 work `work-deployment-incident` — Deployment & Incident (arbeit)
12 work `work-kollegen-smalltalk` — Kollegen-Small-Talk (arbeit)
13 behoerde `behoerde-unterlagen` — Behörde: Unterlagen & Fragen (behoerde)
14 behoerde `behoerde-termin` — Termin & Anmeldung (behoerde)
15 behoerde `behoerde-aufenthaltstitel` — Aufenthaltstitel verlängern (behoerde)
16 behoerde `behoerde-nachfragen` — Nachfragen & Probleme (behoerde)
17 behoerde `behoerde-deadline` — Termin: Niederlassungserlaubnis (behoerde, `"deadline": true`, own item slice + seed checklist: Pass oder Reisepass, Biometrisches Foto, Aktueller Aufenthaltstitel, Nachweis Krankenversicherung, Nachweis Einkommen oder Rente, Mietvertrag oder Wohnungsgeberbestätigung, Nachweis Deutschkenntnisse (B1), Terminbestätigung)

Rules to implement:
- Seed mission creation: only when at least one template `item_key` resolves to a card (`Card.item_key == key`); deadline mission `target_date = Date.shift(settings.start_date, month: 6)`; checklist items seeded in order with `done: false`.
- Repair: for each existing seeded mission (matched by `profile_id + seed_key`), delete `mission_cards` `source: :seed` rows whose card is not in template item keys or no longer exists; insert missing template item links with `source: :seed`; never touch `source: :user` rows; never update mission fields.
- `suggested_mission`: incomplete (`done_at == nil`) seed missions only, ordered `position, id`. If deadline mission has `target_date` and `days_until <= 42` (including overdue) → first incomplete `arc == "behoerde"`; otherwise first incomplete with `arc != "behoerde"` (nil if none). Custom missions never suggested.
- `seed_for_profile` sets `settings.current_mission_id` only when it is nil; never overrides an existing/current custom choice.

- [ ] **Step 1: Write failing tests** (`test/german_b1/missions_seed_test.exs`)

Import a small real-key subset before creating profile (or call `Missions.seed_for_profile` after importing cards) covering keys used by at least templates 1–3, 17. Assertions:
- `MissionSeed.load/0` returns 17 missions, positions 1..17 unique, exactly one `deadline: true` with checklist; validation rejects duplicate seed_key, missing title/situation/coach_prompt/item_keys, unknown arc, unknown scenario, two deadline missions, duplicate position.
- Every `item_key` in `priv/seed/missions.json` exists in `Seed.load_cards()` item keys (load real deck).
- `seed_for_profile` creates only missions with resolvable item keys; creates `mission_cards` with `source: :seed`; sets current to suggested (first incomplete non-behoerde, position 1); deadline mission starts with `target_date == Date.shift(start_date, month: 6)` and ordered checklist.
- Idempotent: calling `seed_for_profile` twice does not duplicate missions/links/checklist.
- Preserves learner edits: update seeded mission title/situation/target_date, toggle a checklist item, add a user card link (`source: :user`) and add a user-sourced card whose id is a seed card; change seed card set and re-run `seed_for_profile`; all edits and user link survive, stale seed link removed, missing seed link restored. Removing a template from in-memory seed (test via validator/sync helper or remove file copy) does not delete existing mission.
- `suggested_mission`: skips behoerde when deadline > 42 days away; switches to behoerde first when ≤ 42 days or overdue; ignores done missions; returns nil when all eligible done; ignores custom missions.
- `complete`: sets `done_at`; when completing current, current advances to next suggested; completing last eligible clears current; completing a non-current mission leaves current. `reopen` clears `done_at`. `overview` returns current/suggested/deadline/deadline_days. `days_until` handles nil target; overdue is negative.
- `create_profile` with resolvable seed cards sets missions + current; `Study.import_seed`/`replace_seed` re-sync links for existing profiles; deleting a stale seed card removes its mission links.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/missions_seed_test.exs`
Expected: FAIL (templates/file/functions missing).

- [ ] **Step 3: Implement templates, validator, sync and hooks**

Implement `MissionSeed` with `@missions_path Path.join(:code.priv_dir(:german_b1), "seed/missions.json")`, `load/0` (`File.read! |> Jason.decode! |> validate!`), `validate!/1` with explicit `raise ArgumentError, "..."` messages. Implement `Missions` additions with `Repo` queries and transactions. Hook `Profiles.create_profile/1` before returning profile; call `Missions.seed_all()` inside `Study.import_seed/1` and `Study.replace_seed/1` transactions after card writes/stale cleanup; in `replace_seed` add `Repo.delete_all(from mc in MissionCard, where: mc.card_id in ^stale_ids)` before card deletion.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/missions_seed_test.exs test/german_b1/missions_test.exs test/german_b1/study_test.exs test/german_b1/profiles_test.exs`
Expected: PASS. (Existing tests using fake `w01-...` ids create no seed missions, so legacy queue behavior stays intact.)

- [ ] **Step 5: Commit**

```bash
git add priv/seed/missions.json lib/german_b1/mission_seed.ex lib/german_b1/missions.ex lib/german_b1/profiles.ex lib/german_b1/study.ex test/german_b1/missions_seed_test.exs
git commit -m "feat(missions): seed mission arc, sync rules and deadline logic"
```

---

### Task 4: Mission-scoped new cards and personal-card priority

**Files:**
- Modify: `lib/german_b1/study.ex` (`build_queue/3`, helpers)
- Test: `test/german_b1/study_mission_queue_test.exs` (new)

**Interfaces:**
- Consumes: `Missions` schema/tables from Task 2.
- Produces `Study.build_queue(profile_id, now \\ ..., opts \\ [])` behavior:
  - `opts == []` and settings has a `current_mission_id` belonging to profile → new cards limited to (a) profile's own personal cards (`source: :user, profile_id: profile_id`, state `:new`) first, then (b) seed/accessibility-filtered cards in `mission_cards` for the current mission with state `:new`, no duplicates, capped by remaining `new_per_day`. Due cards unchanged (all due cards, any mission).
  - `opts == []` and no current mission → existing all-cards behavior.
  - `opts != []` (scenario/item_type/kind filters; `/hoeren`, `/sprechen`, `/szenarien` sessions) → existing behavior unchanged.
  - Speak dormancy and `@active_scenarios` accessibility checks still apply to both queries.
- Produces private `mission_scope_active?/2` reading settings + mission ownership (nil-safe).

- [ ] **Step 1: Write failing tests** (`test/german_b1/study_mission_queue_test.exs`)

Setup: import seed cards with distinct scenarios/weeks; create profile; create mission M1 (add seed cards S1,S2), M2 (seed S3); set M1 current; create personal card P1 (unlinked) and P2 (linked M1). Assertions:
- `build_queue(profile.id, now)` new cards are personal P1/P2 first, then S1/S2; S3 excluded; ordering P1/P2 by id/position then mission seed by week/position/id.
- Personal card of another profile never appears.
- Due review card from S3 (set state `:review`, due past) IS included despite not in current mission.
- `new_per_day` cap applies to the combined personal+mission list.
- Clearing current mission (`Repo.update` setting current_mission_id nil) restores old all-accessible-new behavior.
- Filtered queue: `build_queue(profile.id, now, scenario: :arbeit)` and `kind: :listen` include new cards from non-current missions (old behavior), proving library/focused sessions unaffected.
- Unconfigured DeepSeek hides `speak` cards among mission-scoped new cards too.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/study_mission_queue_test.exs`
Expected: FAIL (new cards include M2/cards or lack personal priority).

- [ ] **Step 3: Implement queue scoping in `lib/german_b1/study.ex`**

Keep `due` query as is (with `apply_queue_opts`). Extract new-card fetching into `new_cards(profile_id, settings, remaining, opts)`: if `opts != []` or no valid current mission → existing single query; otherwise two queries — personal first (`source == :user and profile_id == ^profile_id`), then remaining `mission_cards` join cards/states for current mission excluding `source == :user`, both with `apply_queue_opts(profile_id, opts)` (speak dormancy/scenario accessibility). Preserve order `[asc: c.week, asc: c.position, asc: c.id]`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/study_mission_queue_test.exs test/german_b1/study_queue_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1/study.ex test/german_b1/study_mission_queue_test.exs
git commit -m "feat(study): scope new cards to current mission with personal priority"
```

---

### Task 5: Local uploads and card images

**Files:**
- Create: `lib/german_b1/uploads.ex`
- Create: `lib/german_b1_web/controllers/upload_controller.ex`
- Modify: `config/test.exs` (`uploads_dir`)
- Modify: `lib/german_b1_web/router.ex` (`get "/uploads/:file", UploadController, :show` in browser scope)
- Modify: `lib/german_b1/study/card.ex` (cast/validate `image_path`)
- Modify: `lib/german_b1/study.ex` (`create_card/2` passes image_path)
- Modify: `lib/german_b1_web/live/cards_live.ex` + `cards_live.html.heex` (upload + thumbnail)
- Modify: `lib/german_b1_web/live/study_live.html.heex` (card image)
- Test: `test/german_b1/uploads_test.exs`, `test/german_b1_web/controllers/upload_controller_test.exs` (new); update `test/german_b1_web/live/cards_live_test.exs`, `test/german_b1_web/live/study_live_test.exs`

**Interfaces:**
- Produces `GermanB1.Uploads`:

```elixir
dir() :: String.t()          # Application.get_env(:german_b1, :uploads_dir) || Path.join(Path.dirname(db_path), "uploads"); mkdir_p!
url(filename) :: String.t()  # "/uploads/" <> filename
store(source_path, original_name) :: {:ok, String.t()} | {:error, :invalid_type | :too_large | :missing}
  # ext whitelist .jpg .jpeg .png .webp (case-insensitive, normalized lowercase);
  # rejects > 5_000_000 bytes; generates Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false) <> ext;
  # copies file into dir/0
```
- Produces `UploadController.show/2`: validates filename against `~r/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/`; rejects invalid/missing with 404 `"Nicht gefunden"`; `send_file` with content-type (image/jpeg, image/png, image/webp); no directory traversal.
- Produces `Card.custom_changeset/2` casts `:image_path`, validates length max 255 and format when present (nil/"" → nil).
- Produces `Study.create_card/2` accepts `"image_path"` in attrs.
- Produces CardsLive: `allow_upload(:image, accept: ~w(.jpg .jpeg .png .webp), max_entries: 1, max_file_size: 5_000_000)`; form `id="card-form"` gains `phx-change="validate_card"` and `<.live_file_input upload={@uploads.image} />`; submit consumes upload, stores file; on store error saves card without image and flashes `"Bild konnte nicht gespeichert werden — Karte wurde ohne Bild gespeichert."`; listing shows `<img src={Uploads.url(card.image_path)} ...>` thumbnail when present.
- Produces StudyLive card front: `<img :if={@current.card.image_path} src={Uploads.url(@current.card.image_path)} class="card-image" alt="" />` above/before card prompt for all kinds.

- [ ] **Step 1: Write failing tests**

`test/german_b1/uploads_test.exs`:
- `store/2` with valid `.png` temp file returns `{:ok, filename}` matching `~r/^[A-Za-z0-9_-]+\.png$/`, file exists in `Uploads.dir()` with same bytes, second store gets different filename.
- Rejects `.gif`/`.svg`/no ext → `{:error, :invalid_type}`; file size > 5_000_000 → `{:error, :too_large}`; missing source → `{:error, :missing}`.
- `config/test.exs` sets `config :german_b1, uploads_dir: Path.expand("../tmp/uploads", __DIR__)`; tests clean `Uploads.dir()` files in `on_exit`.

`test/german_b1_web/controllers/upload_controller_test.exs`:
- Store a file, `get(conn, ~p"/uploads/#{filename}")` returns 200, body equals file bytes, content-type image/png.
- `get(conn, "/uploads/nope.png")` → 404; `"/uploads/..%2Fsecret.png"` / `"../secret.png"` → 404; non-whitelisted extension → 404.

`cards_live_test.exs` additions:
- Form has file input; upload tiny PNG content via `file_input(view, "#card-form", :image, ...)`; `render_upload`; submit with prompt/answer/track; assert new card `image_path` matches filename, file exists, listing contains `src="/uploads/...`.
- Card save still succeeds without image.

`study_live_test.exs` addition:
- Create personal card with `"image_path" => "test.png"`, set current mission to a mission containing it (or leave no mission so fallback queue includes it), visit `/lernen`, assert `html =~ ~s(src="/uploads/test.png")` on card front.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/uploads_test.exs test/german_b1_web/controllers/upload_controller_test.exs test/german_b1_web/live/cards_live_test.exs`
Expected: FAIL (modules/route missing).

- [ ] **Step 3: Implement module, controller, route, context and views**

Implement `Uploads`, controller, route, `Card.custom_changeset` image_path cast/validation (format regex `~r/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/`), CardsLive upload lifecycle (`allow_upload` in mount; `handle_event("validate_card", %{"card" => params}, socket)` stores form + returns socket; `save_card` consumes upload via `consume_uploaded_entries(socket, :image, fn %{path: path}, entry -> Uploads.store(path, entry.client_name) end)`; error handling as above), template input/thumbnail, StudyLive image.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/uploads_test.exs test/german_b1_web/controllers/upload_controller_test.exs test/german_b1/study_test.exs test/german_b1_web/live/cards_live_test.exs test/german_b1_web/live/study_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1/uploads.ex lib/german_b1_web/controllers/upload_controller.ex config/test.exs lib/german_b1_web/router.ex lib/german_b1/study/card.ex lib/german_b1/study.ex lib/german_b1_web/live/cards_live.ex lib/german_b1_web/live/cards_live.html.heex lib/german_b1_web/live/study_live.html.heex test/german_b1/uploads_test.exs test/german_b1_web/controllers/upload_controller_test.exs test/german_b1_web/live/cards_live_test.exs test/german_b1_web/live/study_live_test.exs
git commit -m "feat(cards): add local image uploads for personal cards"
```

---

### Task 6: Missions list page, create/activate/complete/target actions and nav

**Files:**
- Create: `lib/german_b1_web/live/missions_live.ex`, `lib/german_b1_web/live/missions_live.html.heex`
- Modify: `lib/german_b1_web/router.ex` (`live "/missionen", MissionsLive, :index`)
- Modify: `lib/german_b1_web/components/layouts.ex` (add `Missionen` `/missionen`)
- Test: `test/german_b1_web/live/missions_live_test.exs` (new); update `test/german_b1_web/live/today_live_test.exs` nav href loop when needed

**Interfaces:**
- Consumes: `Missions.list_missions/1`, `overview/2`, `create_mission/2`, `set_current/2`, `complete/3`, `reopen/2`, `update_mission/3`, `seed_for_profile/1`; `Missions.days_until/2`.
- Produces route `/missionen`, live_action `:index`, page_title `"Missionen"`, active nav `:missions`.
- UI copy/ids: header `Missionen`; current mission panel; create form `id="mission-form"` fields `mission[title]`, `mission[situation]`, submit `Mission anlegen`; list `id="mission-list"` rows with `id={"mission-#{mission.id}"}`, title, situation, arc label, target date + countdown (`"noch N Tage"`, `"heute"`, `"überfällig"`), progress `seen / total`, link `/missionen/:id` (`Details`), buttons `"Als aktuell"` (`phx-click="set_current"`), `"Erledigt"`/`"Wieder öffnen"`, target date form (`phx-submit="set_target"`, input `name="date"` type date) with `"Datum speichern"`.
- Events: `"create"` with `%{"mission" => %{"title","situation"}}` (shows error messages, keeps input on error, flash `"Mission angelegt."` on success); `"set_current"`/`"complete"`/`"reopen"` with `%{"id"}`; `"set_target"` with `%{"id", "date"}`.
- Mount calls `Missions.seed_for_profile(profile_id)` then loads list + overview.

- [ ] **Step 1: Write failing tests** (`missions_live_test.exs`)

Setup: import real seed item keys for a few templates (or call `Missions.seed_for_profile` after `Seed`-like import), so seeded missions exist. Tests:
- `/missionen` renders all seeded missions ordered by position, current mission marked, progress `0 / N`; nav contains `href="/missionen"`.
- Create valid custom mission → flash `"Mission angelegt."`, appears at end (`arc custom`), persists with trimmed values; blank title shows error and no mission created.
- `set_current` on another mission updates current panel and setting.
- `complete` on current advances to suggested next (assert `current_mission_id` changes); `reopen` clears done and shows `"Wieder öffnen"` flips back.
- `set_target` stores ISO date string and renders countdown; empty date clears target; invalid date shows error and does not crash.
- Overdue mission (target_date yesterday) renders `"überfällig"` without hiding or locking the mission.
- Nav shows new `Missionen` entry on Today too.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1_web/live/missions_live_test.exs`
Expected: FAIL (`MissionsLive` / route missing).

- [ ] **Step 3: Implement LiveView, template, route and nav link**

Use `<Layouts.app active={:missions}>`; reuse existing CSS classes (`page-head`, `panel`, `scenario-card`, `btn`, `progress_bar`, `stat-grid`) and add minimal extra CSS only if needed (hand-written `priv/static/assets/css/app.css`). Arc labels: start→`Start`, travel→`Reisen`, work→`Arbeit`, behoerde→`Behörde`, custom→`Eigene`. Add nav entry after Heute: `%{key: :missions, href: "/missionen", label: "Missionen", num: "02"}` and renumber remaining entries.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1_web/live/missions_live_test.exs test/german_b1_web/live/today_live_test.exs`
Expected: PASS (update Today nav href loop to include `/missionen` if the test loops over nav paths).

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1_web/live/missions_live.ex lib/german_b1_web/live/missions_live.html.heex lib/german_b1_web/router.ex lib/german_b1_web/components/layouts.ex test/german_b1_web/live/missions_live_test.exs test/german_b1_web/live/today_live_test.exs
git commit -m "feat(missions): add missions list page and actions"
```

---

### Task 7: Mission detail page, checklist and card picker

**Files:**
- Create: `lib/german_b1_web/live/mission_live.ex`, `lib/german_b1_web/live/mission_live.html.heex`
- Modify: `lib/german_b1_web/router.ex` (`live "/missionen/:id", MissionLive, :show`)
- Test: `test/german_b1_web/live/mission_live_test.exs` (new)

**Interfaces:**
- Consumes: `Missions.get_mission/2`, `update_mission/3`, `mission_card_list/2`, `available_cards/4`, `add_card/4`, `remove_card/3`, `add_checklist_item/3`, `toggle_checklist_item/3`, `delete_checklist_item/3`, `progress/2`.
- Produces route `/missionen/:id`, active nav `:missions`; not-found state with `"Mission nicht gefunden."` and link `/missionen`.
- Template ids/events: edit form `id="mission-edit-form"` (`mission[title]`, `mission[situation]`, `mission[target_date]`, submit `"Speichern"` → `"save_mission"`); checklist list `id="checklist"` items with toggle (`phx-click="toggle_checklist"` `phx-value-id`), delete (`"delete_checklist"`), add form `id="checklist-form"` (`name="label"`, submit `"Punkt hinzufügen"` → `"add_checklist"`); linked cards list `id="mission-cards"` each prompt/answer/image thumb with remove button (`"remove_card"`); available cards search form `id="card-search"` (`name="q"` → `"search"`), results with add button (`"add_card"` `phx-value-id`); links to `/dialoge?scenario=<slug>` when scenario and `/coach?mission=<mission.id>`; `phx-value-id` parsing integer; all actions reload mission/list.

- [ ] **Step 1: Write failing tests** (`mission_live_test.exs`)

- Visit `/missionen/:id` for seeded mission shows title, situation, scenario, target date/countdown if deadline, checklist items (deadline mission shows 8 seeded items), linked cards, progress.
- Edit title/situation/target date persists and shows flash; blank title shows error.
- Add checklist item trims/creates; toggle marks done (renders checked state); delete removes; blank rejected.
- Search `"Hund"`/prompt shows matching available cards; add button links card, appears in mission card list, removed from available results; remove button unlinks card (seed card remains in DB); personal card of profile addable.
- Add same card twice via event does not duplicate (flash/error, still one link).
- Foreign mission id (create mission in second profile) → shows `"Mission nicht gefunden."` and does not render the other profile's title/situation/checklist; invalid non-numeric id → not found.
- Mission detail links include `/dialoge?scenario=...` and `/coach?mission=...` for a mission with scenario.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1_web/live/mission_live_test.exs`
Expected: FAIL (route/LiveView missing).

- [ ] **Step 3: Implement LiveView and template**

Handle `mount(%{"id" => id}, _session, socket)` with integer parsing (`Integer.parse`); assign `mission`, `mission_cards`, `checklist_items`, `available`, `search`, `form`, form errors. All events call profile-scoped `Missions` functions and reload; unknown/foreign mission stays not-found. Keep German copy/errors.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1_web/live/mission_live_test.exs test/german_b1_web/live/missions_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1_web/live/mission_live.ex lib/german_b1_web/live/mission_live.html.heex lib/german_b1_web/router.ex test/german_b1_web/live/mission_live_test.exs
git commit -m "feat(missions): add mission detail, checklist and card picker"
```

---

### Task 8: Today redesign — four-block session, mission hero, capture form and input tip

**Files:**
- Create: `lib/german_b1/input_ideas.ex`
- Modify: `lib/german_b1_web/live/today_live.ex`, `today_live.html.heex`
- Modify: `lib/german_b1_web/components/layouts.ex` (nav label/section order as spec; add `Töne` in Task 9 when route exists)
- Test: `test/german_b1/input_ideas_test.exs` (new); update `test/german_b1_web/live/today_live_test.exs` (rewrite scenario-first assertions); check `test/german_b1_web/live/progress_live_test.exs` etc. for Today expectations

**Interfaces:**
- Produces `GermanB1.InputIdeas.tip(date) :: String.t()` — non-empty German suggestion, rotates weekly by `rem(div(Date.to_gregorian_days(date), 7), length(@tips))`, `@tips` ≥ 6 items (series with subtitles, podcast, YouTube, German news, children's show, film without subtitles).
- TodayLive mount: `allow_upload(:image, accept: ~w(.jpg .jpeg .png .webp), max_entries: 1, max_file_size: 5_000_000)`; assigns `dashboard` (`Study.dashboard/2`), `overview` (`Missions.overview/2`), `input_tip`; calls `Missions.seed_for_profile(profile_id)` before loading overview. Form assigns `capture_form` default `%{"prompt" => "", "answer" => ""}` and `capture_errors` map.
- Today template required elements/ids:
  - Header keeps `Tag N`, `"Dein Weg durch Behörde, Arbeit und Alltag."` may be replaced with mission-focused lede; keep `Tag` test compatibility.
  - Hero `id="today-mission"`: if current mission → title, situation, progress `seen / total`, link `/missionen/:id`; if deadline mission exists → `"Behörde in N Tagen"` / `"Behörde: heute"` / `"Behörde: überfällig"` with target date; if no current mission → `"Noch keine Mission gewählt."` + link `/missionen` (no dead-end).
  - Four blocks `id="session-blocks"`: `Töne` (10 Min, link `/toene`), `Chunks` (25 Min, link `/lernen` with `due_reviews`/`new_left` counts), `Rollenspiel` (15 Min, links `/dialoge` + `/coach?mission=<id>` or `/coach`), `Capture` (10 Min, form `id="capture-form"` fields `capture[prompt]`, `capture[answer]`, optional file input `:image`, submit `"Karte speichern"`).
  - Next-mission hint from `overview.suggested` (title + link `/missionen`), weekly input tip `id="input-tip"`, settings form `id="settings-form"` (keep `new_per_day` 0..50), streak/due stats, 7-day forecast, link to `/fortschritt`.
  - Scenario grid and `/szenarien/...` links removed from Today (library remains on `/szenarien`).
- TodayLive event `"capture"` with `%{"capture" => %{"prompt","answer"}}`: trim/validate via `Study.create_card(profile_id, %{"prompt","answer","track" => "alltag", "image_path" => stored})` (consume upload like CardsLive; on store error save without image and flash warning); on success, if current mission exists call `Missions.add_card(profile_id, current.id, card.id, :user)`; flash `"Karte gespeichert."`; clear form; on changeset error show German field errors and keep input. Event `"validate_capture"` returns socket.

- [ ] **Step 1: Write failing tests**

`test/german_b1/input_ideas_test.exs`: `tip/1` returns non-empty string; same on same day, changes across a 7-day step, wraps over list length; all tips distinct.

Rewrite `today_live_test.exs` first test to assert: nav hrefs include `/missionen`, `/lernen`, `/dialoge`, `/coach`, `/karten`, `/fortschritt`, `/szenarien`; "Dein Weg..." or new hero text; four block labels `Töne`, `Chunks`, `Rollenspiel`, `Capture` and minute labels; `id="session-blocks"`, `id="capture-form"`, `id="input-tip"`; current mission title/situation shown when mission seeded/current, `id="today-mission"`; no `href="/szenarien/nachbarn"` grid links in Today; `"Fällige Wiederholungen (7 Tage)"` still present; settings form still works (update default new_per_day expectation to 6 if asserted).

Add TodayLive tests:
- No missions/no seed cards → `"Noch keine Mission gewählt."`, no crash, completion state still works.
- Mission with deadline within window shows `"Behörde in N Tagen"`; overdue deadline shows `"Behörde: überfällig"`.
- Capture valid text creates personal card (track alltag, source user), links it to current mission (`mission_cards` row), shows flash, form clears; queue/page reflects new card; shared profile privacy: other profile's Today does not show card.
- Capture blank prompt shows error, creates no card.
- Capture with uploaded PNG saves image_path + file, form shows file input.
- Suggested next mission hint shows title/link when current exists.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/input_ideas_test.exs test/german_b1_web/live/today_live_test.exs`
Expected: FAIL.

- [ ] **Step 3: Implement InputIdeas, TodayLive and template**

Rewrite `today_live.ex`/`.html.heex` around `dashboard` + `overview`; reuse existing components (`progress_bar`) and CSS classes; add small CSS for `session-blocks`, `card-image`, capture form if gaps exist. Keep `ready?` behavior; links point to existing/new routes (Töne route added Task 9 — link can exist before route? Add `/toene` route in Task 9; to keep Today test green before Task 9, either add a placeholder route in Task 9 commit and have Today test only assert Töne label/href without visiting until Task 9, or add route in Task 9 first. Keep test asserting `href="/toene"` in HTML; visiting `/toene` is tested in Task 9.)

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/input_ideas_test.exs test/german_b1_web/live/today_live_test.exs test/german_b1_web/live/study_live_test.exs test/german_b1_web/live/scenario_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1/input_ideas.ex lib/german_b1_web/live/today_live.ex lib/german_b1_web/live/today_live.html.heex lib/german_b1_web/components/layouts.ex priv/static/assets/css/app.css test/german_b1/input_ideas_test.exs test/german_b1_web/live/today_live_test.exs
git commit -m "feat(today): mission hero, four-block session and capture form"
```

---

### Task 9: Töne — sound seed, drill logic and `/toene` page

**Files:**
- Create: `priv/seed/sounds.json`
- Create: `lib/german_b1/sound_drill.ex`
- Create: `lib/german_b1_web/live/tones_live.ex`, `tones_live.html.heex`
- Modify: `lib/german_b1_web/router.ex` (`live "/toene", TonesLive, :tones`)
- Modify: `lib/german_b1_web/components/layouts.ex` (add `Töne` `/toene` nav entry)
- Test: `test/german_b1/sound_drill_test.exs`, `test/german_b1_web/live/tones_live_test.exs` (new)

**Interfaces:**
- Produces `priv/seed/sounds.json`:

```json
{
  "pairs": [{"id": "ue-u", "a": "über", "b": "Ufer", "ipa_a": "ˈyːbɐ", "ipa_b": "ˈuːfɐ", "hint": "ü rund, u ohne Lippenrundung"}],
  "sounds": [{"letters": "ü", "ipa": "yː", "example": "über", "tip": "Lippen runden wie bei u"}]
}
```
Content: ≥ 10 distinct German minimal pairs (e.g. ü/u, ö/o, ch/k, r/l, ei/ie, voiced/unvoiced, short/long vowel variants; all words real German), ≥ 8 cheat-sheet sounds with IPA + example + short tip. All ids unique, all fields non-empty strings.

- Produces `GermanB1.SoundDrill`:

```elixir
load_seed() :: %{pairs: [map], sounds: [map]}        # reads priv/seed/sounds.json, validates
validate_seed!(map) :: :ok                            # raises ArgumentError with clear message
pairs_for(date, count \\ 3) :: [map]                  # deterministic weekly rotation over pairs, wraps
backchain_segments(sentence) :: [String.t()]
  # trim; split on whitespace; return growing suffixes from last word to full sentence
  # "Ich hätte gern einen Kaffee" -> ["Kaffee", "einen Kaffee", "gern einen Kaffee", "hätte gern einen Kaffee", "Ich hätte gern einen Kaffee"]
  # one word -> [word]; "" -> []
drill(profile_id, date \\ Date.utc_date()) :: %{pairs: [map], backchains: [%{sentence: String.t(), segments: [String.t()]}], sounds: [map]}
  # backchains: up to 2 distinct phrase answers (kind :produce, item_type :phrase) linked to current mission,
  # ordered by card id; [] when no current mission/mission has no phrase cards
target_choice(pair, date) :: "a" | "b"
  # deterministic per pair + date (e.g. rem(:erlang.phash2({pair["id"], Date.to_gregorian_days(date)}), 2))
```

- Produces `/toene` TonesLive: page_title `"Töne"`, active nav `:tones`; round over `drill.pairs` with state `pair_index`, `answered` (`nil | "a" | "b"`), `feedback` (`nil | :correct | :wrong`); pair card `id="pair-drill"` shows two listen buttons `data-speak={pair.a}` / `data-speak={pair.b}` with `data-rate="0.7"`, answer buttons `phx-click="answer_pair"` `phx-value-choice="a"|"b"` (`A`/`B` labels), after answer shows `"Richtig!"`/`"Fast!"`, hint, both words + IPA, button `phx-click="next_pair"` `"Weiter"`; after last pair shows completion state; backchain section `id="backchains"` with each sentence and each segment as a `data-speak={segment} data-rate="0.7"` button in returned order (shortest→full), plus full sentence button; if no backchains shows `"Wähle eine Mission, um Sätze zu üben."`; sounds cheat sheet `id="sounds"` table letters/IPA/example/tip with listen buttons; always render fallback paragraph (`id="tts-fallback"`) with text hint for browsers without speech synthesis (e.g. `"Kein Vorlesen möglich? Lies die Wörter laut und achte auf den Unterschied."`) and pair words are readable in the answer area; template does not depend on JS hooks beyond `data-speak`.

- [ ] **Step 1: Write failing tests**

`sound_drill_test.exs`:
- `load_seed/0` returns ≥ 10 pairs, ≥ 8 sounds, validates; `validate_seed!/1` rejects missing/empty fields, duplicate ids, empty lists, non-string fields.
- `backchain_segments/1` exact assertions for `"Ich hätte gern einen Kaffee"` (list above), `"Hallo"` → `["Hallo"]`, `"  Hallo   Welt "` → `["Welt", "Hallo Welt"]`, `""` → `[]`.
- `pairs_for/2` deterministic for a date, returns requested count wrapping around, rotates across a 7-day step.
- `target_choice/2` deterministic for pair + date and returns `"a"` or `"b"`.
- `drill/2`: with current mission linked to phrase produce cards returns up to 2 backchains with matching sentences and segments; without mission returns `backchains: []`; includes pairs + sounds.

`tones_live_test.exs`:
- `/toene` renders `Töne`, pair audio buttons with `data-speak`, fallback text `id="tts-fallback"`, sounds table, backchains empty hint when no mission.
- Clicking `answer_pair` with correct/incorrect choice shows `"Richtig!"` or `"Fast!"` + hint/IPA; `next_pair` advances; finishing all pairs shows completion; backchains render segments as `data-speak` buttons; mission with phrase cards shows sentences in backchains.
- Nav contains `href="/toene"` and is marked active on `/toene`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/sound_drill_test.exs test/german_b1_web/live/tones_live_test.exs`
Expected: FAIL.

- [ ] **Step 3: Implement seed data, SoundDrill and TonesLive**

Write `sounds.json` carefully checked for German spelling/IPA; helper to lookup pair by id; query backchains with `Repo` joining `mission_cards` + `cards`, `distinct: true`, ordered by `c.id` limit 2. TonesLive builds the round from `SoundDrill.drill(profile_id, date)`. Each pair round asks `"Welches Wort hörst du?"`: a listen button plays only the target word (`pair.a` or `pair.b` per `target_choice(pair, date)`) via `data-speak`; two answer buttons `A`/`B` call `answer_pair`; the event compares the choice to `target_choice(pair, date)` and sets `answered` + `feedback` (`:correct | :wrong`), revealing both words + IPA + hint and `"Weiter"`. Before answering show only the listen button and `A`/`B` buttons. Fallback: a `<details id="tts-fallback">` with text `"Kein Vorlesen möglich? Wörter anzeigen und laut lesen."` listing both words + IPA so the drill stays usable without TTS.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/sound_drill_test.exs test/german_b1_web/live/tones_live_test.exs test/german_b1_web/live/today_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add priv/seed/sounds.json lib/german_b1/sound_drill.ex lib/german_b1_web/live/tones_live.ex lib/german_b1_web/live/tones_live.html.heex lib/german_b1_web/router.ex lib/german_b1_web/components/layouts.ex test/german_b1/sound_drill_test.exs test/german_b1_web/live/tones_live_test.exs
git commit -m "feat(tones): add sound drill, minimal pairs and backchaining page"
```

---

### Task 10: Mission context for Coach and Dialoge

**Files:**
- Modify: `lib/german_b1/coach.ex` (`mission_context/1`, `reply_for/2`)
- Modify: `lib/german_b1_web/live/coach_live.ex` (+ template titles if needed)
- Modify: `lib/german_b1_web/live/dialogue_live.ex`, `dialogue_live.html.heex` (scenario query filter)
- Test: `test/german_b1/coach_test.exs`, `test/german_b1_web/live/coach_live_test.exs`, `test/german_b1_web/live/dialogue_live_test.exs`

**Interfaces:**
- Produces `Coach.mission_context(mission) :: map` where `mission` is `%Mission{}` or map with `id, title, situation, scenario, coach_prompt`; returns `%{id: "mission-#{id}", title: title, subtitle: situation, goal: situation, starter: starter, system_prompt: prompt, mission_id: id}`. `system_prompt` = trimmed `coach_prompt` when present; else if scenario valid: scenario `system_prompt` + `" Current situation: #{title} — #{situation}."`; else generic B1 German roleplay prompt for the situation ending with same `Korrektur:` line instruction (and "Do not switch to English unless asked"). `starter` = scenario `starter` when scenario valid, else `"Guten Tag! Was kann ich für Sie tun?"`.
- Produces `Coach.reply_for(context, messages)` accepting a context map (`scenario` map from `Coach.scenarios/0` or mission context) and using `context.system_prompt`; keeps existing `Coach.reply/2` behavior unchanged (scenario id lookup, errors) and share internal request logic. Errors identical atoms/messages.
- Produces CoachLive: `mount` reads `params["mission"]`; if it parses to an integer and `Missions.get_mission(profile_id, id)` returns a mission for the current profile → start immediately with `active: Coach.mission_context(mission)` and `messages: [%{role: "assistant", content: context.starter}]` (scenario picker skipped); invalid/foreign/unknown id → normal picker (no leak of mission title/starter). `send` calls `Coach.reply_for(active, history)`; `reset` restarts same active context via `start_context/2`. Template uses active map fields unchanged; no API key still shows setup hint.
- Produces DialogueLive index: reads `params["scenario"]`; when it is one of `nachbarn/alltag/behoerde/arbeit`, shows only that scenario's dialogues with a heading/title and `"Alle Dialoge"` link to `/dialoge`; unknown/absent shows all as today.

- [ ] **Step 1: Write failing tests**

`coach_test.exs` additions:
- `mission_context/1` with `coach_prompt` returns it verbatim as `system_prompt`, id `"mission-<id>"`, starter from scenario or default.
- Without `coach_prompt` + scenario `haar` (pick `"behoerde"`) includes scenario prompt text and `title`/`situation`; without scenario uses generic prompt containing situation and `Korrektur:` instruction.
- `reply_for/2` (with key + `Req.Test.stub`) posts the context `system_prompt` as first system message (inspect request body via `Req.Test.stub` before `Req.Test.json`) and returns parsed reply; not configured → `{:error, :not_configured}`.

`coach_live_test.exs` additions:
- With key set and seeded mission: `live(conn, ~p"/coach?mission=#{mission.id}")` shows mission title/situation and scenario starter without clicking a scenario card; sending a message uses mission system prompt (`Req.Test` body contains coach_prompt); reset keeps mission context.
- With mission belonging to another profile: page shows picker, not foreign title/situation/starter.
- Unknown mission id: picker, no crash.
- Without key + mission param: setup hint still shown.

`dialogue_live_test.exs` additions:
- `/dialoge?scenario=alltag` lists alltag dialogues and a `"Alle Dialoge"` link, does not list nachbarn dialogue titles; `/dialoge?scenario=bogus` shows all 12; `/dialoge` unchanged test still passes.

- [ ] **Step 2: Run tests to verify they fail**

Run: `mix test test/german_b1/coach_test.exs test/german_b1_web/live/coach_live_test.exs test/german_b1_web/live/dialogue_live_test.exs`
Expected: FAIL.

- [ ] **Step 3: Implement context helpers, CoachLive start and Dialoge filter**

Refactor `Coach.reply/2` internals into `request(system_prompt, messages)`; `reply/2` resolves scenario + key then calls it; `reply_for/2` just resolves key + calls `request(context.system_prompt, messages)`. CoachLive selects context from mission param else scenario; template unchanged except heading if needed. DialogueLive index filters scenarios by valid param and adds "Alle Dialoge" link.

- [ ] **Step 4: Run tests to verify they pass**

Run: `mix test test/german_b1/coach_test.exs test/german_b1_web/live/coach_live_test.exs test/german_b1_web/live/dialogue_live_test.exs`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/german_b1/coach.ex lib/german_b1_web/live/coach_live.ex lib/german_b1_web/live/dialogue_live.ex lib/german_b1_web/live/dialogue_live.html.heex test/german_b1/coach_test.exs test/german_b1_web/live/coach_live_test.exs test/german_b1_web/live/dialogue_live_test.exs
git commit -m "feat(coach): add mission roleplay context and dialogue scenario filter"
```

---

### Task 11: README and final verification

**Files:**
- Modify: `README.md`
- Test: full suite + checks

**Interfaces:** none new.

- [ ] **Step 1: Update README**

Replace deck/method descriptions with the mission-first method: 60-minute four blocks, 17 seeded missions with 6-month arc, deadline mission with checklist and countdown, mission-scoped new cards + due reviews, personal image cards via upload/capture (uploads stored in `data/uploads`, served `/uploads`, 5 MB, jpeg/png/webp, backed up with `data`), Töne page (minimal pairs/backchaining/IPA cheat sheet, no scoring), Coach mission links and Dialoge scenario filter, default `new_per_day` 6, deck size 1,368 cards (156 phrases / 248 words; alltag 48/68), new routes `/missionen`, `/missionen/:id`, `/toene`, new seed files `priv/seed/missions.json`, `priv/seed/sounds.json`, new modules in project layout, updated honest limits (TTS synthetic, no pronunciation scoring, seed missions cover 4 scenarios with bar/transit top-up, images only on personal cards, LAN/no-password, plain HTTP uploads).

- [ ] **Step 2: Run the full verification**

Run:
```bash
mix format
mix test
mix format --check-formatted
mix compile --warnings-as-errors
mix assets.build
```
Expected: all tests pass, format check exits 0, compile no warnings, asset build succeeds.

- [ ] **Step 3: Commit**

```bash
git add README.md
git commit -m "docs: document mission-first method and new features"
```

---

## Self-Review Notes

- Spec coverage: method/arc (Task 3, 8), alltag top-up (Task 1), missions schema/CRUD/UI (Tasks 2, 6, 7), queue rules (Task 4), uploads/images (Task 5), Töne (Task 9), Coach/Dialoge context (Task 10), Today/capture/input tip (Task 8), README/limits (Task 11), default tempo 6 (Task 2), deadline default + 42-day rule (Task 3).
- Type consistency checked across tasks: `Missions.*`, `MissionSeed.load/0`, `Uploads.*`, `SoundDrill.*`, `InputIdeas.tip/1`, `Coach.mission_context/1`, `Coach.reply_for/2` names/signatures repeated consistently.
- Known tradeoff from spec: seed mission creation requires at least one resolvable item key, which keeps pre-seed test profiles on legacy queue behavior; real profiles created after seeding get the full arc.
