defmodule Ankommen.SoundDrillTest do
  use Ankommen.DataCase, async: false

  import Ankommen.Fixtures

  alias Ankommen.{Missions, Repo, Seed, SoundDrill, Study}
  alias Ankommen.Study.Card

  @base ~D[2026-12-29]

  setup do
    {:ok, profile: profile_fixture()}
  end

  test "load_seed/0 returns validated pairs and sounds" do
    seed = SoundDrill.load_seed()
    assert length(seed.pairs) >= 10
    assert length(seed.sounds) >= 8

    for pair <- seed.pairs do
      for key <- ~w(id a b ipa_a ipa_b hint) do
        assert is_binary(pair[key]) and String.trim(pair[key]) != "", "bad pair field #{key}"
      end
    end

    assert length(Enum.uniq(Enum.map(seed.pairs, & &1["id"]))) == length(seed.pairs)

    for sound <- seed.sounds do
      for key <- ~w(letters ipa example tip) do
        assert is_binary(sound[key]) and String.trim(sound[key]) != "", "bad sound field #{key}"
      end
    end
  end

  test "validate_seed!/1 rejects malformed seed" do
    valid = SoundDrill.load_seed()
    assert :ok = SoundDrill.validate_seed!(valid)

    assert_raise ArgumentError, ~r/pairs/, fn ->
      SoundDrill.validate_seed!(%{valid | pairs: []})
    end

    assert_raise ArgumentError, ~r/sounds/, fn ->
      SoundDrill.validate_seed!(%{valid | sounds: []})
    end

    first_pair = hd(valid.pairs)

    assert_raise ArgumentError, ~r/duplicate/, fn ->
      SoundDrill.validate_seed!(%{valid | pairs: [first_pair, first_pair | tl(valid.pairs)]})
    end

    assert_raise ArgumentError, ~r/missing/, fn ->
      SoundDrill.validate_seed!(%{valid | pairs: [Map.delete(first_pair, "a") | tl(valid.pairs)]})
    end

    assert_raise ArgumentError, ~r/string/, fn ->
      SoundDrill.validate_seed!(%{
        valid
        | pairs: [Map.put(first_pair, "hint", "") | tl(valid.pairs)]
      })
    end

    assert_raise ArgumentError, ~r/sounds/, fn ->
      SoundDrill.validate_seed!(%{
        valid
        | sounds: [Map.delete(hd(valid.sounds), "ipa") | tl(valid.sounds)]
      })
    end
  end

  test "backchain_segments/1 grows suffixes from the last word to the full sentence" do
    assert SoundDrill.backchain_segments("Ich hätte gern einen Kaffee") == [
             "Kaffee",
             "einen Kaffee",
             "gern einen Kaffee",
             "hätte gern einen Kaffee",
             "Ich hätte gern einen Kaffee"
           ]

    assert SoundDrill.backchain_segments("Hallo") == ["Hallo"]
    assert SoundDrill.backchain_segments("  Hallo   Welt ") == ["Welt", "Hallo Welt"]
    assert SoundDrill.backchain_segments("") == []
    assert SoundDrill.backchain_segments("   ") == []
  end

  test "pairs_for/2 rotates deterministically and wraps around" do
    pairs = SoundDrill.pairs_for(@base, 3)
    assert length(pairs) == 3
    assert Enum.all?(pairs, &is_map/1)
    assert SoundDrill.pairs_for(@base, 3) == pairs
    refute SoundDrill.pairs_for(Date.add(@base, 7), 3) == pairs
    assert length(SoundDrill.pairs_for(@base, 14)) == 14
  end

  test "target_choice/2 is deterministic per pair and date" do
    pair = hd(SoundDrill.load_seed().pairs)

    assert SoundDrill.target_choice(pair, @base) in ["a", "b"]
    assert SoundDrill.target_choice(pair, @base) == SoundDrill.target_choice(pair, @base)
  end

  test "drill/2 has no backchains without a current mission", %{profile: profile} do
    drill = SoundDrill.drill(profile.id, @base)

    assert length(drill.pairs) == 3
    assert drill.backchains == []
    assert length(drill.sounds) >= 8
  end

  test "drill/2 builds up to two backchains from current mission phrase cards", %{
    profile: profile
  } do
    template =
      Enum.find(Ankommen.MissionSeed.load(), &(&1["seed_key"] == "start-nachbarn-begruessen"))

    keys = MapSet.new(template["item_keys"])
    cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
    {:ok, _} = Study.import_seed(cards)

    {:ok, mission} =
      Missions.create_mission(profile.id, %{"title" => "Eigene", "situation" => "Lage"})

    produce_cards =
      Repo.all(
        from c in Card,
          where: c.kind == :produce and c.item_type == :phrase and c.scenario == :nachbarn,
          order_by: [asc: c.id],
          limit: 3
      )

    for card <- produce_cards do
      {:ok, _} = Missions.add_card(profile.id, mission.id, card.id, :seed)
    end

    Repo.update!(
      Ecto.Changeset.change(Repo.get_by!(Ankommen.Study.Setting, profile_id: profile.id),
        current_mission_id: mission.id
      )
    )

    drill = SoundDrill.drill(profile.id, @base)
    assert length(drill.backchains) == 2

    expected =
      produce_cards
      |> Enum.take(2)
      |> Enum.map(fn card ->
        %{sentence: card.answer, segments: SoundDrill.backchain_segments(card.answer)}
      end)

    assert drill.backchains == expected
  end
end
