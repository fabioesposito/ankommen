defmodule GermanB1Web.ProgressLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Seed, Study}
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

  defp word_cards(slug, week, id) do
    Seed.expand_word_item(
      %{
        "id" => id,
        "type" => "noun",
        "term" => "die Sache #{id}",
        "prompt" => "the thing #{id}",
        "example" => "Die Sache #{id} ist gut.",
        "explanation" => "die Sache, -n"
      },
      slug,
      week
    )
  end

  test "renders scenario progress, skills, custom cards, forecast and activity", %{
    conn: conn,
    profile: profile
  } do
    {:ok, _} =
      Study.import_seed(
        phrase_cards("nachbarn", 1, "p-nachbarn-01") ++
          word_cards("nachbarn", 1, "w-nachbarn-01") ++
          word_cards("alltag", 2, "w-alltag-01")
      )

    {:ok, _custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Eigene Karte",
        "answer" => "own",
        "track" => "alltag"
      })

    card = Repo.get_by!(Card, external_id: "p-nachbarn-01-produce")

    {:ok, _} =
      Study.review_card(
        profile.id,
        card.id,
        :good,
        DateTime.utc_now() |> DateTime.truncate(:second)
      )

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 1"
    refute html =~ "Tag 1 / 90"
    refute html =~ "/ 300"
    refute html =~ "300er"
    refute html =~ "Zielzeitraum erreicht"
    refute html =~ "Ziel:"
    refute html =~ "Grammatik"
    refute html =~ "12 Module"
    refute html =~ "Wochen-Plan"
    assert html =~ "1 / 7"
    assert html =~ "Karten gesehen"
    assert html =~ "Eigene Karten"
    assert html =~ "Heute wiederholt"
    assert html =~ "Wiederholungen gesamt"
    assert html =~ "Plan-Fortschritt"
    assert html =~ "Fällige Wiederholungen (7 Tage)"

    for label <- [
          "Nachbarn &amp; Hund",
          "Restaurant, Café &amp; Hotel",
          "Bürgeramt &amp; Ausländerbehörde",
          "Fintech-Team",
          "Sätze",
          "Wörter",
          "Produzieren",
          "Sprechen",
          "Verstehen",
          "Hören"
        ] do
      assert html =~ label
    end

    assert html =~ ~s(href="/szenarien/nachbarn")
    assert html =~ "0 / 1"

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

  test "elapsed day keeps counting past 90 days", %{conn: conn, profile: profile} do
    today = Date.utc_today()
    setting = Repo.get_by!(Setting, profile_id: profile.id)
    Repo.update!(Ecto.Changeset.change(setting, start_date: Date.add(today, -120)))

    {:ok, _view, html} = live(conn, ~p"/fortschritt")

    assert html =~ "Tag 121"
    refute html =~ "Tag 90 / 90"
    refute html =~ "Zielzeitraum erreicht"
  end
end
