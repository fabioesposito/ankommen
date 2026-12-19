defmodule GermanB1.SeedDeckTest do
  use GermanB1.DataCase, async: false

  alias GermanB1.{Curriculum, Repo, Study}
  alias GermanB1.Study.{Card, CardState, Review}

  @seed_dir Path.expand("priv/seed", File.cwd!())
  @tracks ["arbeit", "alltag", "behoerde", "sprache"]
  @kinds ["recognize", "produce", "cloze"]
  @fields ["id", "prompt", "answer", "example", "explanation"]

  defp pad(n), do: String.pad_leading(Integer.to_string(n), 2, "0")

  defp week_file(week), do: Path.join(@seed_dir, "week_#{pad(week)}.json")

  defp load_week(week) do
    week_file(week) |> File.read!() |> Jason.decode!()
  end

  defp load_all do
    for week <- 1..12, card <- load_week(week), do: card
  end

  test "each week file has 25 cards with the required track counts" do
    for week <- 1..12 do
      path = week_file(week)
      assert File.exists?(path), "missing seed file #{path}"
      cards = load_week(week)

      assert is_list(cards)
      assert length(cards) == 25, "week #{week} should have 25 cards"
      assert Enum.all?(cards, &(&1["week"] == week)), "week #{week} has a card with wrong week"

      assert Enum.frequencies_by(cards, & &1["track"]) == %{
               "arbeit" => 8,
               "alltag" => 8,
               "behoerde" => 5,
               "sprache" => 4
             }
    end
  end

  test "cards have valid fields, ids, kinds and cloze blanks" do
    cards = load_all()

    for {card, index} <- Enum.with_index(cards) do
      context = "card ##{index} (#{inspect(card["id"])})"

      for field <- @fields do
        value = card[field]

        assert is_binary(value) and String.trim(value) != "",
               "#{context}: #{field} must be a non-empty string"
      end

      assert card["track"] in @tracks, "#{context}: invalid track"
      assert card["kind"] in @kinds, "#{context}: invalid kind"

      assert card["week"] in 1..12, "#{context}: invalid week"

      assert card["id"] =~ ~r/^w\d{2}-(arbeit|alltag|behoerde|sprache)-\d{2}$/,
             "#{context}: invalid id format"

      prefix = "w#{pad(card["week"])}-#{card["track"]}-"

      assert String.starts_with?(card["id"], prefix),
             "#{context}: id prefix does not match week/track"

      case card["kind"] do
        "cloze" ->
          assert length(String.split(card["prompt"], "___")) == 2,
                 "#{context}: cloze prompt must contain exactly one ___"

        _ ->
          refute card["prompt"] =~ "___", "#{context}: non-cloze prompt contains ___"
      end

      refute card["answer"] =~ "___", "#{context}: answer contains ___"
    end
  end

  test "ids and prompts are globally unique and totals match the curriculum" do
    cards = load_all()

    ids = Enum.map(cards, & &1["id"])
    prompts = Enum.map(cards, & &1["prompt"])

    assert length(ids) == 300
    assert length(Enum.uniq(ids)) == 300, "duplicate card ids"
    assert length(Enum.uniq(prompts)) == 300, "duplicate prompts"

    assert Enum.frequencies_by(cards, & &1["track"]) == %{
             "arbeit" => 96,
             "alltag" => 96,
             "behoerde" => 60,
             "sprache" => 48
           }

    assert Enum.frequencies_by(cards, & &1["track"]) ==
             Map.new(Curriculum.track_totals(), fn {track, count} ->
               {Atom.to_string(track), count}
             end)
  end

  test "importing the deck is idempotent and preserves scheduling state" do
    cards = load_all()

    assert {:ok, %{inserted: 300, updated: 0, total: 300}} = Study.import_seed(cards)
    assert Repo.aggregate(Card, :count, :id) == 300
    assert Repo.aggregate(CardState, :count, :id) == 300
    assert Enum.all?(Repo.all(Card), &(&1.source == :seed))
    assert Enum.all?(Repo.all(CardState), &(&1.state == :new))

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    state = Repo.get_by!(CardState, card_id: card.id)
    Repo.update!(Ecto.Changeset.change(state, state: :review, interval_days: 12))

    assert {:ok, %{inserted: 0, updated: 300, total: 300}} = Study.import_seed(cards)

    preserved = Repo.get_by!(CardState, card_id: card.id)
    assert preserved.state == :review
    assert preserved.interval_days == 12
    assert Repo.aggregate(Review, :count, :id) == 0
  end
end
