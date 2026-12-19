defmodule GermanB1Web.StudyLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Seed, Study}
  alias GermanB1.Study.{Card, CardState, Review}

  defp seed_card(id, attrs) do
    Map.merge(
      %{
        "id" => id,
        "week" => 1,
        "track" => "arbeit",
        "kind" => "produce",
        "scenario" => "nachbarn",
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

  describe "listen, speak and filtered sessions" do
    setup do
      previous = System.get_env("DEEPSEEK_API_KEY")

      on_exit(fn ->
        if previous,
          do: System.put_env("DEEPSEEK_API_KEY", previous),
          else: System.delete_env("DEEPSEEK_API_KEY")
      end)

      :ok
    end

    defp listen_card(id, attrs \\ %{}) do
      seed_card(id, %{
        "kind" => "listen",
        "prompt" => "Höre und schreibe den Satz.",
        "answer" => "Die Frist läuft am Freitag ab.",
        "example" => "Die Frist läuft am Freitag ab.",
        "track" => "wortschatz",
        "item_key" => "v0001"
      })
      |> Map.merge(attrs)
    end

    test "listen session renders controls and auto-rates correct dictation as Good", %{conn: conn} do
      Study.get_settings(Date.utc_today())
      {:ok, _} = Study.import_seed([listen_card("v0001-listen")])

      {:ok, view, html} = live(conn, ~p"/hoeren")

      assert html =~ "Hören"
      assert html =~ "Höre und schreibe den Satz."
      assert html =~ "Abspielen"
      assert html =~ "Prüfen"
      assert html =~ "Antwort zeigen"
      assert html =~ ~s(phx-hook="StudyKeys")
      assert html =~ ~s(data-speak="Die Frist läuft am Freitag ab.")
      refute html =~ "Nochmal"

      html =
        render_submit(view, "check_listen", %{"answer" => " die frist läuft am freitag ab! "})

      assert html =~ "Höre und schreibe den Satz."
      assert html =~ "1 heute wiederholt"
      assert [%Review{rating: 3, prev_state: :new}] = Repo.all(Review)
      assert Repo.aggregate(Review, :count, :id) == 1
    end

    test "wrong dictation shows diff and Again button and records one Again only after confirm",
         %{
           conn: conn
         } do
      Study.get_settings(Date.utc_today())
      {:ok, _} = Study.import_seed([listen_card("v0001-listen")])

      {:ok, view, _html} = live(conn, ~p"/hoeren")

      html = render_submit(view, "check_listen", %{"answer" => "Die Frist laeuft ab."})

      assert html =~ "Die Frist läuft am Freitag ab."
      assert html =~ "Nicht ganz"
      assert html =~ "Nochmal"
      assert html =~ "diff-del"
      assert html =~ "diff-ins"
      assert Repo.aggregate(Review, :count, :id) == 0

      html = render_click(view, "handle_key", %{"key" => "3"})
      assert Repo.aggregate(Review, :count, :id) == 0
      assert html =~ "Nochmal"

      html = render_click(view, "rate", %{"rating" => "1"})
      assert [%Review{rating: 1, prev_state: :new}] = Repo.all(Review)
      assert html =~ "Höre und schreibe den Satz."
      assert Repo.aggregate(Review, :count, :id) == 1
    end

    test "listen skip reveal shows rating grid and records the chosen rating", %{conn: conn} do
      Study.get_settings(Date.utc_today())
      {:ok, _} = Study.import_seed([listen_card("v0001-listen")])

      {:ok, view, _html} = live(conn, ~p"/hoeren")
      html = render_click(view, "reveal")

      assert html =~ "Nochmal"
      assert html =~ "Gut"
      assert html =~ "Die Frist läuft am Freitag ab."

      render_click(view, "rate", %{"rating" => "3"})
      assert [%Review{rating: 3}] = Repo.all(Review)
    end

    test "speak tab shows setup hint when ASR is unconfigured", %{conn: conn} do
      System.delete_env("DEEPSEEK_API_KEY")
      Study.get_settings(Date.utc_today())

      {:ok, _view, html} = live(conn, ~p"/sprechen")

      assert html =~ "Sprechen"
      assert html =~ "speak-setup"
      assert html =~ "Sprechen ist nicht aktiviert"
      assert html =~ "DEEPSEEK_API_KEY"
      assert html =~ "./run.sh"
      refute html =~ "data-mic-button"
    end

    test "speak session handles transcript, blank check, hint, self-rating and voice errors", %{
      conn: conn
    } do
      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      Study.get_settings(Date.utc_today())

      {:ok, _} =
        Study.import_seed([
          seed_card("v0001-speak", %{
            "kind" => "speak",
            "prompt" => "Can you help me? (formal)",
            "answer" => "Können Sie mir helfen?",
            "example" => "Können Sie mir bitte helfen?",
            "track" => "wortschatz",
            "item_key" => "v0001"
          })
        ])

      {:ok, view, html} = live(conn, ~p"/sprechen")

      assert html =~ "Can you help me? (formal)"
      assert html =~ ~s(phx-hook="VoiceInput")
      assert html =~ "data-mic-button"
      assert html =~ "data-voice-status"
      assert html =~ "Prüfen"
      assert html =~ "Antwort zeigen"

      html =
        view
        |> element("#speak-card")
        |> render_hook("transcript", %{"text" => "Können Sie mir helfen"})

      assert html =~ "Können Sie mir helfen"

      html = render_submit(view, "check_speak", %{"transcript" => "   "})
      assert html =~ "Bitte nimm zuerst etwas auf."
      refute html =~ "Empfehlung:"
      assert Repo.aggregate(Review, :count, :id) == 0

      html = render_submit(view, "check_speak", %{"transcript" => "Können Sie mir helfen"})
      assert html =~ "Können Sie mir helfen?"
      assert html =~ "Empfehlung: Gut"
      assert html =~ "speak-matched"
      assert Repo.aggregate(Review, :count, :id) == 0

      render_click(view, "rate", %{"rating" => "3"})
      assert [%Review{rating: 3, prev_state: :new}] = Repo.all(Review)
    end

    test "speak missing words suggestion is Again and voice errors stay on the card", %{
      conn: conn
    } do
      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      Study.get_settings(Date.utc_today())

      {:ok, _} =
        Study.import_seed([
          seed_card("v0001-speak", %{
            "kind" => "speak",
            "prompt" => "Can you help me? (formal)",
            "answer" => "Können Sie mir helfen?",
            "track" => "wortschatz",
            "item_key" => "v0001"
          })
        ])

      {:ok, view, _html} = live(conn, ~p"/sprechen")

      view
      |> element("#speak-card")
      |> render_hook("voice_error", %{"message" => "Bitte Mikrofonzugriff erlauben."})

      html = render(view)
      assert html =~ "Bitte Mikrofonzugriff erlauben."
      assert html =~ "Can you help me? (formal)"

      html = render_submit(view, "check_speak", %{"transcript" => "Können Sie"})
      assert html =~ "Empfehlung: Nochmal"
      assert html =~ "Können Sie mir helfen?"
      assert Repo.aggregate(Review, :count, :id) == 0
    end

    test "main session includes speak only when configured", %{conn: conn} do
      System.delete_env("DEEPSEEK_API_KEY")
      Study.get_settings(Date.utc_today())

      {:ok, _} =
        Study.import_seed([
          seed_card("v0001-produce", %{
            "prompt" => "die Frist",
            "track" => "wortschatz",
            "item_key" => "v0001"
          }),
          seed_card("v0001-speak", %{
            "kind" => "speak",
            "prompt" => "Speak card prompt",
            "answer" => "die Frist",
            "track" => "wortschatz",
            "item_key" => "v0001"
          })
        ])

      {:ok, _view, html} = live(conn, ~p"/lernen")
      refute html =~ "Speak card prompt"
      assert html =~ "Noch 1 Karten"

      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      {:ok, _view, html} = live(conn, ~p"/lernen")
      assert html =~ "Noch 2 Karten"
    end

    test "layout navigation includes Hören and Sprechen but no Grammatik", %{conn: conn} do
      Study.get_settings(Date.utc_today())
      {:ok, _view, html} = live(conn, ~p"/")

      assert html =~ ~s(href="/hoeren")
      assert html =~ ~s(href="/sprechen")
      refute html =~ ~s(href="/grammatik")
    end
  end

  describe "scenario filters and understand cards" do
    test "filters study queue by scenario and item_type and excludes custom cards in scenario sessions",
         %{conn: conn} do
      Study.get_settings(Date.utc_today())
      Study.update_settings(%{"new_per_day" => "50"})

      nachbarn_phrase =
        Seed.expand_phrase_item(
          %{
            "id" => "p-nachbarn-01",
            "prompt" => "Ask how the weekend was.",
            "english" => "How was the weekend?",
            "answer" => "Wie war das Wochenende?",
            "explanation" => "Frage"
          },
          "nachbarn",
          1
        )

      nachbarn_word =
        Seed.expand_word_item(
          %{
            "id" => "w-nachbarn-01",
            "type" => "noun",
            "term" => "die Nachbarschaft",
            "prompt" => "the neighborhood",
            "example" => "Die Nachbarschaft ist freundlich.",
            "explanation" => "die Nachbarschaft, -en"
          },
          "nachbarn",
          1
        )

      alltag_word =
        Seed.expand_word_item(
          %{
            "id" => "w-alltag-01",
            "type" => "noun",
            "term" => "das Hotel",
            "prompt" => "the hotel",
            "example" => "Das Hotel ist zentral.",
            "explanation" => "das Hotel, -s"
          },
          "alltag",
          2
        )

      {:ok, _} = Study.import_seed(nachbarn_phrase ++ nachbarn_word ++ alltag_word)

      {:ok, _} =
        Study.create_card(%{
          "prompt" => "Custom phrase",
          "answer" => "eigene",
          "track" => "alltag"
        })

      {:ok, _view, html} = live(conn, ~p"/lernen")
      assert html =~ "Noch 8 Karten"

      {:ok, _view, html} = live(conn, ~p"/lernen?scenario=nachbarn")
      assert html =~ "Szenario: Nachbarn &amp; Hund"
      assert html =~ "Noch 5 Karten"

      {:ok, _view, html} = live(conn, ~p"/lernen?scenario=nachbarn&item_type=phrase")
      assert html =~ "Noch 3 Karten"

      {:ok, _view, html} = live(conn, ~p"/lernen?item_type=vocab")
      assert html =~ "Noch 4 Karten"

      {:ok, _view, html} = live(conn, ~p"/hoeren?scenario=nachbarn")
      assert html =~ "Noch 2 Karten"

      {:ok, _view, html} = live(conn, ~p"/lernen?scenario=unbekannt")
      assert html =~ "Runde beendet"
    end

    test "understand card plays German audio, hides English answer until reveal and records one review",
         %{conn: conn} do
      Study.get_settings(Date.utc_today())

      understand =
        %{
          "id" => "p-nachbarn-01-understand",
          "week" => 1,
          "track" => "wortschatz",
          "kind" => "understand",
          "prompt" => "Höre zu und verstehe: Was bedeutet das?",
          "answer" => "How was the weekend?",
          "example" => "Wie war das Wochenende?",
          "explanation" => "Frage",
          "item_key" => "p-nachbarn-01",
          "scenario" => "nachbarn",
          "item_type" => "phrase"
        }

      {:ok, _} = Study.import_seed([understand])

      {:ok, view, html} = live(conn, ~p"/lernen?scenario=nachbarn&item_type=phrase")

      assert html =~ "Höre zu und verstehe: Was bedeutet das?"
      assert html =~ "Verstehen"
      assert html =~ ~s(phx-hook="AutoplaySpeech")
      assert html =~ ~s(data-autoplay="Wie war das Wochenende?")
      assert html =~ ~s(data-speak="Wie war das Wochenende?")
      assert html =~ "Abspielen"
      assert html =~ "Antwort zeigen"
      refute html =~ "How was the weekend?"

      html = render_click(view, "reveal")
      assert html =~ "How was the weekend?"
      assert html =~ "Wie war das Wochenende?"
      assert html =~ "Nochmal hören"
      assert html =~ "Nochmal"
      assert html =~ "Gut"

      render_click(view, "rate", %{"rating" => "3"})
      assert [%Review{rating: 3, prev_state: :new}] = Repo.all(Review)
    end
  end
end
