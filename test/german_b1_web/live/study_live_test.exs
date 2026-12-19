defmodule GermanB1Web.StudyLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Study}
  alias GermanB1.Study.{Card, CardState, Review}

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

  test "shows the prompt first and hides the answer until revealed", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?",
          "explanation" => "Begrüßung am Morgen."
        })
      ])

    {:ok, _view, html} = live(conn, ~p"/lernen")

    assert html =~ "Guten Morgen"
    refute html =~ "Good morning"
    refute html =~ "Begrüßung am Morgen."
    refute html =~ "Nochmal"
    assert html =~ "Antwort zeigen"
    assert html =~ "Beenden"
    assert html =~ "0 heute wiederholt"
  end

  test "revealing shows answer, example and rating previews", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?",
          "explanation" => "Begrüßung am Morgen."
        })
      ])

    {:ok, view, _html} = live(conn, ~p"/lernen")
    html = render_click(view, "reveal")

    assert html =~ "Good morning"
    assert html =~ "Guten Morgen, wie geht es Ihnen?"
    assert html =~ "Begrüßung am Morgen."
    assert html =~ "Nochmal"
    assert html =~ "Schwer"
    assert html =~ "Gut"
    assert html =~ "Einfach"
    assert html =~ "1 Min"
    assert html =~ "6 Min"
    assert html =~ "10 Min"
    assert html =~ "4 Tage"
  end

  test "rating Good re-appends learning card and Easy graduates it to completion", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?"
        })
      ])

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    {:ok, view, _html} = live(conn, ~p"/lernen")

    render_click(view, "reveal")
    html = render_click(view, "rate", %{"rating" => "3"})

    assert [review] = Repo.all(Review)
    assert review.card_id == card.id
    assert review.rating == 3
    assert review.prev_state == :new
    assert review.new_state == :learning

    state = Repo.get_by!(CardState, card_id: card.id)
    assert state.state == :learning
    assert state.step == 1

    # Card was re-appended: front shows again, answer hidden.
    assert html =~ "Guten Morgen"
    refute html =~ "Good morning"
    assert html =~ "Antwort zeigen"
    assert html =~ "1 heute wiederholt"

    render_click(view, "reveal")
    html = render_click(view, "rate", %{"rating" => "4"})

    state = Repo.get_by!(CardState, card_id: card.id)
    assert state.state == :review
    assert state.interval_days == 4
    assert Repo.aggregate(Review, :count, :id) == 2

    assert html =~ "Runde beendet"
    assert html =~ "2 Karten"
    assert html =~ "2 heute wiederholt"
    assert html =~ "Zur Übersicht"
    assert html =~ "Nochmal prüfen"
  end

  test "keyboard reveals with space, ignores ratings before reveal and rates with 1-4", %{
    conn: conn
  } do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Erste Karte", "answer" => "First answer"}),
        seed_card("w01-arbeit-02", %{"prompt" => "Zweite Karte", "answer" => "Second answer"})
      ])

    first = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    second = Repo.get_by!(Card, external_id: "w01-arbeit-02")

    {:ok, view, html} = live(conn, ~p"/lernen")
    assert html =~ "Erste Karte"
    refute html =~ "First answer"

    html = render_keydown(view, "handle_key", %{"key" => "3"})
    assert Repo.aggregate(Review, :count, :id) == 0
    refute html =~ "First answer"
    assert html =~ "Erste Karte"

    html = render_keydown(view, "handle_key", %{"key" => " "})
    assert html =~ "First answer"

    html = render_keydown(view, "handle_key", %{"key" => "4"})
    assert html =~ "Zweite Karte"
    refute html =~ "Second answer"

    assert [%Review{card_id: first_id, rating: 4}] = Repo.all(Review)
    assert first_id == first.id
    first_state = Repo.get_by!(CardState, card_id: first.id)
    assert first_state.state == :review
    assert first_state.interval_days == 4

    # Second card remains and no review for it yet.
    refute Repo.get_by(Review, card_id: second.id)
  end

  test "guards no-op events on an empty queue and restart stays safe", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Nur eine Karte", "answer" => "Only one"})
      ])

    {:ok, view, _html} = live(conn, ~p"/lernen")
    render_click(view, "reveal")
    render_click(view, "rate", %{"rating" => "4"})

    assert Repo.aggregate(Review, :count, :id) == 1
    assert render(view) =~ "Runde beendet"

    html = render_click(view, "rate", %{"rating" => "3"})
    assert html =~ "Runde beendet"
    html = render_keydown(view, "handle_key", %{"key" => "4"})
    assert html =~ "Runde beendet"
    html = render_click(view, "reveal")
    assert html =~ "Runde beendet"

    assert Repo.aggregate(Review, :count, :id) == 1

    html = render_click(view, "restart")
    assert html =~ "Runde beendet"
    assert html =~ "Nochmal prüfen"
    assert Repo.aggregate(Review, :count, :id) == 1
  end

  test "shows listening controls without spoilers for recognize cards", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "kind" => "recognize",
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?"
        })
      ])

    {:ok, view, html} = live(conn, ~p"/lernen")

    assert html =~ "Prompt hören"
    assert html =~ ~s(data-speak="Guten Morgen")
    refute html =~ "Beispiel hören"
    refute html =~ ~s(data-speak="Guten Morgen, wie geht es Ihnen?")
    refute html =~ ~s(data-speak="Good morning")

    html = render_click(view, "reveal")

    assert html =~ "Prompt hören"
    assert html =~ "Beispiel hören"
    assert html =~ ~s(data-speak="Guten Morgen, wie geht es Ihnen?")
    refute html =~ "Antwort hören"
    refute html =~ ~s(data-speak="Good morning")
  end

  test "produce cards reveal German answer and example audio only after reveal", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "kind" => "produce",
          "prompt" => "I would like a coffee, please.",
          "answer" => "Ich möchte bitte einen Kaffee.",
          "example" => "Guten Tag, ich möchte bitte einen Kaffee."
        })
      ])

    {:ok, view, html} = live(conn, ~p"/lernen")
    refute html =~ "data-speak"

    html = render_click(view, "reveal")

    assert html =~ "Antwort hören"
    assert html =~ "Beispiel hören"
    assert html =~ ~s(data-speak="Ich möchte bitte einen Kaffee.")
    assert html =~ ~s(data-speak="Guten Tag, ich möchte bitte einen Kaffee.")
    refute html =~ ~s(data-speak="I would like a coffee, please.")
  end

  test "cloze cards reveal answer and example audio without speaking the blanked prompt", %{
    conn: conn
  } do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-07", %{
          "kind" => "cloze",
          "prompt" => "Ich ___ heute im Homeoffice. (arbeiten, Präsens)",
          "answer" => "arbeite",
          "example" => "Ich arbeite heute im Homeoffice."
        })
      ])

    {:ok, view, html} = live(conn, ~p"/lernen")
    refute html =~ "data-speak"

    html = render_click(view, "reveal")

    assert html =~ "Antwort hören"
    assert html =~ "Beispiel hören"
    assert html =~ ~s(data-speak="arbeite")
    assert html =~ ~s(data-speak="Ich arbeite heute im Homeoffice.")
    refute html =~ ~s|data-speak="Ich ___ heute im Homeoffice. (arbeiten, Präsens)"|
  end

  test "keeps the current card and shows a flash when persistence fails", %{conn: conn} do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Gleich weg", "answer" => "Gone soon"})
      ])

    card = Repo.get_by!(Card, external_id: "w01-arbeit-01")
    {:ok, view, _html} = live(conn, ~p"/lernen")
    render_click(view, "reveal")

    Repo.delete_all(Review)
    Repo.delete_all(CardState)
    Repo.delete!(card)

    html = render_click(view, "rate", %{"rating" => "3"})

    assert html =~ "konnte nicht gespeichert werden"
    refute html =~ "Runde beendet"
    assert Repo.aggregate(Review, :count, :id) == 0
  end
end
