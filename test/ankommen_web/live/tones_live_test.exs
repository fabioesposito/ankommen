defmodule AnkommenWeb.TonesLiveTest do
  use AnkommenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Ankommen.{MissionSeed, Repo, Seed, SoundDrill, Study}
  alias Ankommen.Missions.Mission

  defp import_template!(profile, seed_key) do
    template = Enum.find(MissionSeed.load(), &(&1["seed_key"] == seed_key))
    keys = MapSet.new(template["item_keys"])
    cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
    {:ok, _} = Study.import_seed(cards)
    Repo.get_by!(Mission, profile_id: profile.id, seed_key: seed_key)
  end

  defp html_escape(text), do: Phoenix.HTML.html_escape(text) |> Phoenix.HTML.safe_to_string()

  test "renders pair drill, fallback text, sounds table and nav", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/toene")

    assert html =~ "Töne"
    assert html =~ ~s(id="pair-drill")
    assert html =~ "Welches Wort hörst du?"
    assert html =~ "data-speak="
    assert html =~ ~s(data-rate="0.7")
    assert html =~ ~s(id="tts-fallback")
    assert html =~ "Kein Vorlesen möglich?"
    assert html =~ ~s(id="sounds")
    assert html =~ ~s(id="backchains")
    assert html =~ "Wähle eine Mission, um Sätze zu üben."
    assert html =~ ~s(href="/toene")
    assert view |> element(~s(a[href="/toene"])) |> render() =~ "is-active"
  end

  test "answers pairs correctly or incorrectly and advances through the round", %{
    conn: conn,
    profile: profile
  } do
    today = Date.utc_today()
    drill = SoundDrill.drill(profile.id, today)
    first = hd(drill.pairs)
    correct = SoundDrill.target_choice(first, today)
    wrong = if correct == "a", do: "b", else: "a"

    {:ok, view, html} = live(conn, ~p"/toene")
    assert html =~ ~s(data-pair-id="#{first["id"]}")
    refute html =~ "Richtig!"
    refute html =~ "Fast!"

    html = render_click(view, "answer_pair", %{"choice" => wrong})
    assert html =~ "Fast!"
    assert html =~ html_escape(first["hint"])
    assert html =~ html_escape(first["a"])
    assert html =~ html_escape(first["b"])
    assert html =~ html_escape(first["ipa_a"])
    assert html =~ html_escape(first["ipa_b"])

    {:ok, view2, _html} = live(conn, ~p"/toene")
    html = render_click(view2, "answer_pair", %{"choice" => correct})
    assert html =~ "Richtig!"
    assert html =~ "Weiter"

    html = render_click(view2, "next_pair")
    second = Enum.at(drill.pairs, 1)
    assert html =~ ~s(data-pair-id="#{second["id"]}")
    refute html =~ "Richtig!"

    for pair <- Enum.drop(drill.pairs, 1) do
      choice = SoundDrill.target_choice(pair, today)
      render_click(view2, "answer_pair", %{"choice" => choice})
      render_click(view2, "next_pair")
    end

    html = render(view2)
    assert html =~ ~s(id="pair-complete")
    assert html =~ "Töne geschafft."
  end

  test "renders mission backchains with segment buttons", %{conn: conn, profile: profile} do
    import_template!(profile, "start-nachbarn-begruessen")
    today = Date.utc_today()
    drill = SoundDrill.drill(profile.id, today)
    assert [first | _] = drill.backchains

    {:ok, view, _html} = live(conn, ~p"/toene")
    backchains_html = view |> element("#backchains") |> render()

    refute backchains_html =~ "Wähle eine Mission, um Sätze zu üben."

    for %{sentence: sentence, segments: segments} <- drill.backchains do
      assert backchains_html =~ html_escape(sentence)

      for segment <- segments do
        assert backchains_html =~ ~s(data-speak="#{html_escape(segment)}")
      end
    end

    assert backchains_html =~ ~s(data-speak="#{html_escape(first.sentence)}")
  end
end
