# Day-to-day speaking refocus — design

Date: 2026-12-19
Status: proposed
Supersedes the primary-plan emphasis of `2026-12-19-full-b1-curriculum-design.md`
(reuses its engine and deletes its old exam deck).

## Intent and why

The learner does **not** need a formal B1 exam. The goal is to speak comfortably in
real day-to-day situations in Germany. The two concrete bottlenecks are:

1. **Finding the words in the moment** — producing useful utterances, not just
   recognizing single words.
2. **Understanding what people say back** — listening comprehension and reacting.

The situations that matter, in the learner's own words:

1. **Nachbarn & Hund** — small talk with neighbours, especially about the dog.
2. **Alltag unterwegs** — restaurant, café and hotel.
3. **Bürgeramt & Ausländerbehörde** — appointments, documents, questions.
4. **Fintech-Team** — software-engineering vocabulary and everyday work talk.

The existing app is weighted towards formal B1 coverage (35 grammar topics,
2,000 general vocabulary items, dictation spelling and isolated word recall).
This design keeps the working Phoenix/SQLite/SM-2/TTS/ASR engine but makes
scenario-based sentence production and listening comprehension the main plan.

## Goals

- Make the four scenarios the primary curriculum and default study plan.
- Per scenario: practical sentence/chunk cards with **four** scheduled skills:
  `produce` (cue → German), `speak` (spoken production), `understand`
  (German audio → meaning) and `listen` (dictation), plus scenario vocabulary
  words.
- Guided **Dialoge** practice: short realistic conversations where partner lines
  are played as audio first, the learner answers aloud (or types without an API
  key), gets a model answer + keyword feedback, and moves through the exchange.
- Refocus Coach on the same four scenarios with short natural replies.
- **Delete the old exam-oriented deck completely**: its seed files, database
  seed cards, grammar module/route/pages, old tests and references are removed.
  Custom cards and their state/reviews are preserved; old seed cards' state and
  reviews are deleted with the old deck.

## Non-goals

- No formal exam simulation, certificate claim, grades or "B1 ready" score.
- No new AI features; DeepSeek is reused only for existing Coach and ASR.
- No pronunciation scoring/phoneme feedback or real human audio recordings
  (browser TTS remains the listening voice).
- No accounts, sync, mobile app or deployment changes.
- No DB persistence of dialogue attempts (dialogues are practice, not SRS state).
- No rewrite of the SM-2 scheduler or card state tables.

## Anti-goals

- Do not keep or hide an old-deck archive: old seed content, old seed cards,
  grammar pages and archive toggles are gone. Custom cards are never deleted.
- Do not block dialogue practice when DeepSeek is unconfigured: typed answers
  must still work; only microphone/ASR and speak cards need the key.
- Do not count "seen cards" as speaking ability; keep honest labels.
- Do not present browser TTS as authentic native conversation audio.

## Approaches considered

### A. Scenario-first speaking & listening (chosen)

Four scenario packs drive the whole plan: curated phrases with
produce/speak/understand/listen cards, scenario words, guided Dialoge,
scenario pages and refocused Coach. The old 2,000-word deck, 35 grammar topics
and 300 situation cards are deleted from seed files, database and UI.

- Why: directly trains both bottlenecks in the situations the learner actually
  faces; keeps spaced repetition for phrases and words; dialogues add listening
  first + spoken turn-taking without depending on an LLM.
- Tradeoff: new authored content (phrase packs and dialogues) and new card kind /
  Dialog UI.

### B. Coach-centric (rejected)

Make DeepSeek roleplay the main mode with scenario packs and suggested phrases.

- Why not: API/network dependent, no structured repetition of core phrases, and
  weaker/noisy listening comprehension for a learner who needs reliable practice.

### C. Content rebalance only (rejected)

Retag/prune cards around the four scenarios and keep the existing flashcard flow.

- Why not: fast, but speaking remains isolated recall rather than hearing a
  reply and producing a response in sequence.

## Scenario content model

Static seed files: `priv/seed/scenarios/<slug>.json` for
`nachbarn`, `alltag`, `behoerde`, `arbeit`.

Each file contains:

