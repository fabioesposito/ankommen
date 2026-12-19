defmodule GermanB1.StudyDashboardTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Curriculum, Repo, Study}
  alias GermanB1.Study.{Card, CardState, Review, Setting}

  @now ~U[2026-12-19 10:00:00Z]

  defp pad(n), do: String.pad_leading(Integer.to_string(n), 2, "0")

  defp seed_card(id, attrs \\ %{}) do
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

  defp fixture_deck do
    for week <- 1..12,
        {track, count} <- Curriculum.week_counts(),
        i <- 1..count do
      id = "w#{pad(week)}-#{track}-#{pad(i)}"

      seed_card(id, %{
        "week" => week,
        "track" => Atom.to_string(track),
        "prompt" => "Prompt #{id}"
      })
    end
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

  describe "fresh database" do
    test "returns day-one defaults" do
      Study.get_settings(~D[2026-12-19])
      dashboard = Study.dashboard(@now)

      assert dashboard.settings.id == 1
      assert dashboard.day == 1
      assert dashboard.target_passed == false
      assert dashboard.days_remaining == 90
      assert dashboard.current_week == 1
      assert dashboard.week_title == "Ankommen & Grundlagen"
      assert dashboard.seed_seen == 0
      assert dashboard.seed_total == 300
      assert dashboard.seed_mature == 0
      assert dashboard.custom_seen == 0
      assert dashboard.custom_total == 0
      assert dashboard.new_left == 0
      assert dashboard.new_introduced_today == 0
      assert dashboard.learning_due == 0
      assert dashboard.review_due == 0
      assert dashboard.due_reviews == 0
      assert dashboard.reviews_today == 0
      assert dashboard.total_reviews == 0
      assert dashboard.streak == 0

      assert Enum.map(dashboard.tracks, &{&1.track, &1.seen, &1.total}) == [
               {:arbeit, 0, 96},
               {:alltag, 0, 96},
               {:behoerde, 0, 60},
               {:sprache, 0, 48}
             ]

      assert length(dashboard.weeks) == 12
      assert Enum.all?(dashboard.weeks, &(&1.seen == 0 and &1.total == 25))
      assert length(dashboard.forecast) == 7
      assert length(dashboard.activity) == 14
      assert hd(dashboard.forecast).date == ~D[2026-12-19]
      assert List.last(dashboard.activity).date == ~D[2026-12-19]
      assert List.first(dashboard.activity).date == ~D[2026-12-06]
    end

    test "caps new_left by the number of unseen cards available" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01"), seed_card("w01-arbeit-02")])

      assert Study.dashboard(@now).new_left == 2
    end
  end

  describe "with seed and custom cards" do
    setup do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed(fixture_deck())

      {:ok, custom1} =
        Study.create_card(%{"prompt" => "Eigene 1", "answer" => "a", "track" => "arbeit"})

      {:ok, _custom2} =
        Study.create_card(%{"prompt" => "Eigene 2", "answer" => "b", "track" => "arbeit"})

      {:ok, _} = Study.update_settings(%{"new_per_day" => "2"})

      seed1 = card_by_external("w01-arbeit-01")
      seed2 = card_by_external("w01-alltag-01")
      seed3 = card_by_external("w02-behoerde-01")

      set_state("w01-arbeit-01",
        state: :review,
        interval_days: 25,
        due_at: DateTime.add(@now, 30 * 86_400, :second),
        repetitions: 3
      )

      set_state("w01-alltag-01",
        state: :learning,
        interval_days: 0,
        step: 1,
        due_at: DateTime.add(@now, -300, :second)
      )

      set_state("w02-behoerde-01",
        state: :review,
        interval_days: 21,
        due_at: DateTime.add(@now, -3 * 86_400, :second),
        repetitions: 2
      )

      custom_state = Repo.get_by!(CardState, card_id: custom1.id)

      Repo.update!(
        Ecto.Changeset.change(custom_state,
          state: :review,
          interval_days: 30,
          due_at: DateTime.add(@now, 40 * 86_400, :second)
        )
      )

      insert_review(seed1.id, DateTime.add(@now, -3600, :second))
      insert_review(seed2.id, DateTime.add(@now, -7200, :second), :new, :learning)
      insert_review(custom1.id, DateTime.add(@now, -10_800, :second))

      %{custom1: custom1, seed1: seed1, seed2: seed2, seed3: seed3}
    end

    test "counts seed plan metrics separately from custom cards" do
      dashboard = Study.dashboard(@now)

      assert dashboard.seed_seen == 3
      assert dashboard.seed_total == 300
      assert dashboard.seed_mature == 2
      assert dashboard.custom_seen == 1
      assert dashboard.custom_total == 2

      seen_by_track = Map.new(dashboard.tracks, &{&1.track, &1.seen})
      assert seen_by_track == %{arbeit: 1, alltag: 1, behoerde: 1, sprache: 0}
      assert Enum.map(dashboard.tracks, & &1.total) == [96, 96, 60, 48]

      seen_by_week = Map.new(dashboard.weeks, &{&1.week, &1.seen})
      assert seen_by_week[1] == 2
      assert seen_by_week[2] == 1
      assert Enum.all?(Map.drop(seen_by_week, [1, 2]), fn {_week, seen} -> seen == 0 end)
    end

    test "computes due counts, daily new allowance and review totals" do
      dashboard = Study.dashboard(@now)

      assert dashboard.learning_due == 1
      assert dashboard.review_due == 1
      assert dashboard.due_reviews == 2
      assert dashboard.reviews_today == 3
      assert dashboard.total_reviews == 3
      assert dashboard.new_introduced_today == 1
      # allowance 2 - 1 introduced = 1, and enough unseen cards exist
      assert dashboard.new_left == 1
    end

    test "groups overdue and today into the first forecast day" do
      dashboard = Study.dashboard(@now)
      [today | rest] = dashboard.forecast

      assert today.date == ~D[2026-12-19]
      assert today.label == "Sa"
      assert today.count == 2
      assert Enum.map(rest, & &1.date) == Enum.map(1..6, &Date.add(~D[2026-12-19], &1))
      assert Enum.all?(rest, &(&1.count == 0))
    end

    test "activity has 14 days ending today with today's review count" do
      dashboard = Study.dashboard(@now)

      assert length(dashboard.activity) == 14
      assert List.last(dashboard.activity).count == 3
      assert List.last(dashboard.activity).date == ~D[2026-12-19]
      assert Enum.all?(Enum.drop(dashboard.activity, -1), &(&1.count == 0))
    end
  end

  describe "forecast with tomorrow and overdue" do
    test "counts a card due tomorrow and an overdue card" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01"), seed_card("w01-arbeit-02")])

      tomorrow = ~U[2026-12-20 05:00:00Z]
      set_state("w01-arbeit-01", state: :review, interval_days: 5, due_at: tomorrow)

      set_state("w01-arbeit-02",
        state: :review,
        interval_days: 5,
        due_at: DateTime.add(@now, -3 * 86_400, :second)
      )

      dashboard = Study.dashboard(@now)
      [today, tomorrow_entry | _] = dashboard.forecast

      assert today.date == ~D[2026-12-19]
      assert today.count == 1
      assert tomorrow_entry.date == ~D[2026-12-20]
      assert tomorrow_entry.label == "So"
      assert tomorrow_entry.count == 1
    end
  end

  describe "streak" do
    test "counts consecutive days ending today" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      for days_ago <- [0, 1, 2] do
        insert_review(card.id, DateTime.add(@now, -days_ago * 86_400, :second))
      end

      assert Study.dashboard(@now).streak == 3
    end

    test "keeps yesterday's streak before today's first review" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      for days_ago <- [1, 2] do
        insert_review(card.id, DateTime.add(@now, -days_ago * 86_400, :second))
      end

      assert Study.dashboard(@now).streak == 2
    end

    test "breaks the streak on a gap" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      insert_review(card.id, DateTime.add(@now, -86_400, :second))
      insert_review(card.id, DateTime.add(@now, -3 * 86_400, :second))

      assert Study.dashboard(@now).streak == 1
    end

    test "returns zero when the last review is older than yesterday" do
      Study.get_settings(~D[2026-12-19])
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      insert_review(card.id, DateTime.add(@now, -3 * 86_400, :second))

      assert Study.dashboard(@now).streak == 0
    end
  end

  describe "days and target date" do
    test "freezes the day at 90 after the target date and does not extend it" do
      Repo.insert!(%Setting{
        id: 1,
        new_per_day: 5,
        start_date: ~D[2026-09-01],
        target_date: Date.add(~D[2026-09-01], 90)
      })

      dashboard = Study.dashboard(@now)

      assert dashboard.target_passed == true
      assert dashboard.day == 90
      assert dashboard.days_remaining == 0
      assert dashboard.current_week == 12
      assert dashboard.settings.target_date == ~D[2026-11-30]

      reloaded = Study.get_settings(~D[2026-12-19])
      assert reloaded.target_date == ~D[2026-11-30]
    end

    test "clamps the day to 1 before the start date" do
      Repo.insert!(%Setting{
        id: 1,
        new_per_day: 5,
        start_date: ~D[2026-12-25],
        target_date: Date.add(~D[2026-12-25], 90)
      })

      dashboard = Study.dashboard(@now)

      assert dashboard.day == 1
      assert dashboard.target_passed == false
      assert dashboard.current_week == 1
    end
  end
end
