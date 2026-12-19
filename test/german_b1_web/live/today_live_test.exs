defmodule GermanB1Web.TodayLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Profiles, Repo, Seed, Study}
  alias GermanB1.Study.{Card, Setting}

  defp phrase_cards(slug, week, id) do
    Seed.expand_phrase_item(
      %{
        "id" => id,
        "prompt" => "Cue #{id}",
        "english" => "Meaning #{id}",
        "answer" => "Antwort #{id}",
        "explanation" => "Notiz"
      },
      slug,
      week
    )
  end

  test "renders scenario-first dashboard, scenario links, Dialoge nav and settings", %{
    conn: conn,
    profile: profile
  } do
    {:ok, _} = Study.import_seed(phrase_cards("nachbarn", 1, "p-nachbarn-01"))

    {:ok, _} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    {:ok, view, html} = live(conn, ~p"/")

    assert html =~ "B1 Kompass"
    assert html =~ "Tag 1"
    refute html =~ "Tag 1 / 90"
    refute html =~ "/ 300"
    refute html =~ "Zielzeitraum erreicht"
    assert html =~ "Dein Weg durch Behörde, Arbeit und Alltag."
    assert html =~ "Lernen starten"
    assert html =~ "Dialoge üben"
    assert html =~ "Fällige Wiederholungen (7 Tage)"
    assert html =~ "Karten gesehen"
    assert html =~ "0 / 3"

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
    assert html =~ ~s(href="/dialoge")
    refute html =~ ~s(href="/grammatik")
    refute html =~ "Module &amp; Kategorien"
    refute html =~ "Vokabeln"

    assert html =~ ~s(max="50")
    refute html =~ "Ziel:"

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert render(view) =~ day_label
    end

    for path <- ["/lernen", "/dialoge", "/szenarien", "/karten", "/fortschritt", "/coach"] do
      assert html =~ ~s(href="#{path}")
    end
  end

  test "saves valid settings in 0..50 and rejects invalid values", %{
    conn: conn,
    profile: profile
  } do
    {:ok, view, _html} = live(conn, ~p"/")

    view |> form("#settings-form", %{"new_per_day" => "50"}) |> render_submit()
    assert render(view) =~ "Einstellungen gespeichert."
    assert Repo.get_by!(Setting, profile_id: profile.id).new_per_day == 50

    view |> form("#settings-form", %{"new_per_day" => "51"}) |> render_submit()

    html = render(view)
    assert html =~ "Bitte eine Zahl von 0 bis 50 eingeben."
    refute html =~ "%{"
    assert Repo.get_by!(Setting, profile_id: profile.id).new_per_day == 50

    view |> form("#settings-form", %{"new_per_day" => ""}) |> render_submit()
    assert render(view) =~ "Bitte eine Zahl von 0 bis 50 eingeben."
    assert Repo.get_by!(Setting, profile_id: profile.id).new_per_day == 50
  end

  test "shows completion state with no cards", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Für heute geschafft"
    assert html =~ "Tag 1"
  end

  test "elapsed day keeps counting past 90 days", %{conn: conn, profile: profile} do
    today = Date.utc_today()

    setting = Repo.get_by!(Setting, profile_id: profile.id)
    Repo.update!(Ecto.Changeset.change(setting, start_date: Date.add(today, -120)))

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Tag 121"
    refute html =~ "Tag 90 / 90"
    refute html =~ "Zielzeitraum erreicht"
  end

  test "each browser session sees only its own profile progress", %{
    conn: conn_b,
    profile: profile_b
  } do
    {:ok, profile_a} = Profiles.create_profile(%{"name" => "Profil A"})
    conn_a = build_conn() |> init_test_session(%{"profile_id" => profile_a.id})

    cards =
      Seed.expand_phrase_item(
        %{
          "id" => "p-nachbarn-01",
          "prompt" => "Cue",
          "english" => "Meaning",
          "answer" => "Antwort",
          "explanation" => "Notiz"
        },
        "nachbarn",
        1
      )

    {:ok, _} = Study.import_seed(cards)

    {:ok, custom_a} =
      Study.create_card(profile_a.id, %{
        "prompt" => "Meine Karte A",
        "answer" => "own",
        "track" => "alltag"
      })

    card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")
    {:ok, _} = Study.review_card(profile_a.id, card.id, :good, DateTime.utc_now())

    {:ok, _view_a, html_a} = live(conn_a, ~p"/")
    {:ok, _view_b, html_b} = live(conn_b, ~p"/")

    assert html_a =~ profile_a.name
    assert html_a =~ "1 / 3"
    assert html_b =~ profile_b.name
    assert html_b =~ "0 / 3"

    {:ok, _cards_a, cards_html_a} = live(conn_a, ~p"/karten")
    {:ok, _cards_b, cards_html_b} = live(conn_b, ~p"/karten")

    assert cards_html_a =~ custom_a.prompt
    refute cards_html_b =~ custom_a.prompt
  end
end
