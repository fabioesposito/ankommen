defmodule GermanB1.GrammarContentTest do
  use ExUnit.Case, async: true

  alias GermanB1.Grammar

  @seed_dir Path.expand("priv/seed", File.cwd!())

  defp load_cards do
    @seed_dir |> Path.join("grammar_cards.json") |> File.read!() |> Jason.decode!()
  end

  defp legacy_prompts do
    @seed_dir
    |> Path.join("week_*.json")
    |> Path.wildcard()
    |> Enum.sort()
    |> Enum.flat_map(fn file ->
      file |> File.read!() |> Jason.decode!() |> Enum.map(& &1["prompt"])
    end)
  end

  test "grammar exercise cards are valid, tagged and unique" do
    cards = load_cards()
    topics = Map.new(Grammar.topics(), &{&1["id"], &1})
    topic_ids = Map.keys(topics)

    assert is_list(cards)
    assert length(cards) in 280..350

    ids = Enum.map(cards, & &1["id"])
    assert length(Enum.uniq(ids)) == length(ids)

    prompts = Enum.map(cards, & &1["prompt"])
    assert length(Enum.uniq(prompts)) == length(prompts)
    assert MapSet.disjoint?(MapSet.new(prompts), MapSet.new(legacy_prompts()))

    for card <- cards do
      assert card["id"] =~ ~r/^g-[a-z0-9_]+-\d{2}$/
      assert card["grammar_topic"] in topic_ids
      assert topics[card["grammar_topic"]]["module"] == card["week"]
      assert card["track"] == "sprache"
      assert card["kind"] in ["cloze", "produce", "recognize"]

      for field <- ["prompt", "answer", "example", "explanation"] do
        assert is_binary(card[field]) and String.trim(card[field]) != "",
               "#{card["id"]}: #{field} missing"
      end

      case card["kind"] do
        "cloze" -> assert length(String.split(card["prompt"], "___")) == 2
        _ -> refute card["prompt"] =~ "___"
      end

      refute card["answer"] =~ "___"
    end

    counts = Enum.frequencies_by(cards, & &1["grammar_topic"])

    for topic_id <- topic_ids do
      assert counts[topic_id] in 8..10, "#{topic_id} should have 8..10 cards"
    end

    assert Map.keys(counts) |> Enum.sort() == Enum.sort(topic_ids)
  end
end
