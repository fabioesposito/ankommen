defmodule GermanB1.StudyDashboardTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Grammar, Repo, Study}
  alias GermanB1.Study.{Card, CardState, Review, Setting}

  @now ~U[2026-12-19 10:00:00Z]

  setup do
    previous = System.get_env("DEEPSEEK_API_KEY")

    on_exit(fn ->
      if previous,
        do: System.put_env("DEEPSEEK_API_KEY", previous),
        else: System.delete_env("DEEPSEEK_API_KEY")
    end)

    :ok
  end

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  defp card_by_external(id), do: Repo.get_by!(Card, external_id: id)

  defp set_state(external_id, attrs) do
    card = card_by_external(external_id)
    state = Repo.get_by!(CardState, card_id: card.id)
    Repo.update!(Ecto.Changeset.change(state, attrs))
  end

  defp insert_review(card_id, reviewed_at, prev_state \\ :review, new_state \\ :review) do
    Repo.insert!(%Review{
      card_id: card_id,
      rating: 3,
      prev_state: prev_state,
      new_state: new_state,
      reviewed_at: reviewed_at,
      interval_after: 0
    })
  end

  test "fresh database returns elapsed day defaults without target fields" do
    Study.get_settings(~D[2026-12-19])
    dashboard = Study.dashboard(@now)

    assert dashboard.settings.new_per_day == 10
    assert dashboard.day == 1
    assert dashboard.seed_seen == 0
    assert dashboard.seed_total == 0
    assert dashboard.seed_mature == 0
    assert dashboard.custom_seen == 0
    assert dashboard.custom_total == 0
    assert dashboard.new_left == 0
    assert dashboard.due_reviews == 0
    assert dashboard.streak == 0

    assert Enum.map(dashboard.tracks, &{&1.track, &1.unit, &1.seen, &1.total}) == [
             {:wortschatz, :items, 0, 0},
             {:arbeit, :cards, 0, 0},
             {:alltag, :cards, 0, 0},
             {:behoerde, :cards, 0, 0},
             {:sprache, :cards, 0, 0}
           ]

    assert Enum.map(dashboard.weeks, &{&1.week, &1.seen, &1.total}) ==
             for(week <- 1..12, do: {week, 0, 0})

    assert hd(dashboard.weeks).title == "Ankommen & Grundlagen"
    assert dashboard.vocab.items_seen == 0
    assert dashboard.vocab.items_total == 0
    assert dashboard.vocab.items_mature == 0

    assert Enum.map(dashboard.vocab.skills, &{&1.kind, &1.label}) == [
             {:listen, "Hören"},
             {:speak, "Sprechen"}
           ]

    assert dashboard.grammar.topics_started == 0
    assert dashboard.grammar.topics_total == 35
    assert dashboard.grammar.exercises_total == 0
    assert length(dashboard.forecast) == 7
    assert length(dashboard.activity) == 14
    refute Map.has_key?(dashboard, :target_passed)
    refute Map.has_key?(dashboard, :days_remaining)
    refute Map.has_key?(dashboard, :current_week)
  end

  test "settings accept 0..50 and reject out-of-range or blank values" do
    Study.get_settings(~D[2026-12-19])

    assert {:ok, %Setting{new_per_day: 50}} = Study.update_settings(%{"new_per_day" => "50"})
    assert {:ok, %Setting{new_per_day: 0}} = Study.update_settings(%{"new_per_day" => "0"})
    assert {:error, changeset} = Study.update_settings(%{"new_per_day" => "51"})
    assert {"must be less than or equal to %{number}", _} = changeset.errors[:new_per_day]
    assert {:error, _} = Study.update_settings(%{"new_per_day" => "-1"})
    assert {:error, _} = Study.update_settings(%{"new_per_day" => ""})
    assert Repo.get!(Setting, 1).new_per_day == 0
  end

  test "elapsed day is unbounded" do
    Repo.insert!(%Setting{
      id: 1,
      new_per_day: 10,
      start_date: Date.add(DateTime.to_date(@now), -120)
    })

    assert Study.dashboard(@now).day == 121
  end

  test "computes dynamic seed, vocab, grammar, track and module metrics with custom cards separate" do
    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    Study.get_settings(~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        seed_card("v0001-produce", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "produce"
        }),
        seed_card("v0001-listen", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "listen"
        }),
        seed_card("v0001-speak", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "speak"
        }),
        seed_card("v0002-produce", %{
          "week" => 2,
          "track" => "wortschatz",
          "item_key" => "v0002"
        }),
        seed_card("v0002-listen", %{
          "week" => 2,
          "track" => "wortschatz",
          "item_key" => "v0002",
          "kind" => "listen"
        }),
        seed_card("v0002-speak", %{
          "week" => 2,
          "track" => "wortschatz",
          "item_key" => "v0002",
          "kind" => "speak"
        }),
        seed_card("g-perfekt-01", %{
          "week" => 2,
          "track" => "sprache",
          "grammar_topic" => "perfekt"
        }),
        seed_card("g-perfekt-02", %{
          "week" => 2,
          "track" => "sprache",
          "grammar_topic" => "perfekt"
        }),
        seed_card("w01-arbeit-01", %{"track" => "arbeit"})
      ])

    {:ok, _custom} =
      Study.create_card(%{"prompt" => "Eigene Karte", "answer" => "own", "track" => "alltag"})

    set_state("v0001-produce",
      state: :review,
      interval_days: 25,
      due_at: DateTime.add(@now, 30 * 86_400, :second)
    )

    set_state("v0001-listen",
      state: :learning,
      step: 0,
      due_at: DateTime.add(@now, -3600, :second)
    )

    set_state("v0001-speak",
      state: :review,
      interval_days: 3,
      due_at: DateTime.add(@now, 86_400, :second)
    )

    set_state("g-perfekt-01", state: :learning, due_at: DateTime.add(@now, 600, :second))

    set_state("w01-arbeit-01",
      state: :review,
      interval_days: 30,
      due_at: DateTime.add(@now, 5 * 86_400, :second)
    )

    custom = Repo.get_by!(Card, source: :user)

    Repo.update!(
      Ecto.Changeset.change(Repo.get_by!(CardState, card_id: custom.id), state: :review)
    )

    dashboard = Study.dashboard(@now)

    assert dashboard.day == 1
    assert dashboard.seed_total == 9
    assert dashboard.seed_seen == 5
    assert dashboard.seed_mature == 2
    assert dashboard.custom_total == 1
    assert dashboard.custom_seen == 1
    assert dashboard.learning_due == 1
    assert dashboard.review_due == 0
    assert dashboard.due_reviews == 1
    assert dashboard.new_left == 4

    assert Enum.map(dashboard.tracks, &{&1.track, &1.unit, &1.seen, &1.total}) == [
             {:wortschatz, :items, 1, 2},
             {:arbeit, :cards, 1, 1},
             {:alltag, :cards, 0, 0},
             {:behoerde, :cards, 0, 0},
             {:sprache, :cards, 1, 2}
           ]

    assert %{seen: 4, total: 4} = Enum.find(dashboard.weeks, &(&1.week == 1))
    assert %{seen: 1, total: 5} = Enum.find(dashboard.weeks, &(&1.week == 2))

    assert dashboard.vocab.items_seen == 1
    assert dashboard.vocab.items_total == 2
    assert dashboard.vocab.items_mature == 1

    assert [listen, speak] = dashboard.vocab.skills
    assert {listen.kind, listen.seen, listen.mature, listen.total} == {:listen, 1, 0, 2}
    assert {speak.kind, speak.seen, speak.mature, speak.total} == {:speak, 1, 0, 2}

    assert dashboard.grammar == %{
             topics_started: 1,
             topics_total: length(Grammar.topics()),
             exercises_seen: 1,
             exercises_total: 2,
             exercises_mature: 0
           }

    assert hd(dashboard.forecast).date == DateTime.to_date(@now)
    assert hd(dashboard.forecast).count == 2
  end

  test "speak cards are dormant in every dashboard metric when unconfigured and return when configured" do
    Study.get_settings(~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        seed_card("v0001-produce", %{"track" => "wortschatz", "item_key" => "v0001"}),
        seed_card("v0001-listen", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "listen"
        }),
        seed_card("v0001-speak", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "speak"
        })
      ])

    {:ok, _} = Study.update_settings(%{"new_per_day" => "2"})

    dashboard = Study.dashboard(@now)
    dormant_speak = Enum.find(dashboard.vocab.skills, &(&1.kind == :speak))

    assert dashboard.seed_total == 2
    assert dashboard.new_left == 2
    assert dormant_speak.total == 0
    assert dashboard.due_reviews == 0

    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    configured = Study.dashboard(@now)
    speak = Enum.find(configured.vocab.skills, &(&1.kind == :speak))

    assert configured.seed_total == 3
    assert speak.total == 1

    speak_card = card_by_external("v0001-speak")

    set_state("v0001-speak",
      state: :review,
      interval_days: 5,
      due_at: DateTime.add(@now, -60, :second)
    )

    assert Study.dashboard(@now).due_reviews == 1
    insert_review(speak_card.id, @now, :new, :review)

    System.delete_env("DEEPSEEK_API_KEY")
    dormant = Study.dashboard(@now)

    assert dormant.seed_total == 2
    assert dormant.due_reviews == 0
    assert dormant.new_introduced_today == 0
    assert hd(dormant.forecast).count == 0
    assert dormant.seed_mature == 0

    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    restored = Study.dashboard(@now)

    assert restored.seed_total == 3
    assert restored.due_reviews == 1
    assert hd(restored.forecast).count == 1
  end

  test "caps new_left by active unseen cards and tracks streak/activity" do
    Study.get_settings(~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "One"}),
        seed_card("w01-arbeit-02", %{"prompt" => "Two"}),
        seed_card("w01-arbeit-03", %{"prompt" => "Three"})
      ])

    {:ok, _} = Study.update_settings(%{"new_per_day" => "2"})
    card = card_by_external("w01-arbeit-01")

    insert_review(card.id, DateTime.add(@now, -86_400, :second))
    insert_review(card.id, @now)

    dashboard = Study.dashboard(@now)

    assert dashboard.new_left == 2
    assert dashboard.streak == 2
    assert List.last(dashboard.activity).count == 1

    assert Enum.find(dashboard.activity, &(&1.date == Date.add(DateTime.to_date(@now), -1))).count ==
             1
  end
end
