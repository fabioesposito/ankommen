defmodule GermanB1Web.CardsLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Repo, Study}
  alias GermanB1.Study.{Card, CardState}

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

  defp fixture(profile) do
    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{
          "prompt" => "Guten Morgen",
          "answer" => "Good morning",
          "example" => "Guten Morgen, wie geht es Ihnen?",
          "track" => "arbeit",
          "week" => 1
        }),
        seed_card("w01-alltag-01", %{
          "prompt" => "Der Termin",
          "answer" => "the appointment",
          "example" => "Ich habe einen Termin beim Arzt.",
          "track" => "alltag",
          "week" => 1,
          "kind" => "recognize"
        }),
        seed_card("w02-behoerde-01", %{
          "prompt" => "die Unterlagen",
          "answer" => "the documents",
          "example" => "Bringen Sie bitte alle Unterlagen mit.",
          "track" => "behoerde",
          "week" => 2,
          "kind" => "cloze"
        })
      ])

    {:ok, custom} =
      Study.create_card(profile.id, %{
        "prompt" => "Meine Karte",
        "answer" => "my card",
        "example" => "Sonderbeispiel",
        "track" => "sprache"
      })

    %{custom: custom}
  end

  test "lists cards and total count", %{conn: conn, profile: profile} do
    fixture(profile)
    {:ok, _view, html} = live(conn, ~p"/karten")

    assert html =~ "Meine Karte"
    assert html =~ "Guten Morgen"
    assert html =~ "Der Termin"
    assert html =~ "die Unterlagen"
    assert html =~ "4 Karten"
    assert html =~ ~s(id="filter-form")
    assert html =~ ~s(id="card-form")
  end

  test "filters by search text, track, week and state", %{conn: conn, profile: profile} do
    fixture(profile)
    {:ok, view, _html} = live(conn, ~p"/karten")

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "Sonderbeispiel",
          "track" => "all",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Meine Karte"
    refute html =~ "Guten Morgen"
    refute html =~ "Der Termin"
    refute html =~ "die Unterlagen"

    html =
      render_submit(view, "filter", %{
        "filters" => %{"q" => "", "track" => "arbeit", "week" => "all", "state" => "all"}
      })

    assert html =~ "Guten Morgen"
    refute html =~ "Der Termin"
    refute html =~ "Meine Karte"

    html =
      render_submit(view, "filter", %{
        "filters" => %{"q" => "", "track" => "all", "week" => "0", "state" => "all"}
      })

    assert html =~ "Meine Karte"
    refute html =~ "Guten Morgen"
    refute html =~ "die Unterlagen"

    card = Repo.get_by!(Card, external_id: "w01-alltag-01")
    state = Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id)

    Repo.update!(
      Ecto.Changeset.change(state,
        state: :learning,
        due_at: DateTime.utc_now() |> DateTime.truncate(:second)
      )
    )

    html =
      render_submit(view, "filter", %{
        "filters" => %{"q" => "", "track" => "all", "week" => "all", "state" => "learning"}
      })

    assert html =~ "Der Termin"
    refute html =~ "Guten Morgen"
    refute html =~ "Meine Karte"

    html = render_click(view, "reset_filters")
    assert html =~ "Guten Morgen"
    assert html =~ "Meine Karte"
    assert html =~ "4 Karten"
  end

  test "creates a custom card and shows validation errors", %{conn: conn, profile: profile} do
    fixture(profile)
    {:ok, view, _html} = live(conn, ~p"/karten")

    html =
      render_submit(view, "save_card", %{
        "card" => %{
          "prompt" => "  Neuer Satz  ",
          "answer" => " New sentence ",
          "example" => "Das ist ein neuer Satz.",
          "explanation" => "Eigene Notiz",
          "track" => "arbeit"
        }
      })

    assert html =~ "Karte hinzugefügt."
    assert html =~ "Neuer Satz"
    assert html =~ "5 Karten"

    card = Repo.get_by!(Card, prompt: "Neuer Satz")
    assert card.answer == "New sentence"
    assert card.source == :user
    assert card.week == 0
    assert card.kind == :produce
    assert card.track == :arbeit
    assert Repo.get_by!(CardState, card_id: card.id, profile_id: profile.id).state == :new

    html =
      render_submit(view, "save_card", %{
        "card" => %{
          "prompt" => "   ",
          "answer" => "x",
          "example" => "",
          "explanation" => "",
          "track" => "arbeit"
        }
      })

    assert html =~ "Bitte einen Prompt angeben."
    assert Repo.aggregate(Card, :count, :id) == 5
    assert render(view) =~ "5 Karten"

    long_prompt = String.duplicate("a", 501)

    html =
      render_submit(view, "save_card", %{
        "card" => %{
          "prompt" => long_prompt,
          "answer" => "Antwort",
          "example" => "",
          "explanation" => "",
          "track" => "arbeit"
        }
      })

    assert html =~ "Der Prompt darf höchstens 500 Zeichen lang sein."
    refute html =~ "%{count}"
    assert Repo.aggregate(Card, :count, :id) == 5
  end

  test "paginates 50 per page and next-page click loads the rest", %{conn: conn} do
    cards =
      for i <- 1..55 do
        seed_card("w01-arbeit-#{String.pad_leading(Integer.to_string(i), 3, "0")}", %{
          "prompt" => "Karte #{i}",
          "answer" => "Antwort #{i}",
          "example" => "Beispiel #{i}"
        })
      end

    {:ok, _} = Study.import_seed(cards)
    {:ok, view, html} = live(conn, ~p"/karten")

    assert html =~ "55 Karten"
    assert length(Regex.scan(~r/class="card-row"/, html)) == 50
    assert html =~ "Karte 50"
    refute html =~ "Karte 55"

    html = view |> element("#next-page") |> render_click()

    assert html =~ "Karte 51"
    assert html =~ "Karte 55"
    assert length(Regex.scan(~r/class="card-row"/, html)) == 5
    refute html =~ ">Karte 1<"
  end

  test "filters by kind, shows selects and accepts wortschatz custom cards", %{
    conn: conn
  } do
    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Produce prompt", "answer" => "Produce answer"}),
        seed_card("p-nachbarn-01-listen", %{
          "prompt" => "Listen prompt",
          "answer" => "Listen answer",
          "kind" => "listen",
          "track" => "wortschatz",
          "item_key" => "p-nachbarn-01"
        })
      ])

    {:ok, view, html} = live(conn, ~p"/karten")

    assert html =~ ~s(name="filters[kind]")
    assert html =~ ~s(value="listen")
    assert html =~ ~s(value="wortschatz")
    refute html =~ "filters[grammar_topic]"

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "listen",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Listen prompt"
    refute html =~ "Produce prompt"

    html = render_click(view, "reset_filters")
    assert html =~ "Produce prompt"
    assert html =~ "Listen prompt"

    html =
      render_submit(view, "save_card", %{
        "card" => %{
          "prompt" => "Meine Vokabel",
          "answer" => "my word",
          "example" => "Beispiel",
          "explanation" => "",
          "track" => "wortschatz"
        }
      })

    assert html =~ "Karte hinzugefügt."
    card = Repo.get_by!(Card, prompt: "Meine Vokabel")
    assert card.track == :wortschatz
  end

  test "filters by scenario and item_type and shows scenario labels", %{
    conn: conn,
    profile: profile
  } do
    {:ok, _} =
      Study.import_seed([
        seed_card("p-nachbarn-01-produce", %{
          "prompt" => "Phrase prompt",
          "answer" => "Phrase answer",
          "scenario" => "nachbarn",
          "item_type" => "phrase",
          "item_key" => "p-nachbarn-01"
        }),
        seed_card("w-alltag-01-produce", %{
          "prompt" => "Word prompt",
          "answer" => "Word answer",
          "scenario" => "alltag",
          "item_type" => "vocab",
          "item_key" => "w-alltag-01"
        }),
        seed_card("p-nachbarn-01-understand", %{
          "prompt" => "Höre zu und verstehe: Was bedeutet das?",
          "answer" => "How was the weekend?",
          "example" => "Wie war das Wochenende?",
          "kind" => "understand",
          "scenario" => "nachbarn",
          "item_type" => "phrase",
          "item_key" => "p-nachbarn-01"
        })
      ])

    {:ok, _} =
      Study.create_card(profile.id, %{
        "prompt" => "Custom card",
        "answer" => "own",
        "track" => "alltag"
      })

    {:ok, view, html} = live(conn, ~p"/karten")

    assert html =~ ~s(name="filters[scenario]")
    assert html =~ ~s(name="filters[item_type]")
    assert html =~ ~s(value="understand")
    assert html =~ "Verstehen"
    refute html =~ "Modul 0"
    refute html =~ "filter-week"
    assert html =~ "Szenario: Nachbarn &amp; Hund"
    assert html =~ "Szenario: Restaurant, Café &amp; Hotel"
    assert html =~ "Sätze"
    assert html =~ "Wortschatz"

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "all",
          "scenario" => "nachbarn",
          "item_type" => "all",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Phrase prompt"
    refute html =~ "Word prompt"
    refute html =~ "Custom card"

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "all",
          "scenario" => "all",
          "item_type" => "vocab",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Word prompt"
    refute html =~ "Phrase prompt"
    refute html =~ "Custom card"

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "understand",
          "scenario" => "all",
          "item_type" => "all",
          "state" => "all"
        }
      })

    assert html =~ "How was the weekend?"
    refute html =~ "Phrase prompt"
  end

  test "uploads an image for a custom card and shows a thumbnail", %{conn: conn} do
    File.mkdir_p!(GermanB1.Uploads.dir())
    on_exit(fn -> File.rm_rf(GermanB1.Uploads.dir()) end)

    {:ok, view, _html} = live(conn, ~p"/karten")
    assert has_element?(view, "#card-form input[type=file]")

    png = <<137, 80, 78, 71, 13, 10, 26, 10, 42>>

    upload =
      file_input(view, "#card-form", :image, [
        %{name: "hund.png", content: png, type: "image/png"}
      ])

    render_upload(upload, "hund.png")

    html =
      view
      |> form("#card-form", %{
        "card" => %{
          "prompt" => "Mit Bild",
          "answer" => "with image",
          "example" => "",
          "explanation" => "",
          "track" => "alltag"
        }
      })
      |> render_submit()

    assert html =~ "Karte hinzugefügt."
    card = Repo.get_by!(Card, prompt: "Mit Bild")
    assert card.image_path =~ ~r/^[A-Za-z0-9_-]+\.png$/
    assert File.read!(Path.join(GermanB1.Uploads.dir(), card.image_path)) == png
    assert html =~ ~s(src="/uploads/#{card.image_path}")
  end

  test "saves a card without image and flashes when the upload is rejected", %{conn: conn} do
    File.mkdir_p!(GermanB1.Uploads.dir())
    on_exit(fn -> File.rm_rf(GermanB1.Uploads.dir()) end)
    {:ok, view, _html} = live(conn, ~p"/karten")

    upload =
      file_input(view, "#card-form", :image, [
        %{name: "notiz.gif", content: "GIF89a", type: "image/gif"}
      ])

    assert {:error, _reason} = render_upload(upload, "notiz.gif")

    html =
      view
      |> form("#card-form", %{
        "card" => %{
          "prompt" => "Ohne Bild",
          "answer" => "no image",
          "example" => "",
          "explanation" => "",
          "track" => "alltag"
        }
      })
      |> render_submit()

    assert html =~ "Bild konnte nicht gespeichert werden"
    assert html =~ "Bitte ein Bild als JPG, PNG oder WebP wählen."
    card = Repo.get_by!(Card, prompt: "Ohne Bild")
    assert card.image_path == nil
  end

  test "saves a card without image when the upload is too large", %{conn: conn} do
    File.mkdir_p!(GermanB1.Uploads.dir())
    on_exit(fn -> File.rm_rf(GermanB1.Uploads.dir()) end)
    {:ok, view, _html} = live(conn, ~p"/karten")

    upload =
      file_input(view, "#card-form", :image, [
        %{name: "riesig.png", content: :binary.copy("a", 5_000_001), type: "image/png"}
      ])

    assert {:error, _reason} = render_upload(upload, "riesig.png")

    html =
      view
      |> form("#card-form", %{
        "card" => %{
          "prompt" => "Zu großes Bild",
          "answer" => "too large",
          "example" => "",
          "explanation" => "",
          "track" => "alltag"
        }
      })
      |> render_submit()

    assert html =~ "Bild konnte nicht gespeichert werden"
    assert html =~ "Das Bild ist zu groß"
    card = Repo.get_by!(Card, prompt: "Zu großes Bild")
    assert card.image_path == nil
  end
end
