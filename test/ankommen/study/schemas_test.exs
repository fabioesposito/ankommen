defmodule Ankommen.Study.SchemasTest do
  use Ankommen.DataCase, async: false

  alias Ankommen.Study.{Card, Setting}

  describe "Card.custom_changeset/2" do
    test "rejects a whitespace-only prompt" do
      changeset =
        Card.custom_changeset(
          %Card{track: :arbeit, kind: :produce, week: 0, source: :user, position: 0},
          %{"prompt" => "  ", "answer" => "x"}
        )

      refute changeset.valid?
      assert {"can't be blank", _} = changeset.errors[:prompt]
    end

    test "trims strings and converts blank optional fields to nil" do
      changeset =
        Card.custom_changeset(
          %Card{track: :arbeit, kind: :produce, week: 0, source: :user, position: 0},
          %{
            "prompt" => "  Guten Morgen  ",
            "answer" => " Good morning ",
            "example" => "   ",
            "explanation" => ""
          }
        )

      assert changeset.valid?
      assert Ecto.Changeset.get_change(changeset, :prompt) == "Guten Morgen"
      assert Ecto.Changeset.get_change(changeset, :answer) == "Good morning"
      assert Ecto.Changeset.get_change(changeset, :example) == nil
      assert Ecto.Changeset.get_change(changeset, :explanation) == nil
    end
  end

  test "migrated schema has new card columns and no target_date" do
    card_columns =
      Repo.query!("PRAGMA table_info(cards)", []).rows |> Enum.map(&Enum.at(&1, 1))

    assert "item_key" in card_columns
    assert "scenario" in card_columns
    assert "item_type" in card_columns
    assert "profile_id" in card_columns
    refute "grammar_topic" in card_columns

    setting_columns =
      Repo.query!("PRAGMA table_info(settings)", []).rows |> Enum.map(&Enum.at(&1, 1))

    refute "target_date" in setting_columns
    assert "start_date" in setting_columns
    assert "profile_id" in setting_columns

    for table <- ~w(card_states reviews) do
      columns =
        Repo.query!("PRAGMA table_info(#{table})", []).rows |> Enum.map(&Enum.at(&1, 1))

      assert "profile_id" in columns
    end

    assert Repo.query!(
             "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'profiles'",
             []
           ).rows == [["profiles"]]
  end

  describe "Setting.changeset/2" do
    test "rejects new_per_day outside 0..50" do
      base = %Setting{profile_id: 1, start_date: ~D[2026-12-19]}

      refute Setting.changeset(base, %{"new_per_day" => -1}).valid?
      refute Setting.changeset(base, %{"new_per_day" => 51}).valid?
    end

    test "accepts boundary values 0, 10 and 50" do
      base = %Setting{profile_id: 1, start_date: ~D[2026-12-19]}

      for value <- [0, 10, 50] do
        assert Setting.changeset(base, %{"new_per_day" => value}).valid?
      end
    end
  end
end
