# Profiles for LAN / self-hosted use

Short design doc, 2026-12-19. Feature-sized change to B1 Kompass.

## Intent

Let more than one person (e.g. two partners) use one self-hosted/LAN instance
without a password:

- **Pick once per browser, remembered:** choosing a profile in a browser stores
  the profile id in the signed session cookie (1-year lifetime). Later visits
  open straight into that profile; the sidebar links to `/profil` to switch.
- **No password:** anyone who can reach the app on the LAN can pick any
  profile, create one, or rename one. Acceptable at home; documented.
- **Every profile has its own progress:** settings (`new_per_day`,
  `start_date`), card states (SM-2 schedule), review history, streak/activity,
  queue, and custom cards are per profile. The 1,296-card seed deck is shared.
- The app becomes reachable on the LAN (Docker Compose binds all interfaces by
  default instead of `127.0.0.1`).

## Goals

- `profiles` table + `GermanB1.Profiles` context: list, get, create (validates
  a 1–40 char trimmed name), rename. New profile starts fresh: default
  `new_per_day: 10`, `start_date` today, a `new` card state for every existing
  seed card, no reviews, no custom cards.
- Scope `settings`, `card_states`, `reviews`, and custom `cards` by
  `profile_id`; one card state per `(profile_id, card_id)`. Seed cards stay
  global (`cards.profile_id` is nil for `source == :seed`).
- Migration backfills an existing single-user database: if any settings,
  card states, reviews, or custom cards exist, create a profile named
  `Mein Profil` and assign all existing rows to it. A fresh empty database gets
  no profile (the picker asks the first user to create one).
- `/profil` page: list existing profiles with a "learn as this profile" action,
  inline rename form per profile, and a "create profile" form. Copy in German.
- Session/auth: `POST /profil` (create) and `POST /profil/select` set
  `session["profile_id"]` and redirect to `/`; `POST /profil/:id/rename`
  updates the name and returns to `/profil`. All LiveView routes live under
  `live_session` with an `on_mount` hook that loads the profile from the
  session or redirects to `/profil`.
- Sidebar shows the current profile name linking to `/profil` (`Profil` /
  name / `wechseln`).
- Thread `profile_id` through every `GermanB1.Study` function that reads or
  writes progress, settings, reviews, or custom cards; seed import/replace
  stays global and creates state rows for every existing profile.
- LAN config: Compose binds `${HOST_IP:-0.0.0.0}:${HOST_PORT:-4000}:4000`;
  prod no longer forces SSL redirect (plain HTTP on a LAN IP); LiveView
  `check_origin: false` for arbitrary LAN hostnames/IPs; README and
  `.env.example` updated including the microphone/HTTPS caveat and the
  no-password trust boundary.

## Non-goals

- No passwords, PINs, per-profile logins, or profile deletion.
- No avatars/profile pictures or per-profile AI keys/settings beyond
  `new_per_day` and `start_date`.
- No cloud sync, no multi-tenancy isolation beyond separate progress.
- No changes to Coach/Dialoge content or DeepSeek integration.

## Approaches

Chosen: **scope rows in the existing SQLite database with `profile_id`**.
One database keeps the shared seed deck single-copy, reuses all existing
queries/views with a profile parameter, keeps backup a single file, and lets
seed import update every profile's state rows in one transaction.

Dropped: **one SQLite file per profile** — duplicates 1,296 seed cards per
profile, needs file routing on every request, complicates seeding and backup,
and gives no benefit for a two-person home instance.

## Calls made

- **Schemas:** new `GermanB1.Profiles.Profile` (`profiles`: `name` not null,
  timestamps). `Setting`, `CardState`, `Review`, `Card` gain
  `belongs_to :profile`; `Setting`/`CardState`/`Review` changesets cast and
  require `profile_id` (required once all callers pass it). SQLite can't add
  `NOT NULL` columns to populated tables, so columns are added nullable and
  backfilled; app changesets enforce presence.
- **Indexes:** unique `settings(profile_id)`; drop unique
  `card_states(card_id)` index, add unique `card_states(profile_id, card_id)`
  and index `(profile_id, state, due_at)`; index `reviews(profile_id,
  reviewed_at)`, `cards(profile_id)`.
