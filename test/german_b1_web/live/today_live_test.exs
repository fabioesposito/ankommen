defmodule GermanB1Web.TodayLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Study}
  alias GermanB1.Study.Setting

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

  test "renders flexible dashboard summary without fixed 90-day or 300-card targets", %{
    conn: conn
  } do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"track" => "arbeit"}),
        seed_card("v0001-produce", %{"track" => "wortschatz", "item_key" => "v0001"}),
        seed_card("g-perfekt-01", %{"track" => "sprache", "grammar_topic" => "perfekt"})
      ])

    {:ok, _} =
      Study.create_card(%{"prompt" => "Eigene Karte", "answer" => "own", "track" => "behoerde"})

    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ "B1 Kompass"
    assert html =~ "Tag 1"
    refute html =~ "Tag 1 / 90"
    refute html =~ "/ 300"
    refute html =~ "Zielzeitraum erreicht"
    assert html =~ "Dein Weg durch Behörde, Arbeit und Alltag."
    assert html =~ "Lernen starten"
    assert html =~ "Fällige Wiederholungen (7 Tage)"
    assert html =~ "Karten gesehen"
    assert html =~ "0 / 3"

    for label <- ["Wortschatz", "Arbeit", "Alltag", "Behörde", "Sprache"] do
      assert html =~ label
    end

    assert html =~ ~s(max="50")
    refute html =~ "Ziel:"

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert render(view) =~ day_label
    end

    for path <- ["/lernen", "/karten", "/fortschritt", "/coach"] do
      assert html =~ ~s(href="#{path}")
    end
  end

  test "saves valid settings in 0..50 and rejects invalid values", %{conn: conn} do
    Study.get_settings(Date.utc_today())
    {:ok, view, _html} = live(conn, ~p"/")

    view |> form("#settings-form", %{"new_per_day" => "50"}) |> render_submit()
    assert render(view) =~ "Einstellungen gespeichert."
    assert Repo.get!(Setting, 1).new_per_day == 50

    view |> form("#settings-form", %{"new_per_day" => "51"}) |> render_submit()

    html = render(view)
    assert html =~ "Bitte eine Zahl von 0 bis 50 eingeben."
    refute html =~ "%{"
    assert Repo.get!(Setting, 1).new_per_day == 50

    view |> form("#settings-form", %{"new_per_day" => ""}) |> render_submit()
    assert render(view) =~ "Bitte eine Zahl von 0 bis 50 eingeben."
    assert Repo.get!(Setting, 1).new_per_day == 50
  end

  test "shows completion state with no cards", %{conn: conn} do
    Study.get_settings(Date.utc_today())
    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Für heute geschafft"
    assert html =~ "Tag 1"
  end

  test "elapsed day keeps counting past 90 days", %{conn: conn} do
    today = Date.utc_today()
    Repo.insert!(%Setting{id: 1, new_per_day: 10, start_date: Date.add(today, -120)})

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Tag 121"
    refute html =~ "Tag 90 / 90"
    refute html =~ "Zielzeitraum erreicht"
  end
end
