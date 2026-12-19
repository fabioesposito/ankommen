defmodule GermanB1Web.ProgressLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Study}
  alias GermanB1.Study.{Card, Setting}

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  test "renders dynamic progress metrics, vocab, grammar, modules and labels", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Guten Morgen", "track" => "arbeit"}),
        seed_card("w01-alltag-01", %{"prompt" => "Der Termin", "track" => "alltag"}),
        seed_card("v0001-produce", %{"track" => "wortschatz", "item_key" => "v0001"}),
        seed_card("v0001-listen", %{
          "track" => "wortschatz",
          "item_key" => "v0001",
          "kind" => "listen",
          "prompt" => "Höre und schreibe den Satz."
        }),
        seed_card("g-perfekt-01", %{
          "track" => "sprache",
          "grammar_topic" => "perfekt",
          "prompt" => "Perfekt 1"
        })
      ])

    {:ok, _custom} =
      Study.create_card(%{"prompt" => "Eigene Karte", "answer" => "own", "track" => "arbeit"})

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    {:ok, _} = Study.review_card(card.id, :good, DateTime.utc_now() |> DateTime.truncate(:second))

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 1"
    refute html =~ "Tag 1 / 90"
    refute html =~ "/ 300"
    refute html =~ "300er"
    refute html =~ "Zielzeitraum erreicht"
    refute html =~ "Ziel:"
    assert html =~ "1 / 5"
    assert html =~ "Karten gesehen"
    assert html =~ "Eigene Karten"
    assert html =~ "Heute wiederholt"
    assert html =~ "Wiederholungen gesamt"
    assert html =~ "Plan-Fortschritt"
    assert html =~ "Fällige Wiederholungen (7 Tage)"

    for label <- [
          "Wortschatz",
          "Arbeit",
          "Alltag",
          "Behörde",
          "Sprache",
          "Vokabeln",
          "Hören",
          "Sprechen",
          "Grammatik"
        ] do
      assert html =~ label
    end

    assert html =~ "0 / 1"
    assert html =~ "0 / 35"
    assert html =~ "W1"
    assert html =~ "W12"
    assert html =~ "Module"
    refute html =~ "Wochen-Plan"

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert html =~ day_label
    end

    assert length(Regex.scan(~r/class="bar[ "]/, html)) == 14
  end

  test "does not crash on an empty database", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 1"
    assert html =~ "0 / 0"
    assert html =~ "Plan-Fortschritt"
  end

  test "elapsed day keeps counting past 90 days", %{conn: conn} do
    today = Date.utc_today()
    Repo.insert!(%Setting{id: 1, new_per_day: 10, start_date: Date.add(today, -120)})

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 121"
    refute html =~ "Tag 90 / 90"
    refute html =~ "Zielzeitraum erreicht"
  end
end