```json
{
  "id": "nachbarn",
  "title": "Nachbarn & Hund",
  "subtitle": "Small Talk im Haus und auf der Straße",
  "description": "kurze Beschreibung",
  "words": [
    {
      "id": "w-nachbarn-01",
      "type": "noun",
      "term": "die Nachbarschaft",
      "prompt": "the neighborhood",
      "example": "Die Nachbarschaft ist sehr freundlich.",
      "explanation": "die Nachbarschaft, -en"
    }
  ],
  "phrases": [
    {
      "id": "p-nachbarn-01",
      "prompt": "Ask your neighbour how their weekend was. (informal)",
      "english": "How was your weekend?",
      "answer": "Wie war dein Wochenende?",
      "explanation": "informell: dein; formell: Wie war Ihr Wochenende?"
    }
  ],
  "dialogues": [
    {
      "id": "d-nachbarn-01",
      "title": "Im Treppenhaus",
      "goal": "Begrüße die Nachbarin, sprich über das Wetter und deinen Hund.",
      "turns": [
        {"role": "partner", "de": "Hallo! Wie geht's dir und dem kleinen Hund?", "en": "Hi! How are you and the little dog?"},
        {"role": "you", "cue": "Say hello and that you and the dog are fine.", "de": "Hallo! Uns geht es gut, danke. Er war heute schon im Park.", "en": "Hi! We're fine, thanks. He was already in the park today."},
        {"role": "partner", "de": "Oh schön! Wie heißt er noch mal?", "en": "Oh nice! What's his name again?"},
        {"role": "you", "de": "Er heißt Max. Er ist sehr freundlich.", "en": "His name is Max. He is very friendly."}
      ]
    }
  ]
}
```

Content targets (v1):

- **Per scenario:** 36 phrases (full utterances/chunks, natural German, register
  noted where relevant), 60 vocabulary words (`words`, same vocab schema:
  `id`, `type`, `term`, `prompt`, `example`, `explanation`, optional
  `example_form`), and 3 dialogues × 8 turns (4 partner + 4 learner turns).
- **Totals:** 144 phrases, 240 words, 12 dialogues (48 partner turns + 48
  learner turns). Word ids use `w-<slug>-NN`; phrase ids `p-<slug>-NN`; dialogue
  ids `d-<slug>-NN`; all item ids, terms and prompts are globally unique.
- Every word is owned by exactly one scenario file; there is no cross-scenario
  reference table or shared vocab pool.
- Learner (`you`) dialogue turns have separate fields: `cue` (short English
  situational prompt shown before answering, e.g. "Begrüße die Nachbarin und sag,
  dass es dir und dem Hund gut geht.") and `en` (translation of the model German
  answer, shown only after checking/revealing). Partner turns have `de`/`en` only;
  learner turns must have non-empty `cue`, `de` and `en`.
- Phrase items expand to 4 cards each (id `<item-id>-<kind>` for kinds
  `produce`, `speak`, `understand`, `listen`, shared `item_key` = item id):
  - `produce`: prompt = English cue, answer = German utterance, example = same
    German utterance, explanation = note; track `wortschatz`.
  - `speak`: same prompt/answer/example/explanation as `produce`.
  - `understand`: prompt = `"Höre zu und verstehe: Was bedeutet das?"`,
    answer = English meaning (use an `english` field if prompt is a situational
    cue rather than a translation), example = German utterance (the TTS audio),
    explanation = note.
  - `listen`: prompt = `"Höre und schreibe den Satz."`, answer = German
    utterance, example = same German utterance, explanation = note.
- `phrases` entries therefore carry a short English `english` gloss in addition
  to `prompt` (situational cue) so `produce`/`speak` use the situational prompt
  and `understand` uses the English gloss as its answer. Example entry has
  `prompt`, `english`, `answer`, `explanation`.
- Each scenario word item expands to 3 cards (`produce`/`speak`/`listen`,
  `item_type: "vocab"`); each phrase expands to the 4 cards above
  (`item_type: "phrase"`).

## Card and settings data model

Migration (SQLite, existing tables preserved):

- `cards` add nullable `scenario` string with index and nullable `item_type`
  string (`"phrase" | "vocab"`; `nil` for custom cards); drop `cards.grammar_topic`
  and its index. Seed loader assigns:
  - phrase cards -> `scenario` one of `nachbarn|alltag|behoerde|arbeit`,
    `item_type: "phrase"`;
  - word cards -> same `scenario`, `item_type: "vocab"`;
  - custom cards -> `scenario: nil`, `item_type: nil` (always included in the
    default, unfiltered study queue).
