defmodule GermanB1.ScenarioContentTest do
  use ExUnit.Case, async: true

  alias GermanB1.Seed

  @scenario_dir Path.expand("priv/seed/scenarios", File.cwd!())

  defp load_scenario(slug) do
    path = Path.join(@scenario_dir, "#{slug}.json")
    assert File.exists?(path), "missing #{path}"
    path |> File.read!() |> Jason.decode!()
  end

  defp assert_valid_scenario(slug) do
    scenario = load_scenario(slug)
    assert scenario["id"] == slug
    assert :ok = Seed.validate_scenario!(scenario)
    {phrase_count, word_count} = if slug == "alltag", do: {48, 68}, else: {36, 60}
    assert length(scenario["phrases"]) == phrase_count
    assert length(scenario["words"]) == word_count
    assert length(scenario["dialogues"]) == 3
    scenario
  end

  test "nachbarn scenario is valid and complete" do
    scenario = assert_valid_scenario("nachbarn")

    phrase_text =
      scenario["phrases"]
      |> Enum.map(&(&1["answer"] || ""))
      |> Enum.join(" ")

    assert phrase_text =~ "Hund"
    assert phrase_text =~ "Wochenende" or phrase_text =~ "Nachbar"
    assert scenario["title"] =~ "Nachbarn"
  end

  test "alltag scenario is valid and complete" do
    scenario = assert_valid_scenario("alltag")
    text = scenario["phrases"] |> Enum.map(&(&1["answer"] || "")) |> Enum.join(" ")

    assert text =~ "Rechnung"
    assert text =~ "Tisch"
    assert text =~ "Zimmer"
    assert text =~ "Bier"
    assert text =~ "Zug"
  end

  test "behoerde scenario is valid and complete" do
    scenario = assert_valid_scenario("behoerde")
    text = scenario["phrases"] |> Enum.map(&(&1["answer"] || "")) |> Enum.join(" ")

    assert text =~ "Anmeldung"
    assert text =~ "Termin"
    assert text =~ "Unterlagen"
    assert text =~ "Aufenthaltstitel"
  end

  test "arbeit scenario is valid and complete" do
    scenario = assert_valid_scenario("arbeit")
    text = scenario["phrases"] |> Enum.map(&(&1["answer"] || "")) |> Enum.join(" ")

    assert text =~ "Deployment"
    assert text =~ "Review"
    assert text =~ "Zahlung"
    assert text =~ "Daily"
  end

  test "scenario deck loads to 1368 cards in scenario order" do
    scenarios = Seed.load_scenarios()
    assert Enum.map(scenarios, & &1["id"]) == ["nachbarn", "alltag", "behoerde", "arbeit"]

    cards = Seed.load_cards()
    assert length(cards) == 1_368
    assert Enum.count(cards, &(&1["item_type"] == "phrase")) == 624
    assert Enum.count(cards, &(&1["item_type"] == "vocab")) == 744
    assert cards |> Enum.map(& &1["item_key"]) |> Enum.uniq() |> length() == 404

    for {slug, week, count} <- [
          {"nachbarn", 1, 324},
          {"alltag", 2, 396},
          {"behoerde", 3, 324},
          {"arbeit", 4, 324}
        ] do
      scenario_cards = Enum.filter(cards, &(&1["scenario"] == slug))
      assert length(scenario_cards) == count
      assert Enum.all?(scenario_cards, &(&1["week"] == week))
    end

    assert Enum.map(Enum.take(cards, 6), & &1["id"]) == [
             "p-nachbarn-01-produce",
             "p-nachbarn-01-speak",
             "p-nachbarn-01-understand",
             "p-nachbarn-01-listen",
             "p-nachbarn-02-produce",
             "p-nachbarn-02-speak"
           ]

    assert Enum.at(cards, 144)["id"] == "w-nachbarn-01-produce"
    assert Enum.at(cards, 324)["id"] == "p-alltag-01-produce"
    assert Enum.at(cards, 720)["id"] == "p-behoerde-01-produce"
    assert Enum.at(cards, 1044)["id"] == "p-arbeit-01-produce"
  end
end
