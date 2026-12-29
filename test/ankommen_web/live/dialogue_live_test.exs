defmodule AnkommenWeb.DialogueLiveTest do
  use AnkommenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Ankommen.{Repo, Seed}
  alias Ankommen.Study.Review

  setup do
    previous = System.get_env("DEEPSEEK_API_KEY")

    on_exit(fn ->
      if previous,
        do: System.put_env("DEEPSEEK_API_KEY", previous),
        else: System.delete_env("DEEPSEEK_API_KEY")
    end)

    :ok
  end

  test "lists 12 dialogues grouped by four scenarios", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dialoge")

    assert html =~ "Dialoge"
    assert html =~ "Nachbarn &amp; Hund"
    assert html =~ "Restaurant, Café &amp; Hotel"
    assert html =~ "Bürgeramt &amp; Ausländerbehörde"
    assert html =~ "Fintech-Team"
    assert html =~ ~s(href="/dialoge/d-nachbarn-01")
    assert html =~ "Im Treppenhaus"
    assert length(Regex.scan(~r/href="\/dialoge\/d-/, html)) == 12
  end

  test "partner turns are audio-first, text and translation toggles work, typed fallback works without key",
       %{conn: conn} do
    System.delete_env("DEEPSEEK_API_KEY")

    {:ok, view, html} = live(conn, ~p"/dialoge/d-nachbarn-01")

    assert html =~ "Im Treppenhaus"
    assert html =~ "Begrüße die Nachbarin"
    assert html =~ ~s(data-autoplay="Hallo! Wie war dein Wochenende?")
    assert html =~ "Abspielen"
    assert html =~ "Langsam"
    assert html =~ "Text anzeigen"
    assert html =~ "Übersetzung"
    assert html =~ "Weiter"
    refute html =~ ">Hallo! Wie war dein Wochenende?<"
    refute html =~ ">Hi! How was your weekend?<"

    html = render_click(view, "toggle_text")
    assert html =~ ">Hallo! Wie war dein Wochenende?<"
    assert html =~ "Text verbergen"
    refute html =~ ">Hi! How was your weekend?<"

    html = render_click(view, "toggle_translation")
    assert html =~ ">Hi! How was your weekend?<"
    assert html =~ "Übersetzung verbergen"

    html = render_click(view, "reveal")
    assert html =~ ">Hallo! Wie war dein Wochenende?<"

    html = render_click(view, "next_turn")
    assert html =~ "Tell her your weekend was relaxing."
    refute html =~ ">My weekend was very relaxing, thanks.<"
    refute html =~ ">Mein Wochenende war sehr entspannt, danke.<"
    assert html =~ "Mikrofon benötigt DEEPSEEK_API_KEY — du kannst tippen."
    refute html =~ "data-mic-button"

    html = render_submit(view, "check_answer", %{"transcript" => "   "})
    assert html =~ "Bitte nimm zuerst etwas auf oder tippe eine Antwort."
    refute html =~ ">Mein Wochenende war sehr entspannt, danke.<"

    html = render_submit(view, "check_answer", %{"transcript" => "Mein Wochenende"})
    assert html =~ "Fehlt:"
    assert html =~ ">Mein Wochenende war sehr entspannt, danke.<"
    assert html =~ ">My weekend was very relaxing, thanks.<"
    assert html =~ "Weiter"
    assert Repo.aggregate(Review, :count, :id) == 0
  end

  test "full dialogue walkthrough completes, restarts and never writes reviews or states", %{
    conn: conn
  } do
    System.delete_env("DEEPSEEK_API_KEY")
    {:ok, view, _html} = live(conn, ~p"/dialoge/d-nachbarn-01")

    # 8 turns: partner, you, partner, you ...
    for turn_index <- 0..7 do
      if rem(turn_index, 2) == 0 do
        render_click(view, "next_turn")
      else
        render_click(view, "reveal_answer")
        render_click(view, "next_turn")
      end
    end

    html = render(view)
    assert html =~ "Dialog beendet"
    assert html =~ "Nochmal starten"
    assert Repo.aggregate(Review, :count, :id) == 0

    html = render_click(view, "restart")
    assert html =~ "Text anzeigen"
    refute html =~ "Dialog beendet"
  end

  test "with key shows mic, appends transcript, keeps turn on voice error and checks full answer",
       %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-test")
    {:ok, view, _html} = live(conn, ~p"/dialoge/d-nachbarn-01")

    html = render_click(view, "next_turn")
    assert html =~ ~s(phx-hook="VoiceInput")
    assert html =~ "data-mic-button"
    assert html =~ "data-voice-status"

    html =
      view
      |> element("#dialogue-voice")
      |> render_hook("transcript", %{"text" => "Mein Wochenende war sehr entspannt"})

    assert html =~ "Mein Wochenende war sehr entspannt"

    view
    |> element("#dialogue-voice")
    |> render_hook("voice_error", %{"message" => "Bitte Mikrofonzugriff erlauben."})

    html = render(view)
    assert html =~ "Bitte Mikrofonzugriff erlauben."
    assert html =~ "Tell her your weekend was relaxing."

    html =
      render_submit(view, "check_answer", %{
        "transcript" => "Mein Wochenende war sehr entspannt, danke."
      })

    assert html =~ ">Mein Wochenende war sehr entspannt, danke.<"
    assert html =~ "Weiter"
    assert Repo.aggregate(Review, :count, :id) == 0
  end

  test "unknown dialogue renders friendly not found state", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dialoge/nope")
    assert html =~ "Dialog nicht gefunden"
    assert html =~ ~s(href="/dialoge")
  end

  test "filters dialogues by scenario query and links back to all dialogues", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dialoge?scenario=alltag")

    assert html =~ "Restaurant, Café &amp; Hotel"
    refute html =~ "Nachbarn &amp; Hund"
    refute html =~ ~s(href="/dialoge/d-nachbarn-01")
    assert html =~ ~s(href="/dialoge/d-alltag-01")
    assert html =~ ~s(href="/dialoge")
    assert html =~ "Alle Dialoge"
    assert length(Regex.scan(~r/href="\/dialoge\/d-/, html)) == 3

    {:ok, _view, html} = live(conn, ~p"/dialoge?scenario=bogus")
    assert length(Regex.scan(~r/href="\/dialoge\/d-/, html)) == 12
    refute html =~ "Alle Dialoge"
  end

  test "every scenario dialogue data is reachable", %{conn: conn} do
    for scenario <- Seed.load_scenarios(), dialogue <- scenario["dialogues"] do
      {:ok, view, html} = live(conn, ~p"/dialoge/#{dialogue["id"]}")
      assert html =~ dialogue["title"]
      assert html =~ String.replace(scenario["title"], "&", "&amp;")
      assert render(view) =~ "Text anzeigen"
    end
  end
end