- `settings` unchanged (no archive flag). `cards.kind` enum adds `understand`.
- Old deck removal: delete `priv/seed/week_*.json`, `priv/seed/vocab/`,
  `priv/seed/grammar_topics.json`, `priv/seed/grammar_cards.json`, delete
  `lib/german_b1/grammar.ex`, grammar LiveView/templates/routes, `Study.grammar_progress`,
  grammar dashboard fields/filters and their tests. `Study.replace_seed(cards)`
  imports the new deck and deletes all existing `source: :seed` cards whose
  `external_id` is not in the new deck (deleting their `card_states`/`reviews`
  explicitly); `source: :user` cards and their states/reviews are untouched.
  `GermanB1.Seed.seed!/0` = load/validate cards + `Study.replace_seed/1`;
  `Release.seed!/0` and `priv/repo/seeds.exs` call it.
- Card ordering for scenario content: scenario order is fixed
  `nachbarn=1, alltag=2, behoerde=3, arbeit=4`; every card of a scenario
  (phrases and words alike) gets `week` = that 1..4 index. Loader emits each
  scenario's phrase cards in phrase order, then word cards in `words` order;
  positions follow loader order. The card schema keeps `week` required 1..12
  (no nullable week); scenario UI labels show the scenario title, not "Modul 1–4".
- Seed loader `GermanB1.Seed` loads `priv/seed/scenarios/*.json`, validates them
  and derives cards before `validate_cards!`. Validation additions:
  exactly the 4 scenario ids in fixed order; global uniqueness of ids, terms and
  prompts across scenario words/phrases; per scenario exactly 36 valid phrase
  items, 60 valid word items (word rules: allowed types, noun article, example
  contains target/`example_form` as words), 3 dialogues; dialogue ids unique;
  each dialogue 8 turns alternating roles starting `partner`/ending `you`;
  partner turns non-empty `de`/`en`; learner turns non-empty `cue`/`de`/`en`;
  phrase-derived groups exactly 4 kinds with matching produce/speak,
  `understand.answer == english`, `understand.example == produce.answer`; word
  groups exactly 3 kinds. `load_cards/0` returns only scenario cards
  (1,296 total: 576 phrase + 720 word cards).

## Study queue and pacing

- Default queue includes:
  - due/new cards whose `scenario` is one of the four scenarios, plus
    `source == :user` custom cards;
  - `speak` cards still dormant when `Speech.configured?/0` is false; everything
    else unchanged.
- Seed deck: 144 phrase items × 4 = 576 cards + 240 word items × 3 = 720 cards
  = **1,296 seed cards** (384 items) and nothing else.
  At default `new_per_day` 10, all cards are introduced in ~130 days; the
  setting remains 0–50 and due reviews stay uncapped. Default stays 10.
- Filtered sessions (`/hoeren`, `/sprechen`, `/lernen?scenario=slug`) use the
  same availability rules and add scenario filter.
- `Study.build_queue/2` options gain `scenario: slug` and `item_type: "phrase" |
  "vocab"`. A scenario-filtered session (`scenario: slug`) contains **only**
  cards of that scenario — custom cards (`scenario: nil`) are excluded from that
  filter while remaining included in the default unfiltered queue. "Sätze üben"
  = `scenario: slug, item_type: "phrase"`; "Wortschatz üben" = `scenario: slug,
  item_type: "vocab"`. Queue filtering follows `scenario`/`item_type` for
  new/due cards. Dashboard plan counts are scenario cards only; custom cards
  stay separate. There is no archive section or toggle.
- Scenario item-level progress:
  - `item_type: "vocab"` items keep the existing rule: item seen/mature is
    derived from the `produce` card (`state != new` / interval >= 21).
  - `item_type: "phrase"` items: **seen** when at least one of its skill cards is
    non-new; **mature** when every currently active skill card (dormant `speak`
    excluded when ASR is unconfigured) is non-new with interval >= 21. Scenario
    progress also shows per-skill seen/mature coverage for the four kinds so
    partially practised phrases are visible.

## Scenarios and phrase browsing

- `/szenarien` lists the four scenarios with description, progress (phrases and
  words seen / totals), and links.
- `/szenarien/:slug` shows:
  - situation overview + goal/typical moments;
  - buttons: **Ganze Szene üben** (`/lernen?scenario=slug`), **Dialoge**,
    **Sätze üben**, **Wortschatz üben**;
  - phrase list (German, English, note) with per-card state/search;
  - dialog list with titles/goals and links to `/dialoge/:id`;
  - scenario vocabulary word list.
