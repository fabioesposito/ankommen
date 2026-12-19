defmodule GermanB1.Seed do
  @moduledoc "Loads, expands and validates seed content files."

  alias GermanB1.{AnswerCheck, Grammar}

  @seed_dir Path.join(:code.priv_dir(:german_b1), "seed")

  @types ~w(noun verb adjective adverb function phrase)
  @tracks ~w(wortschatz arbeit alltag behoerde sprache)
  @kinds ~w(recognize produce cloze listen speak)
  @module_counts Map.new(for m <- 1..12, do: {m, if(m <= 8, do: 167, else: 166)})

  def load_cards do
    week_cards =
      @seed_dir
      |> Path.join("week_*.json")
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.flat_map(&read_json_list/1)

    grammar_cards =
      case File.exists?(Path.join(@seed_dir, "grammar_cards.json")) do
        true -> Path.join(@seed_dir, "grammar_cards.json") |> read_json_list()
        false -> []
      end

    vocab_items =
      @seed_dir
      |> Path.join("vocab/module_*.json")
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.flat_map(&read_json_list/1)

    validate_vocab_items!(vocab_items, check_counts: true)
    cards = week_cards ++ grammar_cards ++ Enum.flat_map(vocab_items, &expand_vocab_item/1)
    validate_cards!(cards)
    cards
  end

  def expand_vocab_item(item) do
    id = item["id"]

    common = %{
      "week" => item["module"],
      "track" => "wortschatz",
      "item_key" => id,
      "example" => item["example"],
      "explanation" => item["explanation"]
    }

    produce =
      Map.merge(common, %{
        "id" => "#{id}-produce",
        "kind" => "produce",
        "prompt" => item["prompt"],
        "answer" => item["term"]
      })

    speak = Map.merge(produce, %{"id" => "#{id}-speak", "kind" => "speak"})

    listen =
      Map.merge(common, %{
        "id" => "#{id}-listen",
        "kind" => "listen",
        "prompt" => "Höre und schreibe den Satz.",
        "answer" => item["example"]
      })

    [produce, speak, listen]
  end

  def validate_vocab_items!(items, opts \\ []) do
    ensure_unique!(items, "id", "id")
    ensure_unique!(items, "term", "term")
    ensure_unique!(items, "prompt", "prompt")

    for item <- items do
      id = item["id"] || "unknown"

      assert_present!(
        item,
        ["id", "module", "type", "term", "prompt", "example", "explanation"],
        id
      )

      unless is_binary(id) and Regex.match?(~r/^v\d{4}$/, id) do
        raise ArgumentError, "Invalid seed: bad item id #{inspect(id)}"
      end

      unless item["module"] in 1..12 do
        raise ArgumentError, "Invalid seed: #{id} has invalid module #{inspect(item["module"])}"
      end

      unless item["type"] in @types do
        raise ArgumentError, "Invalid seed: #{id} has invalid type #{inspect(item["type"])}"
      end

      if item["type"] == "noun" and
           not String.starts_with?(item["term"], ["der ", "die ", "das "]) do
        raise ArgumentError, "Invalid seed: noun #{id} needs an article"
      end

      if is_binary(item["example_form"]) and String.trim(item["example_form"]) == "" do
        raise ArgumentError, "Invalid seed: #{id} has blank example_form"
      end

      target = AnswerCheck.normalize(item["example_form"] || item["term"])
      example = AnswerCheck.normalize(item["example"])

      unless Regex.match?(~r/(^| )#{Regex.escape(target)}( |$)/u, example) do
        raise ArgumentError,
              "Invalid seed: #{id} example must contain target form #{(item["example_form"] || item["term"]) |> inspect()}"
      end
    end

    if opts[:check_counts] do
      counts = Enum.frequencies_by(items, & &1["module"])

      for {module, expected} <- @module_counts do
        if Map.get(counts, module, 0) != expected do
          raise ArgumentError,
                "Invalid seed: module #{module} has #{Map.get(counts, module, 0)} items, expected #{expected}"
        end
      end
    end

    :ok
  end

  def validate_cards!(cards) when is_list(cards) do
    ensure_unique!(cards, "id", "card id")

    for card <- cards do
      id = card["id"] || "unknown"
      assert_present!(card, ["id", "prompt", "answer", "track", "kind", "week"], id)

      unless card["track"] in @tracks do
        raise ArgumentError, "Invalid seed: #{id} invalid track"
      end

      unless card["kind"] in @kinds do
        raise ArgumentError, "Invalid seed: #{id} invalid kind"
      end

      unless card["week"] in 1..12 do
        raise ArgumentError, "Invalid seed: #{id} invalid module/week"
      end

      validate_cloze!(card, id)

      if topic = card["grammar_topic"] do
        case Grammar.get(topic) do
          nil ->
            raise ArgumentError, "Invalid seed: #{id} unknown grammar_topic #{topic}"

          grammar_topic ->
            if card["track"] != "sprache" do
              raise ArgumentError, "Invalid seed: #{id} grammar card must use track sprache"
            end

            if card["week"] != grammar_topic["module"] do
              raise ArgumentError,
                    "Invalid seed: #{id} module #{card["week"]} does not match topic module #{grammar_topic["module"]}"
            end
        end
      end
    end

    validate_items!(cards)
    validate_prompts!(cards)
    :ok
  end

  defp validate_items!(cards) do
    cards
    |> Enum.filter(&is_binary(&1["item_key"]))
    |> Enum.group_by(& &1["item_key"])
    |> Enum.each(fn {item_key, item_cards} ->
      kinds = item_cards |> Enum.map(& &1["kind"]) |> Enum.sort()

      if kinds != ["listen", "produce", "speak"] do
        raise ArgumentError,
              "Invalid seed: item #{item_key} must have produce, speak and listen cards"
      end

      if Enum.any?(item_cards, &(&1["track"] != "wortschatz")) do
        raise ArgumentError, "Invalid seed: item #{item_key} cards must use track wortschatz"
      end

      produce = Enum.find(item_cards, &(&1["kind"] == "produce"))
      speak = Enum.find(item_cards, &(&1["kind"] == "speak"))
      listen = Enum.find(item_cards, &(&1["kind"] == "listen"))

      if produce["prompt"] != speak["prompt"] or produce["answer"] != speak["answer"] do
        raise ArgumentError, "Invalid seed: item #{item_key} produce/speak mismatch"
      end

      if listen["answer"] != listen["example"] do
        raise ArgumentError, "Invalid seed: item #{item_key} listen answer must equal example"
      end
    end)
  end

  defp validate_prompts!(cards) do
    item_cards = Enum.filter(cards, &is_binary(&1["item_key"]))
    other_cards = Enum.reject(cards, &is_binary(&1["item_key"]))
    # listen cards all share one instructional prompt; produce/speak share their item prompt.
    item_prompts =
      item_cards
      |> Enum.reject(&(&1["kind"] == "listen"))
      |> Enum.map(&{&1["prompt"], &1["item_key"]})
      |> Enum.uniq()
      |> Enum.group_by(fn {prompt, _item_key} -> prompt end)

    if Enum.any?(item_prompts, fn {_prompt, entries} -> length(entries) > 1 end) do
      raise ArgumentError, "Invalid seed: duplicate prompt across vocabulary items"
    end

    other_prompts = for card <- other_cards, card["kind"] != "listen", do: card["prompt"]

    if length(Enum.uniq(other_prompts)) != length(other_prompts) do
      raise ArgumentError, "Invalid seed: duplicate prompt across seed cards"
    end

    if not MapSet.disjoint?(MapSet.new(Map.keys(item_prompts)), MapSet.new(other_prompts)) do
      raise ArgumentError, "Invalid seed: duplicate prompt across vocabulary and other cards"
    end
  end

  defp validate_cloze!(card, id) do
    prompt = card["prompt"]
    answer = card["answer"]

    if String.contains?(answer, "___") do
      raise ArgumentError, "Invalid seed: #{id} answer contains cloze blank"
    end

    case card["kind"] do
      "cloze" ->
        if length(String.split(prompt, "___")) != 2 do
          raise ArgumentError, "Invalid seed: #{id} cloze prompt must have exactly one ___"
        end

      _ ->
        if String.contains?(prompt, "___") do
          raise ArgumentError, "Invalid seed: #{id} non-cloze prompt contains ___"
        end
    end
  end

  defp ensure_unique!(records, field, label) do
    values = records |> Enum.map(& &1[field]) |> Enum.reject(&is_nil/1)

    if length(Enum.uniq(values)) != length(values) do
      raise ArgumentError, "Invalid seed: duplicate #{label}"
    end
  end

  defp assert_present!(map, fields, id) do
    for field <- fields do
      value = map[field]

      if is_nil(value) or (is_binary(value) and String.trim(value) == "") do
        raise ArgumentError, "Invalid seed: #{id} missing #{field}"
      end
    end
  end

  defp read_json_list(file) do
    file
    |> File.read!()
    |> Jason.decode!()
  end
end