- **Migration:** `20261219000005_add_profiles.exs` adds tables/columns/
  indexes, then in `up` (with `flush()`) checks for existing data and, if
  present, inserts `Mein Profil`, updates `settings`, `card_states`, `reviews`
  and custom `cards` (`source = 'user'`) to its id, and inserts a `new` state
  for every seed card missing one. Timestamps used in raw SQL are ISO8601 UTC
  strings matching `ecto_sqlite3` storage (`DateTime.to_iso8601/1`).
- **Profiles context:** `list_profiles/0` ordered by id; `get_profile/1`
  accepts integer or integer string (returns nil otherwise);
  `create_profile/1` transactionally inserts profile + default `Setting` +
  `new` `CardState` rows for all `source == :seed` cards;
  `update_profile/2` renames.
- **Study signatures (profile id first):**
  - `get_settings(profile_id, today \\ Date.utc_today())`
  - `update_settings(profile_id, attrs)`
  - `create_card(profile_id, attrs)`
  - `list_cards(profile_id, filters \\ %{})`
  - `build_queue(profile_id, now \\ DateTime.utc_now(), opts \\ [])`
  - `review_card(profile_id, card_id, rating, now \\ DateTime.utc_now())`
  - `dashboard(profile_id, now \\ DateTime.utc_now())`
  - `scenario_progress(profile_id)`
  - `scenario_item_states(profile_id, slug)`
  - `import_seed(cards)` / `replace_seed(cards)` unchanged arity; they insert
    state rows for every profile currently in `profiles`, and no longer create
    settings as a side effect.
- **Queries:** joins to `card_states` use explicit
  `on: s.card_id == c.id and s.profile_id == ^profile_id` (no `assoc` join,
  which would match every profile's state row); preload using the joined
  binding (`preload: [state: s]`). Card queries restrict custom cards to
  `c.profile_id == ^profile_id` and include seed cards
  (`c.source == :seed` / `scenario in @active_scenarios`). Reviews filter by
  `r.profile_id == ^profile_id`. `Review` rows record `profile_id`.
- **Web:** session cookie gets `max_age: 31_536_000` (1 year) in endpoint
  `@session_options`. `GermanB1Web.ProfileAuth.on_mount(:require_profile, ...)`
  reads `session["profile_id"]`, assigns `:current_profile`, or halts with
  flash `Bitte wähle ein Profil.` and redirects to `/profil`. Router wraps
  existing `live` routes in `live_session :app, on_mount: [...]`; `/profil`
  routes are controller routes in the browser pipeline. Controller renders
  `GermanB1Web.ProfileHTML` templates with a CSRF hidden input
  (`get_csrf_token/0`) on each form. Layout accepts
  `attr :current_profile, :map, default: nil` and passes it from all seven
  LiveView templates.
- **LAN:** `compose.yml` port `"${HOST_IP:-0.0.0.0}:${HOST_PORT:-4000}:4000"`;
  remove `force_ssl` from `config/prod.exs` (it redirects non-localhost hosts
  to https); set `check_origin: false` in `config/runtime.exs` prod endpoint
  config. `.env.example` documents `HOST_IP`, `HOST_PORT`,
  `SECRET_KEY_BASE`. README documents profiles, LAN binding, no-password
  access, and that microphone features still need HTTPS (localhost or TLS
  proxy) in browsers.
- **Tests:** `test/support/fixtures.ex` with `profile_fixture/1`; ConnCase
  setup creates a profile and builds `conn` with
  `init_test_session(%{"profile_id" => profile.id})`, returning
  `%{conn: conn, profile: profile}`. DataCase tests create profiles per test
  as needed. Profile controller tests cover list/create/select/rename, CSRF,
  cookie/session set, validation errors; ProfileAuth tests cover missing/stale
  session redirect and sidebar profile name; Study tests cover two-profile
  isolation of settings, queue, reviews, custom cards, card listing, scenario
  progress, and seed import creating states for all profiles; schemas test
  checks profile columns/tables; migration backfill checked manually on a copy
  of the dev database and on an empty database.

## Risks / limits

- No password: anyone on the LAN can open, create, or rename any profile and
  see its progress. Home-LAN trust only; do not expose to the internet.
- Existing progress is assigned to a single `Mein Profil`; rename it on
  `/profil`.
- Microphone features remain unavailable over plain HTTP on LAN IPs (browser
  secure-context requirement); typed Dialoge, Coach text, TTS, and all
  learning features work.
- `PROFILE` deletion is not implemented; SQLite `ON DELETE CASCADE` prepares
  for it.