- `/karten` filters add `scenario` (all or one of the four scenarios) and
  `item_type` (`all`, `phrase`, `vocab`); search remains
  prompt/answer/example/explanation.

## Guided Dialoge

- Routes `/dialoge` (list grouped by scenario) and `/dialoge/:id`.
- State is in the LiveView process; nothing persisted.
- Screen shows scenario, dialogue title, goal, turn progress, and chat-like
  transcript. Partner turns are **audio-first**:
  - on entering a partner turn, browser TTS plays the German line
    (best-effort autoplay; with a clear "Nochmal" replay button and a slow
    replay option `rate 0.7`);
  - German text is hidden until "Text anzeigen"; English translation behind
    "Übersetzung".
- Learner turns show the English situational cue (`cue`, not `en`) before
  answering, plus:
  - microphone record button when `Speech.configured?/0` (reusing `VoiceInput`
    and `/api/transcribe`), transcript in editable textarea; and a normal text
    textarea so typed answers work without a key;
  - **Prüfen** compares transcript/typed text with expected German using
    `AnswerCheck.speak_hint/2`; shows matched/missing content words, model
    German answer and its English translation (`en`, shown only now). Passing (all content words matched) or
    clicking **Weiter** advances; "Antwort zeigen" reveals the model answer and
    lets the learner continue.
  - Dialogues never create reviews or card states; key phrases are already in
    the phrase deck (same German utterance can be referenced; optional
    `phrase_id` in dialogue turns not required for v1).
- Completion state: "Dialog beendet" with restart and back links.
- Without DeepSeek key: dialogue fully usable with typed input; mic button
  explains setup (or is hidden with a short note) without blocking.
- Without `speechSynthesis`: partner lines are revealed as text automatically
  (same fallback principle as listen cards).

## Coach refocus

- `GermanB1.Coach.scenarios/0` replaced with four day-to-day scenarios matching
  the packs:
  1. `nachbarn` — small talk with neighbour about weekend/weather/dog.
  2. `alltag` — café/restaurant/hotel situation.
  3. `behoerde` — Bürgeramt/Ausländerbehörde appointment.
  4. `arbeit` — fintech stand-up/team small talk.
- System prompt updated to practical day-to-day B1: short natural replies
  (2–3 sentences), ask one simple follow-up question, correct gently in
  `Korrektur:`, no exam-style tasks.
- Existing Coach UI/logic, last-12 context, optional key and error handling
  unchanged; starter messages/goals reflect the four scenarios.

## Dashboard, progress and navigation

- Navigation becomes: **Heute**, **Lernen**, **Dialoge**, **Szenarien**,
  **Hören**, **Sprechen**, **Karten**, **Fortschritt**, **Coach**; Grammatik
  route/pages/code are removed entirely. Sidebar tagline becomes
  "Deutsch für jeden Tag".
- **Heute**: scenario cards with progress and links to scenario/dialogues;
  daily queue counts/CTA; scenario phrase/word summary; settings unchanged
  (only new cards per day); forecast/streak remain.
- **Fortschritt**: metrics are scenario cards/items seen and mature (per
  scenario + totals), skill breakdown (Sprechen/Hören/Verstehen), custom cards
  separate; old vocab/grammar/track/module panels removed. Honest label
  "Plan-Fortschritt".
- Keep Hören/Sprechen filtered sessions working over `listen`/`speak` cards;
  `/sprechen` mic setup hint remains.

## Understand cards UI

- New `understand` card kind rendered in `StudyLive`:
  - front: prompt "Höre zu und verstehe: Was bedeutet das?", hook
    `AutoplaySpeech` playing `example` (German audio), "Abspielen" button,
    "Antwort zeigen". No text of the German sentence before reveal; no typing.
  - back: English answer, German `example` text, explanation, replay buttons
    ("Nochmal hören", slow optional), normal rating grid 1–4.
  - if no `speechSynthesis`: reveal German text automatically via the same
    no-TTS fallback (push reveal) so the card never dead-ends.
- `kind_badge` label "Verstehen"; CSS badge class.
- `StudyLive` `check_listen`/`check_speak` unchanged; `understand` uses existing
  reveal/rate flow.

## Seed content authoring

