defmodule GermanB1Web.ScenarioLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Seed, Study}
  alias GermanB1.Study.{Card, CardState, Review}

  test "lists all four scenarios with progress and links", %{conn: conn} do
    Study.get_settings(Date.utc_today())
    {:ok, _} = Study.replace_seed(Seed.load_cards())

    card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")
    state = Repo.get_by!(CardState, card_id: card.id)
    Repo.update!(Ecto.Changeset.change(state, state: :review))

    Repo.insert!(%Review{
      card_id: card.id,
      rating: 3,
      prev_state: :new,
      new_state: :review,
      reviewed_at: ~U[2026-12-19 09:00:00Z],
      interval_after: 30
    })

    {:ok, _view, html} = live(conn, ~p"/szenarien")

    for title <- [
          "Nachbarn &amp; Hund",
          "Restaurant, Café &amp; Hotel",
          "Bürgeramt &amp; Ausländerbehörde",
          "Fintech-Team"
        ] do
      assert html =~ title
    end

    assert html =~ ~s(href="/szenarien/nachbarn")
    assert html =~ ~s(href="/szenarien/arbeit")
    assert html =~ "1 / 36"
    assert html =~ ~s(href="/dialoge")
  end

  test "shows scenario detail, practice links, phrases, dialogues and words", %{conn: conn} do
    Study.get_settings(Date.utc_today())
    {:ok, _} = Study.replace_seed(Seed.load_cards())

    card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")
    state = Repo.get_by!(CardState, card_id: card.id)
    Repo.update!(Ecto.Changeset.change(state, state: :review, interval_days: 25))

    {:ok, view, html} = live(conn, ~p"/szenarien/nachbarn")

    assert html =~ "Nachbarn &amp; Hund"
    assert html =~ "Small Talk im Haus und auf der Straße"
    assert html =~ ~s(href="/lernen?scenario=nachbarn")
    assert html =~ ~s(href="/lernen?scenario=nachbarn&amp;item_type=phrase")
    assert html =~ ~s(href="/lernen?scenario=nachbarn&amp;item_type=vocab")
    assert html =~ ~s(href="/dialoge")
    assert html =~ ~s(href="/dialoge/d-nachbarn-01")
    assert html =~ "Im Treppenhaus"
    assert html =~ "Wie war dein Wochenende?"
    assert html =~ "Ask how your neighbour&#39;s weekend was."
    assert html =~ "die Nachbarschaft"
    assert html =~ "the neighborhood"

    assert html =~ ~s(id="phrase-search")
    assert html =~ "1 / 3"
    assert html =~ "Lernen"

    html = render_change(view, "search", %{"q" => "Wochenende"})
    assert html =~ "Wie war dein Wochenende?"
    refute html =~ "Wo ist das Bürgeramt?"

    {:ok, _view, html} = live(conn, ~p"/szenarien/nope")
    assert html =~ "Szenario nicht gefunden"
    assert html =~ ~s(href="/szenarien")
  end
end
