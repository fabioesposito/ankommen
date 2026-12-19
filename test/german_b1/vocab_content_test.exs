defmodule GermanB1.VocabContentTest do
  use ExUnit.Case, async: true

  alias GermanB1.AnswerCheck

  @seed_dir Path.expand("priv/seed/vocab", File.cwd!())
  @types ["noun", "verb", "adjective", "adverb", "function", "phrase"]

  defp load_module(n) do
    path = Path.join(@seed_dir, "module_#{String.pad_leading(Integer.to_string(n), 2, "0")}.json")
    assert File.exists?(path), "missing #{path}"
    path |> File.read!() |> Jason.decode!()
  end

  defp validate_item!(item, module) do
    context = "module #{module}: #{inspect(item["id"])}"

    assert item["id"] =~ ~r/^v\d{4}$/, "#{context}: bad id"
    assert item["module"] == module, "#{context}: wrong module"
    assert item["type"] in @types, "#{context}: bad type"

    for field <- ["term", "prompt", "example", "explanation"] do
      value = item[field]

      assert is_binary(value) and String.trim(value) != "",
             "#{context}: #{field} must be non-empty"
    end

    if item["type"] == "noun" do
      assert String.starts_with?(item["term"], ["der ", "die ", "das "]),
             "#{context}: noun term needs an article"
    end

    if is_binary(item["example_form"]) do
      assert String.trim(item["example_form"]) != "", "#{context}: blank example_form"
    end

    target = AnswerCheck.normalize(item["example_form"] || item["term"])
    example = AnswerCheck.normalize(item["example"])

    assert Regex.match?(~r/(^| )#{Regex.escape(target)}( |$)/u, example),
           "#{context}: example must contain target form #{inspect(item["example_form"] || item["term"])} as words"

    case item["type"] do
      "noun" ->
        assert String.contains?(item["explanation"], ",") or
                 Regex.match?(~r/plural/i, item["explanation"]),
               "#{context}: noun explanation must include plural info"

      "verb" ->
        assert Regex.match?(
                 ~r/,\s.*\b(hat|ist|sind|bin|bist|haben|habe|habt)\s/u,
                 item["explanation"]
               ),
               "#{context}: verb explanation must include finite/Perfekt forms"

      _ ->
        :ok
    end

    refute item["type"] == "noun" and item["explanation"] == "Redemittel",
           "#{context}: Redemittel entries should be typed phrase"

    refute item["type"] == "verb" and item["explanation"] in ["Redemittel", "Adjektiv"],
           "#{context}: non-verb entry typed verb"

    refute item["type"] == "adjective" and
             Regex.match?(~r/^(.*\()?Adverb(\/.*)?\)?$/u, item["explanation"]),
           "#{context}: adverb typed adjective"

    refute item["type"] == "adverb" and
             Regex.match?(~r/^(.*\()?Adjektiv(\/.*)?\)?$/u, item["explanation"]),
           "#{context}: adjective typed adverb"
  end

  defp assert_batch(modules, counts, id_ranges) do
    all_items =
      modules
      |> Enum.flat_map(fn module ->
        items = load_module(module)
        {first_id, last_id} = id_ranges[module]

        assert length(items) == counts[module],
               "module #{module}: expected #{counts[module]} items, got #{length(items)}"

        expected_ids =
          Enum.map(first_id..last_id, fn id ->
            "v" <> String.pad_leading(Integer.to_string(id), 4, "0")
          end)

        assert Enum.map(items, & &1["id"]) == expected_ids

        Enum.each(items, &validate_item!(&1, module))

        terms = Enum.map(items, & &1["term"])
        assert length(Enum.uniq(terms)) == length(terms), "duplicate terms in module #{module}"
        items
      end)

    ids = Enum.map(all_items, & &1["id"])
    terms = Enum.map(all_items, & &1["term"])
    assert length(Enum.uniq(ids)) == length(ids)
    assert length(Enum.uniq(terms)) == length(terms)
  end

  test "vocabulary modules 1–3 are valid and complete" do
    assert_batch(
      [1, 2, 3],
      %{1 => 167, 2 => 167, 3 => 167},
      %{1 => {1, 167}, 2 => {168, 334}, 3 => {335, 501}}
    )

    assert Enum.any?(load_module(1), &(&1["type"] == "noun"))
  end

  test "vocabulary modules 4–6 are valid and complete" do
    assert_batch(
      [4, 5, 6],
      %{4 => 167, 5 => 167, 6 => 167},
      %{4 => {502, 668}, 5 => {669, 835}, 6 => {836, 1002}}
    )
  end

  test "vocabulary modules 7–9 are valid and complete" do
    assert_batch(
      [7, 8, 9],
      %{7 => 167, 8 => 167, 9 => 166},
      %{7 => {1003, 1169}, 8 => {1170, 1336}, 9 => {1337, 1502}}
    )
  end

  test "vocabulary modules 10–12 are valid and complete" do
    assert_batch(
      [10, 11, 12],
      %{10 => 166, 11 => 166, 12 => 166},
      %{10 => {1503, 1668}, 11 => {1669, 1834}, 12 => {1835, 2000}}
    )
  end

  test "full vocabulary deck has 2000 unique items and expands to 6000 cards" do
    items =
      for module <- 1..12 do
        load_module(module)
      end
      |> List.flatten()

    assert length(items) == 2_000

    assert Enum.map(items, & &1["id"]) ==
             for(i <- 1..2000, do: "v" <> String.pad_leading(Integer.to_string(i), 4, "0"))

    terms = Enum.map(items, & &1["term"])
    assert length(Enum.uniq(terms)) == 2_000

    prompts = Enum.map(items, & &1["prompt"])
    assert length(Enum.uniq(prompts)) == 2_000

    expanded = Enum.flat_map(items, &GermanB1.Seed.expand_vocab_item/1)
    assert length(expanded) == 6_000
    assert length(Enum.uniq(Enum.map(expanded, & &1["id"]))) == 6_000

    for item <- items do
      [produce, speak, listen] = GermanB1.Seed.expand_vocab_item(item)
      assert produce["item_key"] == speak["item_key"] and speak["item_key"] == listen["item_key"]
      assert listen["answer"] == item["example"]
    end

    cards = GermanB1.Seed.load_cards()
    ids = Enum.map(cards, & &1["id"])
    assert length(Enum.uniq(ids)) == length(ids)
    assert Enum.count(cards, &(&1["track"] == "wortschatz")) == 6_000
    assert Enum.count(cards, &String.starts_with?(&1["id"], "w")) == 300
    assert Enum.count(cards, &String.starts_with?(&1["id"], "g-")) == length(load_grammar_cards())
  end

  defp load_grammar_cards do
    Path.expand("priv/seed/grammar_cards.json", File.cwd!()) |> File.read!() |> Jason.decode!()
  end
end
