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
        "prompt" => "Prompt #{id}",
        "answer" => "Answer #{id}",
        "example" => "Example #{id}",
        "explanation" => "Explanation #{id}"
      },
      attrs
    )
  end

  defp fixture do
    Study.get_settings(Date.utc_today())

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
      Study.create_card(%{
        "prompt" => "Meine Karte",
        "answer" => "my card",
        "example" => "Sonderbeispiel",
        "track" => "sprache"
      })

    %{custom: custom}
  end

  test "lists cards and total count", %{conn: conn} do
    fixture()
    {:ok, _view, html} = live(conn, ~p"/karten")

    assert html =~ "Meine Karte"
    assert html =~ "Guten Morgen"
    assert html =~ "Der Termin"
    assert html =~ "die Unterlagen"
    assert html =~ "4 Karten"
    assert html =~ ~s(id="filter-form")
    assert html =~ ~s(id="card-form")
  end

  test "filters by search text, track, week and state", %{conn: conn} do
    fixture()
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
    state = Repo.get_by!(CardState, card_id: card.id)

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

  test "creates a custom card and shows validation errors", %{conn: conn} do
    fixture()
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
    assert Repo.get_by!(CardState, card_id: card.id).state == :new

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
    Study.get_settings(Date.utc_today())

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

  test "filters by kind and grammar topic, shows selects and accepts wortschatz custom cards", %{
    conn: conn
  } do
    Study.get_settings(Date.utc_today())

    {:ok, _} =
      Study.import_seed([
        seed_card("w01-arbeit-01", %{"prompt" => "Produce prompt", "answer" => "Produce answer"}),
        seed_card("v0001-listen", %{
          "prompt" => "Listen prompt",
          "answer" => "Listen answer",
          "kind" => "listen",
          "track" => "wortschatz",
          "item_key" => "v0001"
        }),
        seed_card("g-perfekt-01", %{
          "prompt" => "Grammar prompt",
          "answer" => "Grammar answer",
          "grammar_topic" => "perfekt",
          "track" => "sprache"
        })
      ])

    {:ok, view, html} = live(conn, ~p"/karten")

    assert html =~ ~s(name="filters[kind]")
    assert html =~ ~s(name="filters[grammar_topic]")
    assert html =~ ~s(value="listen")
    assert html =~ "Perfekt"
    assert html =~ ~s(value="wortschatz")

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "listen",
          "grammar_topic" => "all",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Listen prompt"
    refute html =~ "Produce prompt"
    refute html =~ "Grammar prompt"

    html =
      render_submit(view, "filter", %{
        "filters" => %{
          "q" => "",
          "track" => "all",
          "kind" => "all",
          "grammar_topic" => "perfekt",
          "week" => "all",
          "state" => "all"
        }
      })

    assert html =~ "Grammar prompt"
    refute html =~ "Listen prompt"

    html = render_click(view, "reset_filters")
    assert html =~ "Produce prompt"
    assert html =~ "Listen prompt"
    assert html =~ "Grammar prompt"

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
end
