defmodule GermanB1.Study.SchemasTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.Study.{Card, Setting}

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

  describe "Setting.changeset/2" do
    test "rejects new_per_day outside 0..10" do
      base = %Setting{start_date: ~D[2026-12-19], target_date: ~D[2027-03-19]}

      refute Setting.changeset(base, %{"new_per_day" => -1}).valid?
      refute Setting.changeset(base, %{"new_per_day" => 11}).valid?
    end

    test "accepts boundary values 0, 5 and 10" do
      base = %Setting{start_date: ~D[2026-12-19], target_date: ~D[2027-03-19]}

      for value <- [0, 5, 10] do
        assert Setting.changeset(base, %{"new_per_day" => value}).valid?
      end
    end
  end
end
