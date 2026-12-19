defmodule GermanB1.StudyQueueTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Profiles, Repo, Study}
  import GermanB1.Fixtures

  alias GermanB1.Study.{Card, CardState, Review}

  setup do
    {:ok, profile: profile_fixture()}
  end

  @now ~U[2026-12-19 10:00:00Z]

  defp seed_card(id, attrs \\ %{}) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "scenario" => "nachbarn",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  defp card_by_external(id), do: Repo.get_by!(Card, external_id: id)

  defp set_state(profile_id, external_id, attrs) do
    card = card_by_external(external_id)
    state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile_id)
    Repo.update!(Ecto.Changeset.change(state, attrs))
  end

  describe "build_queue/1" do
    test "returns custom card and week-1 cards first, limited by new_per_day", %{profile: profile} do
      cards = [
        seed_card("w01-arbeit-01", %{"prompt" => "W1 eins"}),
        seed_card("w01-arbeit-02", %{"prompt" => "W1 zwei"}),
        seed_card("w01-arbeit-03", %{"prompt" => "W1 drei"}),
        seed_card("w02-arbeit-01", %{"week" => 2, "prompt" => "W2 eins"})
      ]

      {:ok, _} = Study.import_seed(cards)

      {:ok, custom} =
        Study.create_card(profile.id, %{
          "prompt" => "Eigene Karte",
          "answer" => "own",
          "track" => "alltag"
        })

      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "2"})

      queue = Study.build_queue(profile.id, @now)

      assert Enum.map(queue, & &1.prompt) == ["Eigene Karte", "W1 eins"]
      assert hd(queue).id == custom.id
      assert Enum.all?(queue, &(&1.state.state == :new))
    end

    test "counts new cards introduced today against the daily allowance", %{profile: profile} do
      cards = for i <- 1..4, do: seed_card("w01-arbeit-0#{i}", %{"prompt" => "Karte #{i}"})
      {:ok, _} = Study.import_seed(cards)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "2"})

      [first | _] = Study.build_queue(profile.id, @now)
      assert {:ok, reviewed} = Study.review_card(profile.id, first.id, :good, @now)
      assert reviewed.state.state == :learning

      queue = Study.build_queue(profile.id, @now)
      assert length(queue) == 1
      assert hd(queue).state.state == :new
      refute Enum.any?(queue, &(&1.id == first.id))

      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "0"})
      assert Study.build_queue(profile.id, @now) == []
    end

    test "queues the whole overdue backlog ordered by due time, then new cards", %{
      profile: profile
    } do
      review_cards =
        for i <- 0..39 do
          seed_card("w01-arbeit-r#{String.pad_leading(Integer.to_string(i), 2, "0")}", %{
            "prompt" => "Review #{i}"
          })
        end

      learning_cards = [
        seed_card("w01-arbeit-l1", %{"prompt" => "Learning 1"}),
        seed_card("w01-arbeit-l2", %{"prompt" => "Learning 2"})
      ]

      other_cards = [
        seed_card("w01-arbeit-f1", %{"prompt" => "Future"}),
        seed_card("w01-arbeit-n1", %{"prompt" => "New 1"}),
        seed_card("w01-arbeit-n2", %{"prompt" => "New 2"}),
        seed_card("w01-arbeit-n3", %{"prompt" => "New 3"}),
        seed_card("w01-arbeit-n4", %{"prompt" => "New 4"}),
        seed_card("w01-arbeit-n5", %{"prompt" => "New 5"})
      ]

      {:ok, _} = Study.import_seed(review_cards ++ learning_cards ++ other_cards)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "3"})

      due_entries =
        for i <- 0..39 do
          id = "w01-arbeit-r#{String.pad_leading(Integer.to_string(i), 2, "0")}"
          due_at = DateTime.add(@now, -(i + 1) * 60, :second)
          set_state(profile.id, id, state: :review, due_at: due_at, interval_days: 10)
          {card_by_external(id).id, due_at}
        end

      l1_due = DateTime.add(@now, -7200, :second)
      l2_due = DateTime.add(@now, -5400, :second)
      set_state(profile.id, "w01-arbeit-l1", state: :learning, due_at: l1_due, step: 0)
      set_state(profile.id, "w01-arbeit-l2", state: :learning, due_at: l2_due, step: 0)

      set_state(profile.id, "w01-arbeit-f1",
        state: :review,
        due_at: DateTime.add(@now, 3600, :second),
        interval_days: 5
      )

      expected_due_ids =
        ([
           {card_by_external("w01-arbeit-l1").id, l1_due},
           {card_by_external("w01-arbeit-l2").id, l2_due}
         ] ++ due_entries)
        |> Enum.sort_by(fn {id, due_at} -> {DateTime.to_unix(due_at), id} end)
        |> Enum.map(&elem(&1, 0))

      new_ids =
        for suffix <- ["n1", "n2", "n3"] do
          card_by_external("w01-arbeit-#{suffix}").id
        end

      queue = Study.build_queue(profile.id, @now)
      queue_ids = Enum.map(queue, & &1.id)

      # 40 review + 2 learning due cards all fit, plus 3 new cards. Future review excluded.
      assert length(queue) == 45
      assert Enum.take(queue_ids, 42) == expected_due_ids
      assert Enum.drop(queue_ids, 42) == new_ids
      refute card_by_external("w01-arbeit-f1").id in queue_ids
      assert Enum.all?(Enum.take(queue, 42), &(&1.state.state in [:learning, :review]))
      assert Enum.all?(Enum.drop(queue, 42), &(&1.state.state == :new))
    end

    test "does not include future learning or review cards", %{profile: profile} do
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])

      set_state(profile.id, "w01-arbeit-01",
        state: :review,
        due_at: DateTime.add(@now, 1, :second),
        interval_days: 3
      )

      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "0"})

      assert Study.build_queue(profile.id, @now) == []
    end
  end

  describe "review_card/3" do
    test "persists scheduler transitions, review log and introduced_at", %{profile: profile} do
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      assert {:ok, updated} = Study.review_card(profile.id, card.id, :good, @now)
      assert updated.state.state == :learning
      assert updated.state.step == 1
      assert updated.state.due_at == DateTime.add(@now, 600, :second)
      assert updated.state.interval_days == 0
      assert updated.state.introduced_at == @now

      assert [review] = Repo.all(Review)
      assert review.card_id == card.id
      assert review.rating == 3
      assert review.prev_state == :new
      assert review.new_state == :learning
      assert review.interval_after == 0
      assert review.reviewed_at == @now

      assert {:ok, graduated} = Study.review_card(profile.id, card.id, 4, @now)
      assert graduated.state.state == :review
      assert graduated.state.interval_days == 4
      assert graduated.state.repetitions == 1
      assert graduated.state.due_at == DateTime.add(@now, 4 * 86_400, :second)
      assert Repo.aggregate(Review, :count, :id) == 2
      assert Enum.sort(Enum.map(Repo.all(Review), & &1.rating)) == [3, 4]
    end

    test "returns errors for unknown cards and invalid ratings without writing", %{
      profile: profile
    } do
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      assert Study.review_card(profile.id, 999_999, :good, @now) == {:error, :not_found}
      assert Study.review_card(profile.id, card.id, 5, @now) == {:error, :invalid_rating}
      assert Study.review_card(profile.id, card.id, :bogus, @now) == {:error, :invalid_rating}
      assert Repo.aggregate(Review, :count, :id) == 0

      state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id)
      assert state.state == :new
      assert state.due_at == nil
      assert state.introduced_at == nil
    end

    test "uses the atom rating when given an atom", %{profile: profile} do
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      assert {:ok, updated} = Study.review_card(profile.id, card.id, :again, @now)
      assert updated.state.state == :learning
      assert updated.state.due_at == DateTime.add(@now, 60, :second)
      assert [%Review{rating: 1}] = Repo.all(Review)
    end

    test "returns the reviewing profile's state when another profile already rated the card",
         %{profile: profile_a} do
      {:ok, profile_b} = Profiles.create_profile(%{"name" => "Profil B"})
      {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01")])
      card = card_by_external("w01-arbeit-01")

      {:ok, _} = Study.review_card(profile_a.id, card.id, :good, @now)
      {:ok, updated_b} = Study.review_card(profile_b.id, card.id, :easy, @now)

      state_b = Repo.get_by!(CardState, card_id: card.id, profile_id: profile_b.id)
      assert updated_b.state.profile_id == profile_b.id
      assert updated_b.state.id == state_b.id
      assert updated_b.state.state == :review
      assert updated_b.state.interval_days == 4
    end
  end

  describe "build_queue/2 filters and speak dormancy" do
    setup do
      previous = System.get_env("DEEPSEEK_API_KEY")
      System.delete_env("DEEPSEEK_API_KEY")

      on_exit(fn ->
        if previous,
          do: System.put_env("DEEPSEEK_API_KEY", previous),
          else: System.delete_env("DEEPSEEK_API_KEY")
      end)

      :ok
    end

    test "filters due and new cards by kind, scenario and item_type", %{profile: profile} do
      cards = [
        seed_card("p-nachbarn-01-produce", %{
          "kind" => "produce",
          "prompt" => "Produce",
          "scenario" => "nachbarn",
          "item_type" => "phrase"
        }),
        seed_card("p-nachbarn-01-listen", %{
          "kind" => "listen",
          "prompt" => "Listen",
          "scenario" => "nachbarn",
          "item_type" => "phrase"
        }),
        seed_card("w-alltag-01", %{
          "kind" => "produce",
          "prompt" => "Alltag",
          "scenario" => "alltag",
          "item_type" => "vocab"
        })
      ]

      {:ok, _} = Study.import_seed(cards)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "10"})

      {:ok, _} =
        Study.create_card(profile.id, %{
          "prompt" => "Custom",
          "answer" => "own",
          "track" => "alltag"
        })

      assert Enum.map(Study.build_queue(profile.id, @now, kind: :listen), & &1.prompt) == [
               "Listen"
             ]

      assert Enum.map(Study.build_queue(profile.id, @now, scenario: :nachbarn), & &1.prompt)
             |> Enum.sort() ==
               ["Listen", "Produce"]

      assert Enum.map(Study.build_queue(profile.id, @now, item_type: :vocab), & &1.prompt) == [
               "Alltag"
             ]

      assert Enum.any?(Study.build_queue(profile.id, @now), &(&1.prompt == "Custom"))

      refute Enum.any?(
               Study.build_queue(profile.id, @now, scenario: :nachbarn),
               &(&1.prompt == "Custom")
             )

      assert Study.build_queue(profile.id, @now, scenario: :arbeit) == []

      [listen | _] = Study.build_queue(profile.id, @now, kind: :listen)
      {:ok, _} = Study.review_card(profile.id, listen.id, :good, @now)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "1"})

      assert Study.build_queue(profile.id, @now, kind: :listen) == []

      assert Enum.map(
               Study.build_queue(profile.id, DateTime.add(@now, 20 * 60, :second), kind: :listen),
               & &1.prompt
             ) == ["Listen"]
    end

    test "hides speak cards when unconfigured and restores them with state when configured", %{
      profile: profile
    } do
      cards = [
        seed_card("w01-arbeit-01", %{"prompt" => "Produce 1"}),
        seed_card("w01-arbeit-02", %{"kind" => "speak", "prompt" => "Speak 1"}),
        seed_card("w01-arbeit-03", %{"prompt" => "Produce 2"})
      ]

      {:ok, _} = Study.import_seed(cards)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "2"})

      assert Enum.map(Study.build_queue(profile.id, @now), & &1.prompt) == [
               "Produce 1",
               "Produce 2"
             ]

      assert Study.build_queue(profile.id, @now, kind: :speak) == []

      System.put_env("DEEPSEEK_API_KEY", "sk-test")

      assert Enum.map(Study.build_queue(profile.id, @now), & &1.prompt) == [
               "Produce 1",
               "Speak 1"
             ]

      assert Enum.map(Study.build_queue(profile.id, @now, kind: :speak), & &1.prompt) == [
               "Speak 1"
             ]

      speak = card_by_external("w01-arbeit-02")
      {:ok, _} = Study.review_card(profile.id, speak.id, :good, @now)
      System.delete_env("DEEPSEEK_API_KEY")

      assert Study.build_queue(profile.id, DateTime.add(@now, 20 * 60, :second), kind: :speak) ==
               []

      System.put_env("DEEPSEEK_API_KEY", "sk-test")

      assert Enum.map(
               Study.build_queue(profile.id, DateTime.add(@now, 20 * 60, :second), kind: :speak),
               & &1.id
             ) ==
               [speak.id]
    end

    test "speak reviews do not consume the new-card allowance while unconfigured", %{
      profile: profile
    } do
      cards = [
        seed_card("w01-arbeit-01", %{"kind" => "speak", "prompt" => "Speak"}),
        seed_card("w01-arbeit-02", %{"prompt" => "Produce"})
      ]

      {:ok, _} = Study.import_seed(cards)
      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      speak = card_by_external("w01-arbeit-01")
      {:ok, _} = Study.review_card(profile.id, speak.id, :again, @now)

      System.delete_env("DEEPSEEK_API_KEY")
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "1"})

      assert Enum.map(Study.build_queue(profile.id, DateTime.add(@now, 5, :second)), & &1.prompt) ==
               [
                 "Produce"
               ]
    end
  end
end
