defmodule GermanB1Web.GrammarLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Grammar, Repo, Study}
  alias GermanB1.Study.{Card, CardState}

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 2,
        "track" => "sprache",
        "kind" => "cloze",
        "prompt" => "Ich ___ das gestern gemacht. (#{id})",
        "answer" => "habe",
        "example" => "Ich habe das gestern gemacht.",
        "explanation" => "Perfekt mit haben."
      },
      attrs
    )
  end

  test "lists all grammar topics grouped by module with progress links", %{conn: conn} do
    Study.get_settings(Date.utc_today())
    [first | _] = Grammar.topics()

    {:ok, _} =
      Study.import_seed([
        seed_card("g-perfekt-01", %{"grammar_topic" => first["id"], "week" => first["module"]}),
        seed_card("g-perfekt-02", %{"grammar_topic" => first["id"], "week" => first["module"]})
      ])

    card = Repo.get_by!(Card, external_id: "g-perfekt-01")
    state = Repo.get_by!(CardState, card_id: card.id)
    Repo.update!(Ecto.Changeset.change(state, state: :review))

    {:ok, _view, html} = live(conn, ~p"/grammatik")

    assert html =~ "Grammatik"
    assert html =~ first["title"]
    assert html =~ ~s(href="/grammatik/#{first["id"]}")
    assert html =~ "1 / 2"
    assert html =~ "Ankommen &amp; Grundlagen"

    for topic <- Enum.take(Grammar.topics(), 5) do
      assert html =~ topic["title"]
    end
  end

  test "renders lesson sections, examples and practice link", %{conn: conn} do
    topic = Grammar.get("perfekt")
    [section | _] = topic["sections"]
    example = hd(section["examples"])

    {:ok, _view, html} = live(conn, ~p"/grammatik/perfekt")

    assert html =~ topic["title"]
    assert html =~ topic["summary"]
    assert html =~ section["heading"]
    assert html =~ section["text"]
    assert html =~ example["de"]
    assert html =~ example["en"]
    assert html =~ "Üben"
    assert html =~ ~s(href="/lernen?grammatik=perfekt")
    assert html =~ ~s(href="/grammatik")
  end

  test "unknown grammar topic renders a friendly not found state", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/grammatik/does-not-exist")

    assert html =~ "Thema nicht gefunden"
    assert html =~ ~s(href="/grammatik")
    refute html =~ "Üben"
  end
end
