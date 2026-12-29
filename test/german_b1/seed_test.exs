defmodule GermanB1.SeedTest do
  use GermanB1.DataCase, async: false

  import GermanB1.Fixtures

  alias GermanB1.{Repo, Seed, Study}
  alias GermanB1.Study.{Card, CardState}

  setup do
    {:ok, profile: profile_fixture()}
  end

  test "old exam deck seed files and grammar module are gone" do
    for path <- [
          "priv/seed/week_01.json",
          "priv/seed/vocab/module_01.json",
          "priv/seed/grammar_topics.json",
          "priv/seed/grammar_cards.json",
          "lib/german_b1/grammar.ex",
          "lib/german_b1_web/live/grammar_live.ex"
        ] do
      refute File.exists?(Path.expand(path, File.cwd!())), "#{path} should be deleted"
    end

    assert Code.ensure_loaded?(GermanB1.Study)
    refute Code.ensure_loaded?(GermanB1.Grammar)
  end

  defp pad(n), do: String.pad_leading(Integer.to_string(n), 2, "0")

  defp phrase_item(slug, i) do
    %{
      "id" => "p-#{slug}-#{pad(i)}",
      "prompt" => "Say sentence #{slug} #{i}",
      "english" => "Sentence meaning #{slug} #{i}",
      "answer" => "Deutscher Satz #{slug} #{i}.",
      "explanation" => "Notiz #{slug} #{i}"
    }
  end

  defp word_item(slug, i) do
    %{
      "id" => "w-#{slug}-#{pad(i)}",
      "type" => "noun",
      "term" => "die Sache #{slug}#{i}",
      "prompt" => "the thing #{slug} #{i}",
      "example" => "Die Sache #{slug}#{i} ist gut.",
      "explanation" => "die Sache, -n"
    }
  end

  defp dialogue_turn(role, slug, i, turn) do
    base = %{
      "role" => role,
      "de" => "Turn #{slug} #{i} #{turn}",
      "en" => "Turn translation #{slug} #{i} #{turn}"
    }

    if role == "you", do: Map.put(base, "cue", "Cue #{slug} #{i} #{turn}"), else: base
  end

  defp dialogue(slug, i) do
    turns =
      for turn <- 1..8 do
        role = if rem(turn, 2) == 1, do: "partner", else: "you"
        dialogue_turn(role, slug, i, turn)
      end

    %{
      "id" => "d-#{slug}-#{pad(i)}",
      "title" => "Dialog #{slug} #{i}",
      "goal" => "Goal #{slug} #{i}",
      "turns" => turns
    }
  end

  defp scenario(slug) do
    {phrase_count, word_count} = if slug == "alltag", do: {48, 68}, else: {36, 60}

    %{
      "id" => slug,
      "title" => "Titel #{slug}",
      "subtitle" => "Subtitle #{slug}",
      "description" => "Description #{slug}",
      "phrases" => for(i <- 1..phrase_count, do: phrase_item(slug, i)),
      "words" => for(i <- 1..word_count, do: word_item(slug, i)),
      "dialogues" => for(i <- 1..3, do: dialogue(slug, i))
    }
  end

  defp valid_scenarios, do: for(slug <- ~w(nachbarn alltag behoerde arbeit), do: scenario(slug))

  defp valid_cards do
    scenarios = valid_scenarios()

    scenarios
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {sc, week} ->
      Enum.flat_map(sc["phrases"], &Seed.expand_phrase_item(&1, sc["id"], week)) ++
        Enum.flat_map(sc["words"], &Seed.expand_word_item(&1, sc["id"], week))
    end)
  end

  test "expand_phrase_item builds produce, speak, understand and listen cards" do
    item = phrase_item("nachbarn", 1)

    assert [produce, speak, understand, listen] = Seed.expand_phrase_item(item, "nachbarn", 1)

    for {card, kind} <- [
          {produce, "produce"},
          {speak, "speak"},
          {understand, "understand"},
          {listen, "listen"}
        ] do
      assert card["id"] == "p-nachbarn-01-#{kind}"
      assert card["kind"] == kind
      assert card["week"] == 1
      assert card["track"] == "wortschatz"
      assert card["item_key"] == "p-nachbarn-01"
      assert card["scenario"] == "nachbarn"
      assert card["item_type"] == "phrase"
      assert card["example"] == item["answer"]
      assert card["explanation"] == item["explanation"]
    end

    assert produce["prompt"] == item["prompt"]
    assert produce["answer"] == item["answer"]
    assert speak["prompt"] == item["prompt"]
    assert speak["answer"] == item["answer"]
    assert understand["prompt"] == "Höre zu und verstehe: Was bedeutet das?"
    assert understand["answer"] == item["english"]
    assert understand["example"] == item["answer"]
    assert listen["prompt"] == "Höre und schreibe den Satz."
    assert listen["answer"] == item["answer"]
  end

  test "expand_word_item builds produce, speak and listen cards" do
    word = word_item("alltag", 1)

    assert [produce, speak, listen] = Seed.expand_word_item(word, "alltag", 2)

    for {card, kind} <- [{produce, "produce"}, {speak, "speak"}, {listen, "listen"}] do
      assert card["id"] == "w-alltag-01-#{kind}"
      assert card["kind"] == kind
      assert card["week"] == 2
      assert card["track"] == "wortschatz"
      assert card["item_key"] == "w-alltag-01"
      assert card["scenario"] == "alltag"
      assert card["item_type"] == "vocab"
      assert card["example"] == word["example"]
      assert card["explanation"] == word["explanation"]
    end

    assert produce["prompt"] == word["prompt"]
    assert produce["answer"] == word["term"]
    assert listen["prompt"] == "Höre und schreibe den Satz."
    assert listen["answer"] == word["example"]
  end

  describe "scenario validation" do
    test "accepts valid scenario files and rejects malformed content" do
      assert :ok = Seed.validate_scenario!(scenario("nachbarn"))
      assert :ok = Seed.validate_scenarios!(valid_scenarios())

      bad_count = put_in(scenario("nachbarn"), ["phrases"], tl(scenario("nachbarn")["phrases"]))

      assert_raise ArgumentError, ~r/36 phrases/, fn ->
        Seed.validate_scenario!(bad_count)
      end

      alltag_few_phrases =
        scenario("alltag")
        |> put_in(["phrases"], Enum.take(scenario("alltag")["phrases"], 36))

      assert_raise ArgumentError, ~r/48 phrases/, fn ->
        Seed.validate_scenario!(alltag_few_phrases)
      end

      alltag_few_words =
        scenario("alltag")
        |> put_in(["words"], Enum.take(scenario("alltag")["words"], 60))

      assert_raise ArgumentError, ~r/68 words/, fn ->
        Seed.validate_scenario!(alltag_few_words)
      end

      duplicate_phrase =
        scenario("nachbarn")
        |> put_in(["phrases", Access.at(1), "id"], "p-nachbarn-01")

      assert_raise ArgumentError, ~r/duplicate/, fn ->
        Seed.validate_scenario!(duplicate_phrase)
      end

      bad_word =
        scenario("nachbarn")
        |> put_in(["words", Access.at(1), "term"], "Sache ohne Artikel")

      assert_raise ArgumentError, ~r/article/, fn ->
        Seed.validate_scenario!(bad_word)
      end

      bad_example =
        scenario("nachbarn")
        |> put_in(["words", Access.at(1), "example"], "Etwas anderes ist gut.")

      assert_raise ArgumentError, ~r/example must contain target/, fn ->
        Seed.validate_scenario!(bad_example)
      end

      bad_turn =
        scenario("nachbarn")
        |> put_in(["dialogues", Access.at(0), "turns", Access.at(0), "role"], "you")

      assert_raise ArgumentError, ~r/alternate/, fn ->
        Seed.validate_scenario!(bad_turn)
      end

      missing_cue =
        scenario("nachbarn")
        |> update_in(["dialogues", Access.at(0), "turns", Access.at(1)], &Map.delete(&1, "cue"))

      assert_raise ArgumentError, ~r/cue/, fn ->
        Seed.validate_scenario!(missing_cue)
      end

      wrong_set = List.delete(valid_scenarios(), List.last(valid_scenarios()))

      assert_raise ArgumentError, ~r/4 scenarios/, fn ->
        Seed.validate_scenarios!(wrong_set)
      end

      [first, second | rest] = valid_scenarios()

      duplicate_term = first["words"] |> hd() |> Map.get("term")

      duplicate_word =
        second
        |> put_in(["words", Access.at(0), "term"], duplicate_term)
        |> put_in(
          ["words", Access.at(0), "example"],
          "#{String.capitalize(duplicate_term)} ist gut."
        )

      assert_raise ArgumentError, ~r/duplicate/, fn ->
        Seed.validate_scenarios!([first, duplicate_word | rest])
      end
    end
  end

  describe "card validation" do
    test "accepts generated scenario cards and rejects malformed groups" do
      cards = valid_cards()
      assert length(cards) == 1368
      assert :ok = Seed.validate_cards!(cards)

      assert_raise ArgumentError, ~r/duplicate card id/, fn ->
        Seed.validate_cards!(cards ++ [hd(cards)])
      end

      phrase_cards = Seed.expand_phrase_item(phrase_item("nachbarn", 1), "nachbarn", 1)

      assert_raise ArgumentError, ~r/exactly 4|four/, fn ->
        Seed.validate_cards!(Enum.reject(phrase_cards, &(&1["kind"] == "understand")))
      end

      bad_understand =
        Enum.map(phrase_cards, fn card ->
          if card["kind"] == "understand", do: Map.put(card, "example", "wrong"), else: card
        end)

      assert_raise ArgumentError, ~r/understand/, fn ->
        Seed.validate_cards!(bad_understand)
      end

      bad_scenario = Enum.map(phrase_cards, &Map.put(&1, "scenario", "unknown"))

      assert_raise ArgumentError, ~r/scenario/, fn ->
        Seed.validate_cards!(bad_scenario)
      end

      dup_prompt =
        Seed.expand_word_item(word_item("alltag", 1), "alltag", 2)
        |> Enum.map(&Map.put(&1, "prompt", hd(phrase_cards)["prompt"]))

      assert_raise ArgumentError, ~r/duplicate prompt/, fn ->
        Seed.validate_cards!(phrase_cards ++ dup_prompt)
      end
    end
  end

  test "load_cards/1 refuses missing or empty scenario directories instead of returning an empty deck" do
    missing = Path.expand("priv/seed/does-not-exist", File.cwd!())

    assert_raise ArgumentError, ~r/4 scenarios/, fn ->
      Seed.load_cards(missing)
    end

    empty_dir =
      Path.join(System.tmp_dir!(), "b1-empty-scenarios-#{System.unique_integer([:positive])}")

    File.mkdir_p!(empty_dir)
    on_exit(fn -> File.rm_rf(empty_dir) end)

    assert_raise ArgumentError, ~r/4 scenarios/, fn ->
      Seed.load_cards(empty_dir)
    end
  end

  test "scenario lookup helpers return nil for unknown slugs" do
    assert Seed.get_scenario("unknown") == nil
    assert Seed.get_dialogue("unknown") == nil
  end

  test "full scenario deck replaces old seed cards and preserves custom cards", %{
    profile: profile
  } do
    Study.get_settings(profile.id, ~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        %{
          "id" => "w01-arbeit-01",
          "prompt" => "Old",
          "answer" => "Old",
          "example" => "Old",
          "explanation" => "Old",
          "track" => "arbeit",
          "kind" => "produce",
          "week" => 1,
          "scenario" => "nachbarn"
        }
      ])

    old = Repo.get_by!(Card, external_id: "w01-arbeit-01")

    Repo.insert!(%GermanB1.Study.Review{
      card_id: old.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :new,
      new_state: :learning,
      reviewed_at: ~U[2026-12-19 09:00:00Z],
      interval_after: 0
    })

    {:ok, custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    Repo.insert!(%GermanB1.Study.Review{
      card_id: custom.id,
      profile_id: profile.id,
      rating: 3,
      prev_state: :new,
      new_state: :learning,
      reviewed_at: ~U[2026-12-19 09:05:00Z],
      interval_after: 0
    })

    assert %{inserted: 1_368, updated: 0, total: 1_368, removed: 1} = Seed.seed!()
    assert Repo.aggregate(Card, :count, :id) == 1_369
    assert Repo.aggregate(CardState, :count, :id) == 1_369
    refute Repo.get_by(Card, external_id: "w01-arbeit-01")
    assert Repo.get!(Card, custom.id).source == :user
    assert [%GermanB1.Study.Review{card_id: card_id}] = Repo.all(GermanB1.Study.Review)
    assert card_id == custom.id
    assert %{inserted: 0, updated: 1_368, total: 1_368, removed: 0} = Seed.seed!()
  end

  test "scenario order is fixed" do
    assert Seed.scenario_order() == [:nachbarn, :alltag, :behoerde, :arbeit]
  end

  test "replace_seed/1 prunes stale seed cards and keeps custom cards", %{profile: profile} do
    Study.get_settings(profile.id, ~D[2026-12-19])

    {:ok, _} =
      Study.import_seed([
        %{
          "id" => "w01-arbeit-01",
          "prompt" => "Old",
          "answer" => "Old",
          "example" => "Old",
          "explanation" => "Old",
          "track" => "arbeit",
          "kind" => "produce",
          "week" => 1,
          "scenario" => "nachbarn"
        }
      ])

    {:ok, custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    assert Repo.aggregate(Card, :count, :id) == 2

    assert {:ok, %{inserted: 0, updated: 0, total: 0, removed: 1}} =
             Study.replace_seed([])

    assert Repo.aggregate(Card, :count, :id) == 1
    assert Repo.get!(Card, custom.id).source == :user
    assert Repo.aggregate(CardState, :count, :id) == 1
  end
end
