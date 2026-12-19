defmodule GermanB1.ProfilesTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Profiles, Study}
  alias GermanB1.Study.{Card, CardState, Setting}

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

  test "create_profile/1 creates profile, default settings and a new state per seed card" do
    {:ok, _} = Study.import_seed([seed_card("w01-arbeit-01"), seed_card("w01-arbeit-02")])

    {:ok, profile} = Profiles.create_profile(%{"name" => "  Fabio  "})

    assert profile.name == "Fabio"

    setting = Repo.get_by!(Setting, profile_id: profile.id)
    assert setting.new_per_day == 10
    assert setting.start_date == Date.utc_today()

    card_ids = Repo.all(from c in Card, order_by: c.id, select: c.id)

    states =
      Repo.all(
        from s in CardState, where: s.profile_id == ^profile.id, order_by: s.card_id, select: s
      )

    assert length(states) == 2
    assert Enum.map(states, & &1.card_id) == card_ids
    assert Enum.all?(states, &(&1.state == :new))
  end

  test "create_profile/1 rejects blank, whitespace and long names" do
    for name <- ["", "   ", String.duplicate("a", 41)] do
      assert {:error, changeset} = Profiles.create_profile(%{"name" => name})
      assert changeset.errors[:name]
    end

    assert Repo.aggregate(GermanB1.Profiles.Profile, :count, :id) == 0

    assert {:ok, profile} = Profiles.create_profile(%{"name" => String.duplicate("a", 40)})
    assert String.length(profile.name) == 40
  end

  test "list_profiles/0 orders by creation and update_profile/2 renames" do
    {:ok, first} = Profiles.create_profile(%{"name" => "Fabio"})
    {:ok, _second} = Profiles.create_profile(%{"name" => "Anna"})

    assert Enum.map(Profiles.list_profiles(), & &1.name) == ["Fabio", "Anna"]

    assert {:ok, renamed} = Profiles.update_profile(first, %{"name" => "Neu"})
    assert renamed.name == "Neu"
    assert Repo.get!(GermanB1.Profiles.Profile, first.id).name == "Neu"
  end

  test "get_profile/1 accepts integer and integer string and returns nil otherwise" do
    {:ok, profile} = Profiles.create_profile(%{"name" => "Fabio"})

    assert Profiles.get_profile(profile.id).id == profile.id
    assert Profiles.get_profile(Integer.to_string(profile.id)).id == profile.id
    assert Profiles.get_profile("abc") == nil
    assert Profiles.get_profile("1x") == nil
    assert Profiles.get_profile(0) == nil
    assert Profiles.get_profile(nil) == nil
  end
end
