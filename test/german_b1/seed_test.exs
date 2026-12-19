defmodule GermanB1.SeedTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Repo, Seed, Study}
  alias GermanB1.Study.{Card, CardState}

  @item %{
    "id" => "v0001",
    "module" => 1,
    "type" => "noun",
    "term" => "die Frist",
    "prompt" => "the deadline",
    "example" => "Die Frist läuft am Freitag ab.",
    "explanation" => "die Frist, -en"
  }

  test "expands a vocabulary item into produce, speak and listen cards" do
    assert [produce, speak, listen] = Seed.expand_vocab_item(@item)

    for {card, kind} <- [{produce, "produce"}, {speak, "speak"}, {listen, "listen"}] do
      assert card["id"] == "v0001-#{kind}"
      assert card["week"] == 1
      assert card["track"] == "wortschatz"
      assert card["kind"] == kind
      assert card["item_key"] == "v0001"
      assert card["example"] == "Die Frist läuft am Freitag ab."
      assert card["explanation"] == "die Frist, -en"
    end

    assert produce["prompt"] == "the deadline"
    assert produce["answer"] == "die Frist"
    assert speak["prompt"] == "the deadline"
    assert speak["answer"] == "die Frist"
    assert listen["prompt"] == "Höre und schreibe den Satz."
    assert listen["answer"] == "Die Frist läuft am Freitag ab."
  end

  test "importing expanded cards creates states and is idempotent" do
    cards = Seed.expand_vocab_item(@item)

    assert {:ok, %{inserted: 3, updated: 0, total: 3}} = Study.import_seed(cards)
    assert Repo.aggregate(Card, :count, :id) == 3
    assert Repo.aggregate(CardState, :count, :id) == 3
    assert Enum.all?(Repo.all(Card), &(&1.track == :wortschatz))
    assert Enum.all?(Repo.all(Card), &(&1.item_key == "v0001"))

    assert {:ok, %{inserted: 0, updated: 3, total: 3}} = Study.import_seed(cards)
  end

  test "load_cards/0 includes legacy cards and unique ids" do
    cards = Seed.load_cards()

    assert Enum.any?(cards, &(&1["id"] == "w01-arbeit-01"))
    ids = Enum.map(cards, & &1["id"])
    assert length(ids) == length(Enum.uniq(ids))
  end

  describe "seed validation" do
    test "validate_vocab_items!/2 accepts a valid item and rejects malformed ones" do
      assert :ok = Seed.validate_vocab_items!([@item])

      assert_raise ArgumentError, ~r/duplicate term/, fn ->
        Seed.validate_vocab_items!([@item, %{@item | "id" => "v0002"}])
      end

      assert_raise ArgumentError, ~r/duplicate id/, fn ->
        Seed.validate_vocab_items!([
          @item,
          %{
            @item
            | "term" => "der Termin",
              "prompt" => "the appointment",
              "example" => "Der Termin ist morgen."
          }
        ])
      end

      assert_raise ArgumentError, ~r/duplicate prompt/, fn ->
        Seed.validate_vocab_items!([@item, %{@item | "id" => "v0002", "term" => "der Termin"}])
      end

      assert_raise ArgumentError, ~r/article/, fn ->
        Seed.validate_vocab_items!([%{@item | "term" => "Frist"}])
      end

      assert_raise ArgumentError, ~r/example must contain target/, fn ->
        Seed.validate_vocab_items!([%{@item | "example" => "Der Termin ist morgen."}])
      end

      inflected = %{
        @item
        | "id" => "v0002",
          "term" => "abstimmen",
          "prompt" => "to vote",
          "example" => "Wir stimmen morgen über den Antrag ab.",
          "explanation" => "stimmt ab, hat abgestimmt",
          "type" => "verb"
      }

      assert :ok = Seed.validate_vocab_items!([Map.put(inflected, "example_form", "stimmen")])
    end

    test "validate_cards!/1 rejects malformed cards, duplicates and bad grammar references" do
      valid = Seed.expand_vocab_item(@item)
      assert :ok = Seed.validate_cards!(valid)

      assert_raise ArgumentError, ~r/duplicate card id/, fn ->
        Seed.validate_cards!(valid ++ [hd(valid)])
      end

      broken_cloze = %{
        "id" => "g-perfekt-01",
        "week" => 2,
        "track" => "sprache",
        "kind" => "cloze",
        "grammar_topic" => "perfekt",
        "prompt" => "Ich ___ das gemacht.",
        "answer" => "habe",
        "example" => "Ich habe das gemacht.",
        "explanation" => "Perfekt",
        "item_key" => nil
      }

      assert_raise ArgumentError, ~r/cloze/, fn ->
        Seed.validate_cards!(valid ++ [%{broken_cloze | "prompt" => "Ich das gemacht."}])
      end

      assert_raise ArgumentError, ~r/grammar_topic/, fn ->
        Seed.validate_cards!(valid ++ [%{broken_cloze | "grammar_topic" => "unknown"}])
      end

      assert_raise ArgumentError, ~r/module/, fn ->
        Seed.validate_cards!(valid ++ [%{broken_cloze | "week" => 3}])
      end

      other_prompt = %{
        @item
        | "id" => "v0002",
          "term" => "der Termin",
          "prompt" => @item["prompt"],
          "example" => "Der Termin ist morgen."
      }

      assert_raise ArgumentError, ~r/duplicate prompt/, fn ->
        Seed.validate_cards!(
          Seed.expand_vocab_item(@item) ++ Seed.expand_vocab_item(other_prompt)
        )
      end
    end
  end
end
