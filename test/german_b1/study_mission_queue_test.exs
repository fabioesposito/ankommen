defmodule GermanB1.StudyMissionQueueTest do
  use GermanB1.DataCase, async: false

  import GermanB1.Fixtures

  alias GermanB1.{Missions, Repo, Study}
  alias GermanB1.Study.{Card, CardState, Setting}

  @now ~U[2026-12-29 10:00:00Z]

  setup do
    {:ok, profile: profile_fixture()}
  end

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "alltag",
        "kind" => "produce",
        "scenario" => "alltag",
        "item_type" => "phrase",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  defp card_by_external(external_id), do: Repo.get_by!(Card, external_id: external_id)

  defp set_state(profile_id, external_id, attrs) do
    card = card_by_external(external_id)

    Repo.get_by!(CardState, card_id: card.id, profile_id: profile_id)
    |> Ecto.Changeset.change(attrs)
    |> Repo.update!()
  end

  defp scoped_setup(profile) do
    cards = [
      seed_card("s1-produce", %{"prompt" => "S1", "scenario" => "alltag", "position" => 0}),
      seed_card("s2-produce", %{"prompt" => "S2", "scenario" => "nachbarn"}),
      seed_card("s3-produce", %{"prompt" => "S3", "scenario" => "arbeit"})
    ]

    {:ok, _} = Study.import_seed(cards)

    {:ok, p1} =
      Study.create_card(profile.id, %{
        "prompt" => "Persönlich 1",
        "answer" => "P1",
        "track" => "alltag"
      })

    {:ok, p2} =
      Study.create_card(profile.id, %{
        "prompt" => "Persönlich 2",
        "answer" => "P2",
        "track" => "alltag"
      })

    {:ok, m1} =
      Missions.create_mission(profile.id, %{"title" => "Mission 1", "situation" => "Lage 1"})

    {:ok, m2} =
      Missions.create_mission(profile.id, %{"title" => "Mission 2", "situation" => "Lage 2"})

    s1 = card_by_external("s1-produce")
    s2 = card_by_external("s2-produce")
    s3 = card_by_external("s3-produce")

    {:ok, _} = Missions.add_card(profile.id, m1.id, s1.id)
    {:ok, _} = Missions.add_card(profile.id, m1.id, s2.id)
    {:ok, _} = Missions.add_card(profile.id, m1.id, p2.id)
    {:ok, _} = Missions.add_card(profile.id, m2.id, s3.id)
    {:ok, _} = Missions.set_current(profile.id, m1.id)

    %{p1: p1, p2: p2, m1: m1, m2: m2, s1: s1, s2: s2, s3: s3}
  end

  describe "mission-scoped queue" do
    test "new cards are personal first then current mission seed cards; other missions excluded",
         %{profile: profile} do
      other = profile_fixture(%{name: "Andere"})
      ctx = scoped_setup(profile)

      {:ok, _} =
        Study.create_card(other.id, %{
          "prompt" => "Fremd",
          "answer" => "Other",
          "track" => "alltag"
        })

      queue = Study.build_queue(profile.id, @now)
      assert Enum.map(queue, & &1.prompt) == ["Persönlich 1", "Persönlich 2", "S1", "S2"]

      assert Enum.map(queue, fn card -> card.id end) == [
               ctx.p1.id,
               ctx.p2.id,
               ctx.s1.id,
               ctx.s2.id
             ]

      assert Enum.all?(queue, &(&1.state.state == :new))
      refute Enum.any?(queue, &(&1.id == ctx.s3.id))
      refute Enum.any?(queue, &(&1.prompt == "Fremd"))
    end

    test "due reviews from any mission still appear", %{profile: profile} do
      ctx = scoped_setup(profile)

      set_state(profile.id, "s3-produce", %{
        state: :review,
        due_at: DateTime.add(@now, -3600, :second),
        interval_days: 4,
        introduced_at: DateTime.add(@now, -4 * 86_400, :second)
      })

      queue = Study.build_queue(profile.id, @now)
      assert hd(queue).id == ctx.s3.id
      assert hd(queue).state.state == :review
      assert Enum.map(tl(queue), & &1.prompt) == ["Persönlich 1", "Persönlich 2", "S1", "S2"]
    end

    test "new_per_day cap applies across personal and mission cards", %{profile: profile} do
      scoped_setup(profile)
      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "3"})

      queue = Study.build_queue(profile.id, @now)
      assert Enum.map(queue, & &1.prompt) == ["Persönlich 1", "Persönlich 2", "S1"]

      {:ok, _} = Study.update_settings(profile.id, %{"new_per_day" => "0"})
      assert Study.build_queue(profile.id, @now) == []
    end

    test "clearing current mission restores legacy all-cards queue", %{profile: profile} do
      scoped_setup(profile)

      setting = Repo.get_by!(Setting, profile_id: profile.id)
      Repo.update!(Ecto.Changeset.change(setting, current_mission_id: nil))

      queue = Study.build_queue(profile.id, @now)
      assert Enum.map(queue, & &1.prompt) == ["Persönlich 1", "Persönlich 2", "S1", "S2", "S3"]
    end

    test "filtered sessions keep legacy all-cards behavior", %{profile: profile} do
      scoped_setup(profile)

      {:ok, _} =
        Study.import_seed([
          seed_card("s4-listen", %{
            "kind" => "listen",
            "prompt" => "Hör zu",
            "scenario" => "alltag"
          })
        ])

      unfiltered = Study.build_queue(profile.id, @now)
      refute Enum.any?(unfiltered, &(&1.prompt == "Hör zu"))

      assert Enum.map(Study.build_queue(profile.id, @now, kind: :listen), & &1.prompt) == [
               "Hör zu"
             ]

      assert Enum.map(Study.build_queue(profile.id, @now, scenario: :arbeit), & &1.prompt) ==
               ["S3"]

      assert Enum.map(Study.build_queue(profile.id, @now, item_type: :phrase), & &1.prompt) ==
               ["S1", "Hör zu", "S2", "S3"]
    end

    test "hides speak cards among mission-scoped new cards when unconfigured", %{profile: profile} do
      previous = System.get_env("DEEPSEEK_API_KEY")
      System.delete_env("DEEPSEEK_API_KEY")

      on_exit(fn ->
        if previous,
          do: System.put_env("DEEPSEEK_API_KEY", previous),
          else: System.delete_env("DEEPSEEK_API_KEY")
      end)

      {:ok, _} =
        Study.import_seed([
          seed_card("s1-produce", %{"prompt" => "S1", "scenario" => "alltag"}),
          seed_card("s2-speak", %{
            "kind" => "speak",
            "prompt" => "Sprechen",
            "scenario" => "alltag"
          })
        ])

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "M", "situation" => "L"})

      s1 = card_by_external("s1-produce")
      s2 = card_by_external("s2-speak")
      {:ok, _} = Missions.add_card(profile.id, mission.id, s1.id)
      {:ok, _} = Missions.add_card(profile.id, mission.id, s2.id)
      {:ok, _} = Missions.set_current(profile.id, mission.id)

      assert Enum.map(Study.build_queue(profile.id, @now), & &1.prompt) == ["S1"]
    end
  end
end
