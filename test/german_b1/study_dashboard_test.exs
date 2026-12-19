defmodule GermanB1.StudyDashboardTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Repo, Seed, Study}
  import GermanB1.Fixtures

  alias GermanB1.Study.{Card, CardState, Review, Setting}

  @now ~U[2026-12-19 10:00:00Z]

  setup do
    previous = System.get_env("DEEPSEEK_API_KEY")

    on_exit(fn ->
      if previous,
        do: System.put_env("DEEPSEEK_API_KEY", previous),
        else: System.delete_env("DEEPSEEK_API_KEY")
    end)

    {:ok, profile: profile_fixture()}
  end

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "wortschatz",
        "kind" => "produce",
        "scenario" => "nachbarn",
        "item_type" => "phrase",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  defp phrase_cards(slug, week, id) do
    Seed.expand_phrase_item(
      %{
        "id" => id,
        "prompt" => "Cue #{id}",
        "english" => "Meaning #{id}",
        "answer" => "Antwort #{id}",
        "explanation" => "Notiz"
      },
      slug,
      week
    )
  end

  defp word_cards(slug, week, id) do
    Seed.expand_word_item(
      %{
        "id" => id,
        "type" => "noun",
        "term" => "die Sache #{id}",
        "prompt" => "the thing #{id}",
        "example" => "Die Sache #{id} ist gut.",
        "explanation" => "die Sache, -n"
      },
      slug,
      week
    )
  end

  defp card_by_external(id), do: Repo.get_by!(Card, external_id: id)

  defp set_state(profile_id, external_id, attrs) do
    card = card_by_external(external_id)
    state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile_id)
    Repo.update!(Ecto.Changeset.change(state, attrs))
  end

  test "fresh database returns scenario-first defaults without old deck fields", %{
    profile: profile
  } do
    Study.get_settings(profile.id, ~D[2026-12-19])
    dashboard = Study.dashboard(profile.id, @now)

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

    assert Enum.map(dashboard.scenarios, & &1.slug) == [:nachbarn, :alltag, :behoerde, :arbeit]
    assert hd(dashboard.scenarios).title == "Nachbarn & Hund"

    for scenario <- dashboard.scenarios do
      assert scenario.phrase_total == 0
      assert scenario.word_total == 0
      assert Enum.map(scenario.skills, & &1.kind) == [:produce, :speak, :understand, :listen]
    end

    assert length(dashboard.forecast) == 7
    assert length(dashboard.activity) == 14
    refute Map.has_key?(dashboard, :target_passed)
    refute Map.has_key?(dashboard, :days_remaining)
    refute Map.has_key?(dashboard, :grammar)
    refute Map.has_key?(dashboard, :vocab)
    refute Map.has_key?(dashboard, :tracks)
    refute Map.has_key?(dashboard, :weeks)
  end

  test "settings accept 0..50 and reject out-of-range or blank values", %{profile: profile} do
    Study.get_settings(profile.id, ~D[2026-12-19])

    assert {:ok, %Setting{new_per_day: 50}} =
             Study.update_settings(profile.id, %{"new_per_day" => "50"})

    assert {:ok, %Setting{new_per_day: 0}} =
             Study.update_settings(profile.id, %{"new_per_day" => "0"})

    assert {:error, changeset} = Study.update_settings(profile.id, %{"new_per_day" => "51"})
    assert {"must be less than or equal to %{number}", _} = changeset.errors[:new_per_day]
    assert {:error, _} = Study.update_settings(profile.id, %{"new_per_day" => "-1"})
    assert {:error, _} = Study.update_settings(profile.id, %{"new_per_day" => ""})
    assert Repo.get_by!(Setting, profile_id: profile.id).new_per_day == 0
  end

  test "elapsed day is unbounded", %{profile: profile} do
    setting = Repo.get_by!(Setting, profile_id: profile.id)

    Repo.update!(
      Ecto.Changeset.change(setting, start_date: Date.add(DateTime.to_date(@now), -120))
    )

    assert Study.dashboard(profile.id, @now).day == 121
  end

  test "computes scenario metrics, skills and custom cards separately", %{profile: profile} do
    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    Study.get_settings(profile.id, ~D[2026-12-19])

    cards =
      phrase_cards("nachbarn", 1, "p-nachbarn-01") ++
        word_cards("nachbarn", 1, "w-nachbarn-01") ++
        word_cards("alltag", 2, "w-alltag-01")

    {:ok, _} = Study.import_seed(cards)

    {:ok, _custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    set_state(profile.id, "p-nachbarn-01-produce",
      state: :review,
      interval_days: 25,
      due_at: DateTime.add(@now, 30 * 86_400, :second)
    )

    set_state(profile.id, "p-nachbarn-01-listen",
      state: :learning,
      step: 0,
      due_at: DateTime.add(@now, -3600, :second)
    )

    set_state(profile.id, "p-nachbarn-01-speak",
      state: :review,
      interval_days: 3,
      due_at: DateTime.add(@now, 86_400, :second)
    )

    set_state(profile.id, "w-nachbarn-01-produce",
      state: :learning,
      interval_days: 0,
      due_at: DateTime.add(@now, 600, :second)
    )

    custom = Repo.get_by!(Card, source: :user)

    Repo.update!(
      Ecto.Changeset.change(
        Repo.get_by!(CardState, card_id: custom.id, profile_id: profile.id),
        state: :review
      )
    )

    dashboard = Study.dashboard(profile.id, @now)

    assert dashboard.day == 1
    assert dashboard.seed_total == 10
    assert dashboard.seed_seen == 4
    assert dashboard.seed_mature == 1
    assert dashboard.custom_total == 1
    assert dashboard.custom_seen == 1
    assert dashboard.learning_due == 1
    assert dashboard.review_due == 0
    assert dashboard.due_reviews == 1
    assert dashboard.new_left == 6

    nachbarn = Enum.find(dashboard.scenarios, &(&1.slug == :nachbarn))
    assert nachbarn.title == "Nachbarn & Hund"
    assert {nachbarn.phrase_seen, nachbarn.phrase_total, nachbarn.phrase_mature} == {1, 1, 0}
    assert {nachbarn.word_seen, nachbarn.word_total, nachbarn.word_mature} == {1, 1, 0}

    assert Enum.map(nachbarn.skills, &{&1.kind, &1.seen, &1.mature, &1.total}) == [
             {:produce, 1, 1, 1},
             {:speak, 1, 0, 1},
             {:understand, 0, 0, 1},
             {:listen, 1, 0, 1}
           ]

    alltag = Enum.find(dashboard.scenarios, &(&1.slug == :alltag))
    assert {alltag.phrase_seen, alltag.phrase_total} == {0, 0}
    assert {alltag.word_seen, alltag.word_total} == {0, 1}
    assert hd(dashboard.forecast).date == DateTime.to_date(@now)
    assert hd(dashboard.forecast).count == 2
  end

  test "speak cards are dormant in scenario metrics when unconfigured and restore with key", %{
    profile: profile
  } do
    Study.get_settings(profile.id, ~D[2026-12-19])
    {:ok, _} = Study.import_seed(phrase_cards("nachbarn", 1, "p-nachbarn-01"))

    for id <- ["p-nachbarn-01-produce", "p-nachbarn-01-listen", "p-nachbarn-01-understand"] do
      set_state(profile.id, id,
        state: :review,
        interval_days: 25,
        due_at: DateTime.add(@now, 86_400, :second)
      )
    end

    set_state(profile.id, "p-nachbarn-01-speak",
      state: :learning,
      interval_days: 0,
      due_at: DateTime.add(@now, -60, :second)
    )

    dormant = Study.dashboard(profile.id, @now)
    dormant_s = Enum.find(dormant.scenarios, &(&1.slug == :nachbarn))

    assert dormant.seed_total == 3
    assert dormant.due_reviews == 0
    assert Enum.find(dormant_s.skills, &(&1.kind == :speak)).total == 0
    assert dormant_s.phrase_mature == 1

    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    configured = Study.dashboard(profile.id, @now)
    configured_s = Enum.find(configured.scenarios, &(&1.slug == :nachbarn))

    assert configured.seed_total == 4
    assert configured.due_reviews == 1
    assert Enum.find(configured_s.skills, &(&1.kind == :speak)).total == 1
    assert configured_s.phrase_mature == 0
  end

  test "caps new_left by unseen active cards and tracks streak/activity", %{profile: profile} do
    Study.get_settings(profile.id, ~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        seed_card("a-1", %{"prompt" => "One"}),
        seed_card("a-2", %{"prompt" => "Two"}),
        seed_card("a-3", %{"prompt" => "Three"})
      ])

    {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "2"})
    card = card_by_external("a-1")

    Repo.insert!(%Review{
      card_id: card.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :new,
      new_state: :learning,
      reviewed_at: DateTime.add(@now, -86_400, :second),
      interval_after: 0
    })

    Repo.insert!(%Review{
      card_id: card.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :learning,
      new_state: :learning,
      reviewed_at: @now,
      interval_after: 0
    })

    dashboard = Study.dashboard(profile.id, @now)

    assert dashboard.new_left == 2
    assert dashboard.streak == 2
    assert List.last(dashboard.activity).count == 1

    assert Enum.find(dashboard.activity, &(&1.date == Date.add(DateTime.to_date(@now), -1))).count ==
             1
  end
end
