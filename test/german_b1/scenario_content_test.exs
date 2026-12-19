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
    assert length(scenario["phrases"]) == 36
    assert length(scenario["words"]) == 60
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

  test "scenario deck loads to 1296 cards in scenario order" do
    scenarios = Seed.load_scenarios()
    assert Enum.map(scenarios, & &1["id"]) == ["nachbarn", "alltag", "behoerde", "arbeit"]

    cards = Seed.load_cards()
    assert length(cards) == 1_296
    assert Enum.count(cards, &(&1["item_type"] == "phrase")) == 576
    assert Enum.count(cards, &(&1["item_type"] == "vocab")) == 720
    assert cards |> Enum.map(& &1["item_key"]) |> Enum.uniq() |> length() == 384

    for {slug, week} <- [{"nachbarn", 1}, {"alltag", 2}, {"behoerde", 3}, {"arbeit", 4}] do
      scenario_cards = Enum.filter(cards, &(&1["scenario"] == slug))
      assert length(scenario_cards) == 324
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
    assert Enum.at(cards, 648)["id"] == "p-behoerde-01-produce"
    assert Enum.at(cards, 972)["id"] == "p-arbeit-01-produce"
  end
end