- Four scenario JSON files with the exact structure above; author in simple,
  natural spoken German (du/Sie register shown), avoiding exam bureaucracy
  jargon except where the Bürgeramt context needs it.
- 60 words per scenario authored inline (`words`, same quality rules as the
  former vocab deck: nouns with article/plural, verbs with principal forms,
  natural examples containing the target form). No old deck files survive to
  reference.
- Dialogues short, realistic, each partner turn has a natural follow-up to
  train understanding; avoid overly long turns. 3 dialogues per scenario.
- The old deck files (`week_*.json`, `vocab/`, `grammar_*.json`) are deleted;
  old seed cards are deleted from existing databases on the first
  `Seed.seed!`/`replace_seed`; custom cards and their history stay.

## Testing and verification

- Seed/content tests: validate 4 scenario files, 36 phrases + 60 words +
  3 dialogues × 8 turns each; expand to 1,296 cards (576 phrase + 720 word);
  validation failures for malformed phrases/words/dialogues/invalid turns;
  old `week_*`/`vocab/`/`grammar_*` seed files and grammar/vocab content tests
  are gone; `Seed.load_cards/0` contains exactly 1,296 cards; `replace_seed`
  deletes stale seed cards/states/reviews while preserving custom cards and
  their history.
- Study tests: default queue includes scenario seed cards + custom cards only;
  no archive/general cards exist; `scenario:`/`item_type:` filters; speak
  dormancy still holds; dashboard scenario metrics; kind `understand`
  persistence/review; `list_cards` scenario/item-type filters; existing tests
  adapted.
- LiveView tests: `/szenarien`, `/szenarien/:slug`, `/dialoge`, `/dialoge/:id`
  flow with mocked ASR/transcript, typed fallback without key, audio-first
  text hidden/Text anzeigen, matched/missing/model answer, no review rows
  created; understand card audio/reveal/rate flow; nav includes Szenarien/Dialoge
  and no Grammatik; Coach four scenarios.
- Checks: `mix format --check-formatted`, `mix compile --warnings-as-errors`,
  `mix test`, `mix assets.build`; migrate a copy of the existing DB, seed (old
  seed cards/states/reviews deleted, custom cards and their history preserved),
  rerun idempotently, and
  smoke routes `/`, `/szenarien`, `/szenarien/nachbarn`, `/dialoge`,
  `/dialoge/<id>`, `/lernen`, `/hoeren`, `/sprechen`, `/karten`, `/fortschritt`,
  `/coach`; verify old seed cards/states/reviews are removed, custom cards remain,
  and `/grammatik` returns 404.

## Honest limits

- Browser TTS is synthetic and not real human dialogue audio; voice quality
  depends on OS/browser. Slow replay helps but does not replace listening to
  real speakers.
- ASR gives a transcript only; no pronunciation scoring. Without a DeepSeek key
  Dialoge work typed and speak cards are dormant.
- 384 scenario items / 1,296 cards are a practical core, not exhaustive
  coverage; custom cards remain available.
- The old exam deck is permanently deleted, not archived; only scenario content
  and custom cards remain.

## Calls made (check these)

- Primary plan = four scenarios; 36 phrase items + 60 words per scenario;
  3 dialogues × 8 turns per scenario; phrase items produce 4 card kinds (adds
  `understand`), word items produce 3.
- Old deck deleted completely: seed files, DB seed cards/states/reviews,
  grammar module/routes/pages/filters/tests, archive flag; custom cards and their
  history preserved via `Study.replace_seed/1`.
- Scenario cards use `week` = fixed scenario order 1..4 (phrases then words
  within each); custom cards excluded from scenario-filtered sessions but
  included by default.
- Dialogue practice is unpersisted LiveView state, audio-first partner turns,
  mic when key configured + typed fallback always; no review rows.
- Coach scenario list replaced with the four matching scenarios.
- New `cards.scenario` and `cards.item_type` fields; `grammar_topic` dropped.
- Dialogue learner turns have `cue` (shown before) separate from `en` (model
  translation shown after check/reveal); phrase item progress: seen = any skill
  card seen, mature = all active skill cards mature.

## Left to the builder

- Exact 144 phrases, 240 words, 12 dialogue scripts and Coach starter texts
  wording within the rules above.
- Exact CSS/layout of scenario pages, dialogue transcript and understand card.
- Validation message details, migration implementation, test fixture shapes.
