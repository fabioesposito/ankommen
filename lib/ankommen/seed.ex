defmodule Ankommen.Seed do
  @moduledoc "Loads, expands and validates scenario seed content."

  alias Ankommen.{AnswerCheck, Study}

  @scenario_order [:nachbarn, :alltag, :behoerde, :arbeit]
  @scenario_ids Enum.map(@scenario_order, &Atom.to_string/1)
  @types ~w(noun verb adjective adverb function phrase)
  @kinds ~w(recognize produce cloze listen speak understand)
  @item_types ~w(phrase vocab)
  @tracks ~w(wortschatz arbeit alltag behoerde sprache)
  @counts %{"alltag" => %{phrases: 48, words: 68}}

  def scenario_order, do: @scenario_order

  defp seed_dir, do: Path.join(:code.priv_dir(:ankommen), "seed")

  def load_scenarios(root \\ seed_dir()) do
    root
    |> Path.join("scenarios/*.json")
    |> Path.wildcard()
    |> Enum.map(fn file -> file |> File.read!() |> Jason.decode!() end)
    |> Enum.sort_by(fn scenario ->
      Enum.find_index(@scenario_order, &(Atom.to_string(&1) == scenario["id"])) || 99
    end)
  end

  def get_scenario(slug) when is_binary(slug) do
    Enum.find(load_scenarios(), &(&1["id"] == slug))
  end

  def get_scenario(_slug), do: nil

  def get_dialogue(id) when is_binary(id) do
    Enum.find_value(load_scenarios(), fn scenario ->
      case Enum.find(scenario["dialogues"] || [], &(&1["id"] == id)) do
        nil -> nil
        dialogue -> %{scenario: scenario, dialogue: dialogue}
      end
    end)
  end

  def get_dialogue(_id), do: nil

  def expand_phrase_item(item, scenario, week) do
    common = %{
      "week" => week,
      "track" => "wortschatz",
      "item_key" => item["id"],
      "example" => item["answer"],
      "explanation" => item["explanation"],
      "scenario" => scenario,
      "item_type" => "phrase"
    }

    produce =
      Map.merge(common, %{
        "id" => "#{item["id"]}-produce",
        "kind" => "produce",
        "prompt" => item["prompt"],
        "answer" => item["answer"]
      })

    speak = Map.merge(produce, %{"id" => "#{item["id"]}-speak", "kind" => "speak"})

    understand =
      Map.merge(common, %{
        "id" => "#{item["id"]}-understand",
        "kind" => "understand",
        "prompt" => "Höre zu und verstehe: Was bedeutet das?",
        "answer" => item["english"]
      })

    listen =
      Map.merge(common, %{
        "id" => "#{item["id"]}-listen",
        "kind" => "listen",
        "prompt" => "Höre und schreibe den Satz.",
        "answer" => item["answer"]
      })

    [produce, speak, understand, listen]
  end

  def expand_word_item(word, scenario, week) do
    common = %{
      "week" => week,
      "track" => "wortschatz",
      "item_key" => word["id"],
      "example" => word["example"],
      "explanation" => word["explanation"],
      "scenario" => scenario,
      "item_type" => "vocab"
    }

    produce =
      Map.merge(common, %{
        "id" => "#{word["id"]}-produce",
        "kind" => "produce",
        "prompt" => word["prompt"],
        "answer" => word["term"]
      })

    speak = Map.merge(produce, %{"id" => "#{word["id"]}-speak", "kind" => "speak"})

    listen =
      Map.merge(common, %{
        "id" => "#{word["id"]}-listen",
        "kind" => "listen",
        "prompt" => "Höre und schreibe den Satz.",
        "answer" => word["example"]
      })

    [produce, speak, listen]
  end

  def load_cards(root \\ seed_dir()) do
    scenarios = load_scenarios(root)
    validate_scenarios!(scenarios)

    scenarios
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {scenario, week} ->
      phrase_cards =
        Enum.flat_map(scenario["phrases"], &expand_phrase_item(&1, scenario["id"], week))

      word_cards =
        Enum.flat_map(scenario["words"], &expand_word_item(&1, scenario["id"], week))

      phrase_cards ++ word_cards
    end)
    |> tap(&validate_cards!/1)
  end

  def seed! do
    case Study.replace_seed(load_cards()) do
      {:ok, counts} -> counts
      {:error, reason} -> raise "Failed to import seed deck: #{inspect(reason)}"
    end
  end

  def validate_scenario!(scenario) when is_map(scenario) do
    slug = scenario["id"]

    unless slug in @scenario_ids do
      raise ArgumentError, "Invalid scenario: unknown scenario id #{inspect(slug)}"
    end

    assert_present!(scenario, ["id", "title", "subtitle", "description"], slug)
    validate_phrases!(slug, scenario["phrases"])
    validate_words!(slug, scenario["words"])
    validate_dialogues!(slug, scenario["dialogues"])
    :ok
  end

  def validate_scenarios!(scenarios) when is_list(scenarios) do
    ids = Enum.map(scenarios, & &1["id"])

    if ids != @scenario_ids do
      raise ArgumentError,
            "Invalid scenarios: expected 4 scenarios in order #{inspect(@scenario_ids)}, got #{inspect(ids)}"
    end

    Enum.each(scenarios, &validate_scenario!/1)

    ensure_unique!(Enum.flat_map(scenarios, & &1["phrases"]), "id", "phrase id")
    ensure_unique!(Enum.flat_map(scenarios, & &1["words"]), "id", "word id")
    ensure_unique!(Enum.flat_map(scenarios, & &1["dialogues"]), "id", "dialogue id")

    ensure_unique!(
      Enum.flat_map(scenarios, & &1["phrases"]) ++ Enum.flat_map(scenarios, & &1["words"]),
      "prompt",
      "prompt"
    )

    ensure_unique!(Enum.flat_map(scenarios, & &1["words"]), "term", "word term")
    :ok
  end

  def validate_cards!(cards) when is_list(cards) do
    ensure_unique!(cards, "id", "card id")

    for card <- cards do
      id = card["id"] || "unknown"

      assert_present!(
        card,
        ["id", "prompt", "answer", "track", "kind", "week", "scenario", "item_type", "item_key"],
        id
      )

      unless card["track"] in @tracks,
        do: raise(ArgumentError, "Invalid seed: #{id} invalid track")

      unless card["kind"] in @kinds, do: raise(ArgumentError, "Invalid seed: #{id} invalid kind")

      unless card["week"] in 1..12,
        do: raise(ArgumentError, "Invalid seed: #{id} invalid module/week")

      unless card["scenario"] in @scenario_ids,
        do: raise(ArgumentError, "Invalid seed: #{id} invalid scenario")

      unless card["item_type"] in @item_types,
        do: raise(ArgumentError, "Invalid seed: #{id} invalid item_type")
    end

    groups = Enum.group_by(cards, & &1["item_key"])

    Enum.each(groups, fn {item_key, item_cards} ->
      validate_item_group!(item_key, item_cards)
    end)

    prompt_groups =
      groups
      |> Enum.map(fn {_key, item_cards} ->
        Enum.find(item_cards, &(&1["kind"] == "produce"))["prompt"]
      end)
      |> Enum.frequencies()

    if Enum.any?(prompt_groups, fn {_prompt, count} -> count > 1 end) do
      raise ArgumentError, "Invalid seed: duplicate prompt across items"
    end

    :ok
  end

  defp validate_phrases!(slug, phrases) do
    expected = get_in(@counts, [slug, :phrases]) || 36

    unless is_list(phrases) and length(phrases) == expected do
      raise ArgumentError, "Invalid scenario #{slug}: expected #{expected} phrases"
    end

    for item <- phrases do
      id = item["id"] || "unknown"

      assert_present!(item, ["id", "prompt", "english", "answer", "explanation"], id)

      unless is_binary(id) and Regex.match?(~r/^p-#{slug}-\d{2}$/, id) do
        raise ArgumentError, "Invalid scenario #{slug}: bad phrase id #{inspect(id)}"
      end
    end

    ensure_unique!(phrases, "id", "phrase id within #{slug}")
    ensure_unique!(phrases, "prompt", "phrase prompt within #{slug}")
    ensure_unique!(phrases, "answer", "phrase answer within #{slug}")
  end

  defp validate_words!(slug, words) do
    expected = get_in(@counts, [slug, :words]) || 60

    unless is_list(words) and length(words) == expected do
      raise ArgumentError, "Invalid scenario #{slug}: expected #{expected} words"
    end

    for word <- words do
      id = word["id"] || "unknown"
      assert_present!(word, ["id", "type", "term", "prompt", "example", "explanation"], id)

      unless is_binary(id) and Regex.match?(~r/^w-#{slug}-\d{2}$/, id) do
        raise ArgumentError, "Invalid scenario #{slug}: bad word id #{inspect(id)}"
      end

      unless word["type"] in @types do
        raise ArgumentError, "Invalid scenario #{slug}: word #{id} invalid type"
      end

      if word["type"] == "noun" and
           not String.starts_with?(word["term"], ["der ", "die ", "das "]) do
        raise ArgumentError, "Invalid scenario #{slug}: noun #{id} needs an article"
      end

      if is_binary(word["example_form"]) and String.trim(word["example_form"]) == "" do
        raise ArgumentError, "Invalid scenario #{slug}: word #{id} blank example_form"
      end

      target = AnswerCheck.normalize(word["example_form"] || word["term"])
      example = AnswerCheck.normalize(word["example"])

      unless Regex.match?(~r/(^| )#{Regex.escape(target)}( |$)/u, example) do
        raise ArgumentError,
              "Invalid scenario #{slug}: word #{id} example must contain target form as words"
      end
    end

    ensure_unique!(words, "id", "word id within #{slug}")
    ensure_unique!(words, "term", "word term within #{slug}")
    ensure_unique!(words, "prompt", "word prompt within #{slug}")
  end

  defp validate_dialogues!(slug, dialogues) do
    unless is_list(dialogues) and length(dialogues) == 3 do
      raise ArgumentError, "Invalid scenario #{slug}: expected 3 dialogues"
    end

    for dialogue <- dialogues do
      id = dialogue["id"] || "unknown"
      assert_present!(dialogue, ["id", "title", "goal", "turns"], id)

      unless is_binary(id) and Regex.match?(~r/^d-#{slug}-\d{2}$/, id) do
        raise ArgumentError, "Invalid scenario #{slug}: bad dialogue id #{inspect(id)}"
      end

      turns = dialogue["turns"]

      unless is_list(turns) and length(turns) == 8 do
        raise ArgumentError, "Invalid scenario #{slug}: dialogue #{id} needs 8 turns"
      end

      Enum.with_index(turns)
      |> Enum.each(fn {turn, index} ->
        expected_role = if rem(index, 2) == 0, do: "partner", else: "you"
        turn_id = "#{id} turn #{index + 1}"

        unless turn["role"] == expected_role do
          raise ArgumentError,
                "Invalid scenario #{slug}: dialogue #{turn_id} roles must alternate starting with partner"
        end

        if expected_role == "partner" do
          assert_present!(turn, ["de", "en"], turn_id)
        else
          assert_present!(turn, ["cue", "de", "en"], turn_id)
        end
      end)
    end

    ensure_unique!(dialogues, "id", "dialogue id within #{slug}")
  end

  defp validate_item_group!(item_key, item_cards) do
    item_type = hd(item_cards)["item_type"]

    if Enum.any?(item_cards, &(&1["item_type"] != item_type)) or
         Enum.any?(item_cards, &(&1["scenario"] != hd(item_cards)["scenario"])) or
         Enum.any?(item_cards, &(&1["week"] != hd(item_cards)["week"])) do
      raise ArgumentError, "Invalid seed: item #{item_key} cards have inconsistent metadata"
    end

    kinds = item_cards |> Enum.map(& &1["kind"]) |> Enum.sort()

    case item_type do
      "phrase" ->
        if kinds != ["listen", "produce", "speak", "understand"] do
          raise ArgumentError, "Invalid seed: phrase item #{item_key} must have exactly 4 kinds"
        end

        produce = Enum.find(item_cards, &(&1["kind"] == "produce"))
        speak = Enum.find(item_cards, &(&1["kind"] == "speak"))
        understand = Enum.find(item_cards, &(&1["kind"] == "understand"))
        listen = Enum.find(item_cards, &(&1["kind"] == "listen"))

        if produce["prompt"] != speak["prompt"] or produce["answer"] != speak["answer"] do
          raise ArgumentError, "Invalid seed: phrase item #{item_key} produce/speak mismatch"
        end

        if understand["example"] != produce["answer"] or
             String.trim(understand["answer"]) == "" do
          raise ArgumentError, "Invalid seed: phrase item #{item_key} understand mismatch"
        end

        if listen["answer"] != listen["example"] or listen["answer"] != produce["answer"] do
          raise ArgumentError, "Invalid seed: phrase item #{item_key} listen mismatch"
        end

      "vocab" ->
        if kinds != ["listen", "produce", "speak"] do
          raise ArgumentError, "Invalid seed: word item #{item_key} must have exactly 3 kinds"
        end

        produce = Enum.find(item_cards, &(&1["kind"] == "produce"))
        speak = Enum.find(item_cards, &(&1["kind"] == "speak"))
        listen = Enum.find(item_cards, &(&1["kind"] == "listen"))

        if produce["prompt"] != speak["prompt"] or produce["answer"] != speak["answer"] do
          raise ArgumentError, "Invalid seed: word item #{item_key} produce/speak mismatch"
        end

        if listen["answer"] != listen["example"] do
          raise ArgumentError, "Invalid seed: word item #{item_key} listen mismatch"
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
end
