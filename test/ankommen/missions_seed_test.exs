defmodule Ankommen.MissionsSeedTest do
  use Ankommen.DataCase, async: false

  import Ankommen.Fixtures

  alias Ankommen.{Missions, MissionSeed, Profiles, Repo, Seed, Study}

  alias Ankommen.Missions.Mission
  alias Ankommen.Missions.ChecklistItem
  alias Ankommen.Missions.MissionCard
  alias Ankommen.Study.{Card, Setting}

  @subset_templates ~w(
    start-nachbarn-begruessen
    start-hund-haus
    start-cafe-restaurant
    behoerde-deadline
  )

  setup do
    {:ok, profile: profile_fixture()}
  end

  defp subset_templates do
    MissionSeed.load()
    |> Enum.filter(&(&1["seed_key"] in @subset_templates))
  end

  defp expected_templates do
    keys = subset_cards() |> Enum.map(& &1["item_key"]) |> MapSet.new()

    MissionSeed.load()
    |> Enum.filter(fn template ->
      Enum.any?(template["item_keys"], &MapSet.member?(keys, &1))
    end)
  end

  defp non_behoerde_missions(profile_id) do
    profile_id
    |> Missions.list_missions()
    |> Enum.filter(&(&1.arc != "behoerde"))
  end

  defp subset_cards(except_item_keys \\ []) do
    keys = subset_templates() |> Enum.flat_map(& &1["item_keys"]) |> Enum.uniq()

    Seed.load_cards()
    |> Enum.filter(&(&1["item_key"] in keys and &1["item_key"] not in except_item_keys))
  end

  defp import_subset!(except_item_keys \\ []) do
    {:ok, _} = Study.import_seed(subset_cards(except_item_keys))
    :ok
  end

  defp mission_for(profile_id, seed_key) do
    Repo.get_by!(Mission, profile_id: profile_id, seed_key: seed_key)
  end

  describe "MissionSeed" do
    test "loads 17 templates with unique positions and one deadline mission" do
      missions = MissionSeed.load()
      assert length(missions) == 17
      assert Enum.map(missions, & &1["position"]) == Enum.to_list(1..17)

      deadlines = Enum.filter(missions, &(&1["deadline"] == true))
      assert [deadline] = deadlines
      assert deadline["seed_key"] == "behoerde-deadline"
      assert length(deadline["checklist"]) == 8
      assert Enum.all?(missions, fn mission -> length(mission["item_keys"]) in 3..6 end)
      assert Enum.all?(missions, &(&1["coach_prompt"] =~ "Korrektur:"))
    end

    test "every template item key exists in the real deck" do
      card_keys = Seed.load_cards() |> Enum.map(& &1["item_key"]) |> MapSet.new()

      for mission <- MissionSeed.load(), key <- mission["item_keys"] do
        assert MapSet.member?(card_keys, key), "#{mission["seed_key"]} references missing #{key}"
      end
    end

    test "validation rejects malformed templates" do
      valid = %{"missions" => MissionSeed.load()}

      assert :ok = MissionSeed.validate!(valid)

      [first | rest] = valid["missions"]

      assert_raise ArgumentError, ~r/duplicate seed_key/, fn ->
        MissionSeed.validate!(%{"missions" => [first, Map.put(first, "position", 99) | rest]})
      end

      assert_raise ArgumentError, ~r/title/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.delete(first, "title") | rest]})
      end

      assert_raise ArgumentError, ~r/situation/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.put(first, "situation", "  ") | rest]})
      end

      assert_raise ArgumentError, ~r/coach_prompt/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.delete(first, "coach_prompt") | rest]})
      end

      assert_raise ArgumentError, ~r/item_keys/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.put(first, "item_keys", []) | rest]})
      end

      assert_raise ArgumentError, ~r/arc/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.put(first, "arc", "party") | rest]})
      end

      assert_raise ArgumentError, ~r/scenario/, fn ->
        MissionSeed.validate!(%{"missions" => [Map.put(first, "scenario", "mars") | rest]})
      end

      assert_raise ArgumentError, ~r/position/, fn ->
        second = Enum.at(rest, 0)
        MissionSeed.validate!(%{"missions" => [first, Map.put(second, "position", 1) | tl(rest)]})
      end

      assert_raise ArgumentError, ~r/deadline/, fn ->
        missions =
          Enum.map(valid["missions"], fn mission ->
            if mission["deadline"] do
              Map.put(mission, "deadline", false)
            else
              mission
            end
          end)

        MissionSeed.validate!(%{"missions" => missions})
      end

      two_deadlines =
        Enum.map(valid["missions"], fn mission ->
          if mission["seed_key"] == "behoerde-unterlagen",
            do: Map.put(mission, "deadline", true),
            else: mission
        end)

      assert_raise ArgumentError, ~r/deadline/, fn ->
        MissionSeed.validate!(%{"missions" => two_deadlines})
      end
    end
  end

  describe "seed_for_profile/1" do
    test "creates only missions with resolvable item keys, links seed cards and sets current",
         %{profile: profile} do
      import_subset!()
      :ok = Missions.seed_for_profile(profile.id)

      missions = Missions.list_missions(profile.id)
      assert Enum.map(missions, & &1.seed_key) == Enum.map(expected_templates(), & &1["seed_key"])
      assert Enum.all?(missions, &(&1.done_at == nil))

      for mission <- missions do
        template = Enum.find(MissionSeed.load(), &(&1["seed_key"] == mission.seed_key))
        assert mission.title == template["title"]
        assert mission.situation == template["situation"]
        assert mission.arc == template["arc"]
        assert mission.scenario == String.to_atom(template["scenario"])
        assert mission.position == template["position"]
        assert mission.coach_prompt == template["coach_prompt"]

        links = Repo.all(from mc in MissionCard, where: mc.mission_id == ^mission.id)

        expected_ids =
          Repo.all(
            from c in Card,
              where: c.external_id in ^card_external_ids(template["item_keys"]),
              select: c.id
          )

        assert length(links) == length(expected_ids)
        assert Enum.all?(links, &(&1.source == :seed))
        assert MapSet.new(Enum.map(links, & &1.card_id)) == MapSet.new(expected_ids)
      end

      deadline = mission_for(profile.id, "behoerde-deadline")
      setting = Repo.get_by!(Setting, profile_id: profile.id)
      assert deadline.target_date == Date.shift(setting.start_date, month: 6)

      checklist =
        Repo.all(
          from c in ChecklistItem, where: c.mission_id == ^deadline.id, order_by: c.position
        )

      assert Enum.map(checklist, & &1.label) ==
               Enum.find(MissionSeed.load(), & &1["deadline"])["checklist"]

      assert Enum.all?(checklist, &(&1.done == false))

      suggested = Missions.suggested_mission(profile.id)
      assert suggested.seed_key == "start-nachbarn-begruessen"
      assert setting.current_mission_id == suggested.id
    end

    test "is idempotent", %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      counts = fn ->
        {
          Repo.aggregate(Mission, :count, :id),
          Repo.aggregate(MissionCard, :count, :id),
          Repo.aggregate(ChecklistItem, :count, :id)
        }
      end

      before = counts.()
      :ok = Missions.seed_for_profile(profile.id)
      assert counts.() == before
    end

    test "repairs seed links without colliding with user links for template cards", %{
      profile: profile
    } do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      mission = mission_for(profile.id, "start-nachbarn-begruessen")
      card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")

      Missions.remove_card(profile.id, mission.id, card.id)
      {:ok, _} = Missions.add_card(profile.id, mission.id, card.id, :user)

      assert :ok = Missions.seed_for_profile(profile.id)

      links =
        Repo.all(
          from mc in MissionCard,
            where: mc.mission_id == ^mission.id and mc.card_id == ^card.id
        )

      assert [%MissionCard{source: :user}] = links

      other_card = Repo.get_by!(Card, external_id: "p-nachbarn-05-produce")
      {:ok, _} = Missions.add_card(profile.id, mission.id, other_card.id, :user)

      templates =
        MissionSeed.load()
        |> Enum.map(fn template ->
          if template["seed_key"] == "start-nachbarn-begruessen" and
               "p-nachbarn-05" not in template["item_keys"] do
            Map.put(template, "item_keys", template["item_keys"] ++ ["p-nachbarn-05"])
          else
            template
          end
        end)

      assert :ok = Missions.seed_for_profile(profile.id, templates)

      other_links =
        Repo.all(
          from mc in MissionCard,
            where: mc.mission_id == ^mission.id and mc.card_id == ^other_card.id
        )

      assert [%MissionCard{source: :user}] = other_links
    end

    test "preserves learner edits, user links and missing templates while repairing seed links",
         %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      seed_mission = mission_for(profile.id, "start-nachbarn-begruessen")
      deadline = mission_for(profile.id, "behoerde-deadline")

      {:ok, _} =
        Missions.update_mission(profile.id, seed_mission.id, %{
          "title" => "Meine Nachbarn",
          "situation" => "Eigene Lage",
          "target_date" => "2027-01-15",
          "coach_prompt" => "Custom coach prompt"
        })

      first_check =
        Repo.one(
          from c in ChecklistItem,
            where: c.mission_id == ^deadline.id,
            order_by: c.position,
            limit: 1
        )

      {:ok, _} = Missions.toggle_checklist_item(profile.id, deadline.id, first_check.id)

      {:ok, _} =
        Missions.update_mission(profile.id, deadline.id, %{"target_date" => "2027-06-01"})

      user_card = Repo.get_by!(Card, external_id: "p-nachbarn-05-produce")
      stale_card = Repo.get_by!(Card, external_id: "p-nachbarn-06-produce")

      {:ok, _} = Missions.add_card(profile.id, seed_mission.id, user_card.id, :user)

      Repo.insert!(%MissionCard{
        mission_id: seed_mission.id,
        card_id: stale_card.id,
        source: :seed
      })

      [seed_link_to_delete] =
        Repo.all(
          from mc in MissionCard,
            join: c in Card,
            on: c.id == mc.card_id,
            where:
              mc.mission_id == ^seed_mission.id and mc.source == :seed and
                c.external_id == "p-nachbarn-01-produce"
        )

      Repo.delete!(seed_link_to_delete)

      :ok = Missions.seed_for_profile(profile.id)
      RemovedTemplateSync.call(profile.id)

      reloaded = Missions.get_mission(profile.id, seed_mission.id)
      assert reloaded.title == "Meine Nachbarn"
      assert reloaded.situation == "Eigene Lage"
      assert reloaded.target_date == ~D[2027-01-15]
      assert reloaded.coach_prompt == "Custom coach prompt"

      reloaded_deadline = Missions.get_mission(profile.id, deadline.id)
      assert reloaded_deadline.target_date == ~D[2027-06-01]

      reloaded_check =
        Repo.one(
          from c in ChecklistItem,
            where: c.mission_id == ^deadline.id,
            order_by: c.position,
            limit: 1
        )

      assert reloaded_check.done == true

      links =
        Repo.all(from mc in MissionCard, where: mc.mission_id == ^seed_mission.id)

      assert Enum.any?(links, &(&1.card_id == user_card.id and &1.source == :user))
      refute Enum.any?(links, &(&1.card_id == user_card.id and &1.source == :seed))
      refute Enum.any?(links, &(&1.card_id == stale_card.id and &1.source == :seed))

      restored = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")

      assert Enum.any?(links, &(&1.card_id == restored.id and &1.source == :seed))
    end
  end

  describe "suggested/deadline/overview" do
    test "skips behoerde while deadline is far, switches within 42 days and handles overdue",
         %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      today = Date.utc_today()
      deadline = mission_for(profile.id, "behoerde-deadline")

      assert deadline.target_date > Date.add(today, 42)
      assert Missions.suggested_mission(profile.id, today).seed_key == "start-nachbarn-begruessen"

      {:ok, _} =
        Missions.update_mission(profile.id, deadline.id, %{
          "target_date" => Date.to_iso8601(Date.add(today, 42))
        })

      assert Missions.suggested_mission(profile.id, today).seed_key == "behoerde-unterlagen"

      {:ok, _} =
        Missions.update_mission(profile.id, deadline.id, %{
          "target_date" => Date.to_iso8601(Date.add(today, -3))
        })

      assert Missions.suggested_mission(profile.id, today).seed_key == "behoerde-unterlagen"
      assert Missions.days_until(Missions.deadline_mission(profile.id), today) == -3

      overview = Missions.overview(profile.id, today)
      assert overview.deadline.id == deadline.id
      assert overview.deadline_days == -3
      assert overview.suggested.seed_key == "behoerde-unterlagen"
      assert overview.current.id == overview.current.id
    end

    test "ignores done missions and custom missions; days_until handles nil", %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      {:ok, _custom} =
        Missions.create_mission(profile.id, %{"title" => "Eigene", "situation" => "Frei"})

      today = Date.utc_today()
      [first, second | rest] = non_behoerde_missions(profile.id)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      for mission <- rest, do: Repo.update!(Ecto.Changeset.change(mission, done_at: now))
      assert Missions.suggested_mission(profile.id, today).id == first.id

      Repo.update!(Ecto.Changeset.change(first, done_at: now))
      assert Missions.suggested_mission(profile.id, today).id == second.id

      Repo.update!(Ecto.Changeset.change(second, done_at: now))
      assert Missions.suggested_mission(profile.id, today) == nil

      assert Missions.days_until(%Mission{target_date: nil}, today) == nil
      assert Missions.days_until(%Mission{target_date: Date.add(today, 5)}, today) == 5
    end
  end

  describe "complete/reopen" do
    test "sets done_at, advances current when current is completed and clears at the end",
         %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      [first, second, third | rest] = non_behoerde_missions(profile.id)

      assert {:ok, done_first} = Missions.complete(profile.id, first.id)
      assert done_first.done_at

      setting = Repo.get_by!(Setting, profile_id: profile.id)
      assert setting.current_mission_id == second.id

      assert {:ok, _done_third} = Missions.complete(profile.id, third.id)
      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == second.id

      for mission <- [second | rest] do
        assert {:ok, _} = Missions.complete(profile.id, mission.id)
      end

      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == nil

      assert {:ok, reopened} = Missions.reopen(profile.id, first.id)
      assert reopened.done_at == nil

      assert {:error, :not_found} = Missions.complete(profile.id, 999_999)
      assert {:error, :not_found} = Missions.reopen(profile.id, 999_999)
    end
  end

  describe "hooks" do
    test "create_profile creates seeded missions and sets current when cards exist" do
      import_subset!()
      {:ok, profile} = Profiles.create_profile(%{"name" => "Neu"})

      missions = Missions.list_missions(profile.id)
      assert Enum.map(missions, & &1.seed_key) == Enum.map(expected_templates(), & &1["seed_key"])
      setting = Repo.get_by!(Setting, profile_id: profile.id)
      assert setting.current_mission_id == mission_for(profile.id, "start-nachbarn-begruessen").id
    end

    test "replace_seed removes stale seed card links and keeps missions", %{profile: profile} do
      import_subset!()
      Missions.seed_for_profile(profile.id)

      first = mission_for(profile.id, "start-nachbarn-begruessen")
      cards = subset_cards(["p-nachbarn-01"])
      {:ok, %{removed: removed}} = Study.replace_seed(cards)
      assert removed > 0

      link_cards =
        Repo.all(
          from mc in MissionCard,
            join: c in Card,
            on: c.id == mc.card_id,
            where: mc.mission_id == ^first.id,
            select: c.item_key
        )

      refute "p-nachbarn-01" in link_cards
      assert "p-nachbarn-02" in link_cards
      assert Repo.get_by(Mission, id: first.id)
    end
  end

  defp card_external_ids(item_keys) do
    for key <- item_keys,
        suffix <-
          if(String.starts_with?(key, "p-"),
            do: ["produce", "speak", "understand", "listen"],
            else: ["produce", "speak", "listen"]
          ) do
      "#{key}-#{suffix}"
    end
  end
end

defmodule RemovedTemplateSync do
  alias Ankommen.{Missions, MissionSeed}

  def call(profile_id) do
    templates = Enum.reject(MissionSeed.load(), &(&1["seed_key"] == "start-nachbarn-begruessen"))
    Missions.seed_for_profile(profile_id, templates)
  end
end
