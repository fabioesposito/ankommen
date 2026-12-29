defmodule Ankommen.MissionsTest do
  use Ankommen.DataCase, async: false

  import Ankommen.Fixtures

  alias Ankommen.{Missions, Repo, Study}
  alias Ankommen.Missions.{ChecklistItem, Mission, MissionCard}
  alias Ankommen.Study.{Card, CardState, Setting}

  defp seed_card(id, attrs \\ %{}) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "alltag",
        "kind" => "produce",
        "scenario" => "alltag",
        "item_type" => "phrase",
        "item_key" => String.replace_suffix(id, "-produce", ""),
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  setup do
    {:ok, profile: profile_fixture()}
  end

  describe "create_mission/2" do
    test "creates a custom mission with trimmed fields and increasing position", %{
      profile: profile
    } do
      assert {:ok, mission} =
               Missions.create_mission(profile.id, %{
                 "title" => "  Abend an der Bar  ",
                 "situation" => "  Small Talk mit Fremden  "
               })

      assert mission.title == "Abend an der Bar"
      assert mission.situation == "Small Talk mit Fremden"
      assert mission.arc == "custom"
      assert mission.scenario == nil
      assert mission.position == 0
      assert mission.profile_id == profile.id

      assert {:ok, second} =
               Missions.create_mission(profile.id, %{"title" => "Zweite", "situation" => "Zwei"})

      assert second.position == 1
      assert Enum.map(Missions.list_missions(profile.id), & &1.id) == [mission.id, second.id]
    end

    test "rejects blank title or situation", %{profile: profile} do
      assert {:error, %Ecto.Changeset{}} =
               Missions.create_mission(profile.id, %{"title" => "   ", "situation" => "Ok"})

      assert {:error, %Ecto.Changeset{}} =
               Missions.create_mission(profile.id, %{"title" => "Ok", "situation" => ""})

      assert Repo.aggregate(Mission, :count, :id) == 0
    end
  end

  describe "profile scoping" do
    test "get_mission/2 is nil for another profile's mission", %{profile: profile} do
      other = profile_fixture(%{name: "Andere"})

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Meine", "situation" => "Meine Lage"})

      assert Missions.get_mission(profile.id, mission.id).id == mission.id
      assert Missions.get_mission(other.id, mission.id) == nil
      assert Missions.get_mission(profile.id, mission.id + 999) == nil
    end

    test "set_current/2 rejects unknown or foreign mission and leaves setting unchanged" do
      profile = profile_fixture(%{name: "Eins"})
      other = profile_fixture(%{name: "Zwei"})

      {:ok, own} =
        Missions.create_mission(profile.id, %{"title" => "Eigene", "situation" => "Hier"})

      {:ok, foreign} =
        Missions.create_mission(other.id, %{"title" => "Fremde", "situation" => "Dort"})

      assert {:ok, set} = Missions.set_current(profile.id, own.id)
      assert set.id == own.id
      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == own.id

      assert {:error, :not_found} = Missions.set_current(profile.id, foreign.id)
      assert {:error, :not_found} = Missions.set_current(profile.id, 999_999)
      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == own.id
    end
  end

  describe "update_mission/3" do
    test "edits title, situation, target date and clears target date", %{profile: profile} do
      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Alt", "situation" => "Lage"})

      assert {:ok, updated} =
               Missions.update_mission(profile.id, mission.id, %{
                 "title" => " Neu ",
                 "situation" => " Neue Lage ",
                 "target_date" => "2027-06-19"
               })

      assert updated.title == "Neu"
      assert updated.situation == "Neue Lage"
      assert updated.target_date == ~D[2027-06-19]

      assert {:ok, cleared} =
               Missions.update_mission(profile.id, mission.id, %{"target_date" => ""})

      assert cleared.target_date == nil

      assert {:error, %Ecto.Changeset{}} =
               Missions.update_mission(profile.id, mission.id, %{"target_date" => "nope"})
    end

    test "rejects blank title and foreign mission", %{profile: profile} do
      other = profile_fixture(%{name: "Andere"})

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Alt", "situation" => "Lage"})

      assert {:error, %Ecto.Changeset{}} =
               Missions.update_mission(profile.id, mission.id, %{"title" => "  "})

      assert {:error, :not_found} =
               Missions.update_mission(other.id, mission.id, %{"title" => "X"})
    end
  end

  describe "cards and progress" do
    test "links seed and personal cards, rejects foreign cards and duplicates", %{
      profile: profile
    } do
      other = profile_fixture(%{name: "Andere"})
      {:ok, _} = Study.import_seed([seed_card("p-alltag-01-produce")])

      {:ok, personal} =
        Study.create_card(profile.id, %{
          "prompt" => "Eigener Satz",
          "answer" => "Mein Satz",
          "track" => "alltag"
        })

      {:ok, foreign} =
        Study.create_card(other.id, %{
          "prompt" => "Fremder Satz",
          "answer" => "Fremd",
          "track" => "alltag"
        })

      seed = Repo.get_by!(Card, external_id: "p-alltag-01-produce")

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Mission", "situation" => "Lage"})

      assert {:ok, %MissionCard{source: :user}} =
               Missions.add_card(profile.id, mission.id, seed.id)

      assert {:ok, %MissionCard{source: :user}} =
               Missions.add_card(profile.id, mission.id, personal.id)

      assert {:error, %Ecto.Changeset{}} =
               Missions.add_card(profile.id, mission.id, seed.id)

      assert {:error, :not_found} =
               Missions.add_card(profile.id, mission.id, foreign.id)

      assert {:error, :not_found} =
               Missions.add_card(other.id, mission.id, seed.id)

      cards = Missions.mission_card_list(profile.id, mission.id)
      assert Enum.map(cards, & &1.id) == [personal.id, seed.id]
      assert Enum.all?(cards, fn card -> card.state.profile_id == profile.id end)

      state = Repo.get_by!(CardState, card_id: seed.id, profile_id: profile.id)
      Repo.update!(Ecto.Changeset.change(state, state: :learning, interval_days: 1))

      assert Missions.progress(profile.id, mission.id) == %{seen: 1, total: 2}

      assert :ok = Missions.remove_card(profile.id, mission.id, seed.id)

      assert Enum.map(Missions.mission_card_list(profile.id, mission.id), & &1.id) == [
               personal.id
             ]
    end

    test "available_cards/3 lists unlinked produce cards filtered by query", %{profile: profile} do
      other = profile_fixture(%{name: "Andere"})

      {:ok, _} =
        Study.import_seed([
          seed_card("p-alltag-01-produce", %{
            "prompt" => "Ask for the bill",
            "answer" => "Die Rechnung, bitte"
          }),
          seed_card("p-alltag-02-produce", %{
            "prompt" => "Order a beer",
            "answer" => "Ein Bier, bitte"
          }),
          seed_card("p-alltag-01-listen", %{
            "kind" => "listen",
            "prompt" => "Höre",
            "answer" => "Die Rechnung, bitte"
          })
        ])

      {:ok, own} =
        Study.create_card(profile.id, %{
          "prompt" => "Mein Hund bellt",
          "answer" => "Mein Hund bellt laut",
          "track" => "alltag"
        })

      {:ok, _foreign} =
        Study.create_card(other.id, %{
          "prompt" => "Fremder Hund",
          "answer" => "Fremd",
          "track" => "alltag"
        })

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Mission", "situation" => "Lage"})

      beer = Repo.get_by!(Card, external_id: "p-alltag-02-produce")
      {:ok, _} = Missions.add_card(profile.id, mission.id, beer.id)

      all = Missions.available_cards(profile.id, mission.id)
      assert Enum.map(all, & &1.prompt) |> Enum.sort() == ["Ask for the bill", "Mein Hund bellt"]
      assert Enum.any?(all, &(&1.id == own.id))
      refute Enum.any?(all, &(&1.id == beer.id))
      refute Enum.any?(all, &(&1.prompt == "Fremder Hund"))
      refute Enum.any?(all, &(&1.kind == :listen))

      assert Enum.map(Missions.available_cards(profile.id, mission.id, "rechnung"), & &1.prompt) ==
               ["Ask for the bill"]

      assert Enum.map(Missions.available_cards(profile.id, mission.id, "hund"), & &1.prompt) ==
               ["Mein Hund bellt"]
    end
  end

  describe "checklist" do
    test "adds trimmed items, toggles and deletes with profile scoping", %{profile: profile} do
      other = profile_fixture(%{name: "Andere"})

      {:ok, mission} =
        Missions.create_mission(profile.id, %{"title" => "Termin", "situation" => "Behörde"})

      assert {:ok, item} = Missions.add_checklist_item(profile.id, mission.id, "  Pass  ")
      assert item.label == "Pass"
      assert item.done == false
      assert item.position == 0

      assert {:ok, second} = Missions.add_checklist_item(profile.id, mission.id, "Foto")
      assert second.position == 1

      assert {:error, %Ecto.Changeset{}} =
               Missions.add_checklist_item(profile.id, mission.id, "   ")

      assert {:ok, toggled} = Missions.toggle_checklist_item(profile.id, mission.id, item.id)
      assert toggled.done == true

      assert {:ok, toggled_off} = Missions.toggle_checklist_item(profile.id, mission.id, item.id)
      assert toggled_off.done == false

      assert {:error, :not_found} = Missions.toggle_checklist_item(other.id, mission.id, item.id)
      assert :ok = Missions.delete_checklist_item(profile.id, mission.id, second.id)

      assert [%ChecklistItem{id: id}] =
               Missions.get_mission(profile.id, mission.id).checklist_items

      assert id == item.id
      assert :ok = Missions.delete_checklist_item(profile.id, mission.id, second.id)
    end
  end
end
