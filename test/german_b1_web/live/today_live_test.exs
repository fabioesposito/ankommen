defmodule GermanB1Web.TodayLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Study}
  alias GermanB1.Study.{Card, CardState, Setting}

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

  test "renders dashboard summary, track labels, week title and forecast", %{conn: conn} do
    today = Date.utc_today()
    Study.get_settings(today)

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"track" => "arbeit"}),
        seed_card("w01-alltag-01", %{"track" => "alltag"})
      ])

    {:ok, _} =
      Study.create_card(%{"prompt" => "Eigene Karte", "answer" => "own", "track" => "behoerde"})

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    {:ok, reviewed} = Study.review_card(card.id, :good, now)

    state = Repo.get_by!(CardState, card_id: card.id)

    Repo.update!(
      Ecto.Changeset.change(state, state: :learning, due_at: DateTime.add(now, -60, :second))
    )

    _ = reviewed

    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ "B1 Kompass"
    assert html =~ "Tag 1 / 90"
    assert html =~ "Lernen starten"
    assert html =~ "Fällige Wiederholungen (7 Tage)"
    assert html =~ "Ankommen &amp; Grundlagen"
    assert html =~ "1 fällig"
    assert html =~ "2 neue Karten"
    assert html =~ "Karten gesehen"
    refute html =~ ">Gelernt<"

    for label <- ["Arbeit", "Alltag", "Behörde", "Sprache"] do
      assert html =~ label
    end

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert render(view) =~ day_label
    end

    # due count 1 (learning) and new_left 2 (allowance 4 capped by 2 unseen cards)
    assert html =~ ~s(href="/lernen")

    for path <- ["/lernen", "/karten", "/fortschritt", "/coach"] do
      assert html =~ ~s(href="#{path}")
    end
  end

  test "saves valid settings and rejects invalid values", %{conn: conn} do
    today = Date.utc_today()
    Study.get_settings(today)

    {:ok, view, _html} = live(conn, ~p"/")

    view |> form("#settings-form", %{"new_per_day" => "7"}) |> render_submit()

    assert render(view) =~ "Einstellungen gespeichert."
    assert Repo.get!(Setting, 1).new_per_day == 7

    view |> form("#settings-form", %{"new_per_day" => "11"}) |> render_submit()

    html = render(view)
    assert html =~ "Bitte eine Zahl von 0 bis 10 eingeben."
    refute html =~ "%{"
    assert Repo.get!(Setting, 1).new_per_day == 7

    view |> form("#settings-form", %{"new_per_day" => ""}) |> render_submit()

    assert render(view) =~ "Bitte eine Zahl von 0 bis 10 eingeben."
    assert Repo.get!(Setting, 1).new_per_day == 7
  end

  test "shows completion state with no cards", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Für heute geschafft"
    assert html =~ "Tag 1 / 90"
  end

  test "shows the reached message and frozen day after the target date", %{conn: conn} do
    today = Date.utc_today()
    start_date = Date.add(today, -120)

    Repo.insert!(%Setting{
      id: 1,
      new_per_day: 5,
      start_date: start_date,
      target_date: Date.add(start_date, 90)
    })

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Tag 90 / 90"
    assert html =~ "Zielzeitraum erreicht"
  end
end
