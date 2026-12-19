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

  test "renders progress metrics, forecast, activity and labels", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Guten Morgen", "answer" => "Good morning"}),
        seed_card("w01-alltag-01", %{
          "track" => "alltag",
          "prompt" => "Der Termin",
          "answer" => "appointment"
        })
      ])

    {:ok, _custom} =
      Study.create_card(%{"prompt" => "Eigene Karte", "answer" => "own", "track" => "arbeit"})

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    {:ok, _} = Study.review_card(card.id, :good, DateTime.utc_now() |> DateTime.truncate(:second))

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 1 / 90"
    assert html =~ "Karten gesehen"
    refute html =~ ">Gelernt<"
    assert html =~ "1 / 300"
    assert html =~ "Eigene Karten"
    assert html =~ "Heute wiederholt"
    assert html =~ "Wiederholungen gesamt"
    assert html =~ "Plan-Fortschritt"
    assert html =~ "Fällige Wiederholungen (7 Tage)"

    for label <- ["Arbeit", "Alltag", "Behörde", "Sprache"] do
      assert html =~ label
    end

    assert html =~ "W1"
    assert html =~ "W12"

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert html =~ day_label
    end

    assert length(Regex.scan(~r/class="bar[ "]/, html)) == 14
  end

  test "shows the target reached state", %{conn: conn} do
    today = Date.utc_today()
    start_date = Date.add(today, -120)

    Repo.insert!(%Setting{
      id: 1,
      new_per_day: 5,
      start_date: start_date,
      target_date: Date.add(start_date, 90)
    })

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 90 / 90"
    assert html =~ "Zielzeitraum erreicht"
  end

  test "does not crash on an empty database", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 1 / 90"
    assert html =~ "0 / 300"
    assert html =~ "Plan-Fortschritt"
  end
end
