defmodule GermanB1Web.TodayLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias GermanB1.{Missions, MissionSeed, Profiles, Repo, Seed, Study, Uploads}
  alias GermanB1.Missions.Mission
  alias GermanB1.Missions.MissionCard
  alias GermanB1.Study.{Card, Setting}

  defp import_template!(profile, seed_key) do
    template = Enum.find(MissionSeed.load(), &(&1["seed_key"] == seed_key))
    keys = MapSet.new(template["item_keys"])
    cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
    {:ok, _} = Study.import_seed(cards)
    Repo.get_by!(Mission, profile_id: profile.id, seed_key: seed_key)
  end

  test "renders mission-first dashboard with four blocks, capture form and input tip", %{
    conn: conn,
    profile: profile
  } do
    mission = import_template!(profile, "start-nachbarn-begruessen")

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
    refute html =~ "Zielzeitraum erreicht"
    assert html =~ "Dein Weg durch Behörde, Arbeit und Alltag."
    assert html =~ "Lernen starten"
    assert html =~ "Dialoge üben"
    assert html =~ "Fällige Wiederholungen (7 Tage)"
    assert html =~ "Karten gesehen"

    assert html =~ ~s(id="today-mission")
    assert html =~ ~s(id="session-blocks")
    assert html =~ ~s(id="capture-form")
    assert html =~ ~s(id="input-tip")
    assert html =~ mission.title
    assert html =~ mission.situation
    assert html =~ ~s(href="/missionen/#{mission.id}")
    refute html =~ "Noch keine Mission gewählt."
    refute html =~ "Nächste Mission"

    for label <- ["Töne", "Chunks", "Rollenspiel", "Capture", "10 Min", "25 Min", "15 Min"] do
      assert html =~ label
    end

    assert html =~ ~s(href="/toene")
    assert html =~ ~s(href="/lernen")
    assert html =~ ~s(href="/dialoge")
    assert html =~ ~s(href="/coach?mission=#{mission.id}")
    assert html =~ "capture[prompt]"
    assert html =~ "capture[answer]"

    refute html =~ ~s(href="/szenarien/nachbarn")
    refute html =~ ~s(href="/szenarien/arbeit")
    refute html =~ ~s(href="/grammatik")
    refute html =~ "Module &amp; Kategorien"
    refute html =~ "Vokabeln"
    assert html =~ ~s(max="50")
    refute html =~ "Ziel:"

    for day_label <- ~w(Mo Di Mi Do Fr Sa So) do
      assert render(view) =~ day_label
    end

    for path <- [
          "/missionen",
          "/lernen",
          "/dialoge",
          "/szenarien",
          "/karten",
          "/fortschritt",
          "/coach"
        ] do
      assert html =~ ~s(href="#{path}")
    end
  end

  test "shows no-mission state without seed cards and keeps completion state", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Noch keine Mission gewählt."
    assert html =~ ~s(href="/missionen")
    assert html =~ "Für heute geschafft"
    assert html =~ "Tag 1"
    assert html =~ ~s(id="capture-form")
  end

  test "captures a personal card and links it to the current mission", %{
    conn: conn,
    profile: profile
  } do
    mission = import_template!(profile, "start-nachbarn-begruessen")
    {:ok, view, _html} = live(conn, ~p"/")

    html =
      view
      |> form("#capture-form", %{
        "capture" => %{"prompt" => "  Mein Satz  ", "answer" => "  Meine Antwort  "}
      })
      |> render_submit()

    assert html =~ "Karte gespeichert."
    card = Repo.get_by!(Card, prompt: "Mein Satz")
    assert card.answer == "Meine Antwort"
    assert card.source == :user
    assert card.track == :alltag
    assert card.kind == :produce
    assert Repo.get_by!(MissionCard, mission_id: mission.id, card_id: card.id).source == :user
    refute render(view) =~ ~s(value="Mein Satz")

    {:ok, _learn, learn_html} = live(conn, ~p"/lernen")
    assert learn_html =~ "Mein Satz"

    other = GermanB1.Fixtures.profile_fixture(%{name: "Andere"})
    other_conn = build_conn() |> init_test_session(%{"profile_id" => other.id})
    {:ok, _other, other_html} = live(other_conn, ~p"/")
    refute other_html =~ "Mein Satz"
  end

  test "rejects blank capture prompts and answers without creating cards", %{
    conn: conn,
    profile: profile
  } do
    import_template!(profile, "start-nachbarn-begruessen")
    {:ok, view, _html} = live(conn, ~p"/")

    html =
      view
      |> form("#capture-form", %{"capture" => %{"prompt" => "   ", "answer" => "Antwort"}})
      |> render_submit()

    assert html =~ "Bitte einen Prompt angeben."
    assert Repo.aggregate(from(c in Card, where: c.source == :user), :count, :id) == 0

    html =
      view
      |> form("#capture-form", %{"capture" => %{"prompt" => "Prompt", "answer" => "  "}})
      |> render_submit()

    assert html =~ "Bitte eine Antwort angeben."
    assert Repo.aggregate(from(c in Card, where: c.source == :user), :count, :id) == 0
  end

  test "captures an image upload with a personal card", %{conn: conn, profile: profile} do
    import_template!(profile, "start-nachbarn-begruessen")
    File.mkdir_p!(Uploads.dir())
    on_exit(fn -> File.rm_rf(Uploads.dir()) end)

    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "#capture-form input[type=file]")

    png = <<137, 80, 78, 71, 13, 10, 26, 10, 7>>

    upload =
      file_input(view, "#capture-form", :image, [
        %{name: "bild.png", content: png, type: "image/png"}
      ])

    render_upload(upload, "bild.png")

    html =
      view
      |> form("#capture-form", %{
        "capture" => %{"prompt" => "Mit Bild", "answer" => "with image"}
      })
      |> render_submit()

    assert html =~ "Karte gespeichert."
    card = Repo.get_by!(Card, prompt: "Mit Bild")
    assert card.image_path =~ ~r/^[A-Za-z0-9_-]+\.png$/
    assert File.read!(Path.join(Uploads.dir(), card.image_path)) == png

    {:ok, _learn, learn_html} = live(conn, ~p"/lernen")
    assert learn_html =~ ~s(src="/uploads/#{card.image_path}")
  end

  test "saves a capture without image and flashes when the upload is rejected", %{
    conn: conn,
    profile: profile
  } do
    import_template!(profile, "start-nachbarn-begruessen")
    File.mkdir_p!(Uploads.dir())
    on_exit(fn -> File.rm_rf(Uploads.dir()) end)

    {:ok, view, _html} = live(conn, ~p"/")

    upload =
      file_input(view, "#capture-form", :image, [
        %{name: "notiz.gif", content: "GIF89a", type: "image/gif"}
      ])

    assert {:error, _reason} = render_upload(upload, "notiz.gif")

    html =
      view
      |> form("#capture-form", %{
        "capture" => %{"prompt" => "Capture ohne Bild", "answer" => "Antwort"}
      })
      |> render_submit()

    assert html =~ "Bild konnte nicht gespeichert werden"
    assert html =~ "Bitte ein Bild als JPG, PNG oder WebP wählen."
    card = Repo.get_by!(Card, prompt: "Capture ohne Bild")
    assert card.image_path == nil
  end

  test "shows deadline countdown states", %{conn: conn, profile: profile} do
    deadline = import_template!(profile, "behoerde-deadline")
    today = Date.utc_today()

    {:ok, _} =
      Missions.update_mission(profile.id, deadline.id, %{
        "target_date" => Date.to_iso8601(Date.add(today, 10))
      })

    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Behörde in 10 Tagen"
    assert html =~ Calendar.strftime(Date.add(today, 10), "%d.%m.%Y")

    {:ok, _} =
      Missions.update_mission(profile.id, deadline.id, %{
        "target_date" => Date.to_iso8601(today)
      })

    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Behörde: heute"

    {:ok, _} =
      Missions.update_mission(profile.id, deadline.id, %{
        "target_date" => Date.to_iso8601(Date.add(today, -1))
      })

    {:ok, _view, html} = live(conn, ~p"/")
    assert html =~ "Behörde: überfällig"
  end

  test "shows suggested next mission when another mission is current", %{
    conn: conn,
    profile: profile
  } do
    first = import_template!(profile, "start-nachbarn-begruessen")
    second = import_template!(profile, "start-hund-haus")
    {:ok, _} = Missions.set_current(profile.id, second.id)

    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "Nächste Mission"
    assert html =~ first.title
    assert html =~ ~s(href="/missionen")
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
          "id" => "p-nachbarn-99",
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

    card = Repo.get_by!(Card, external_id: "p-nachbarn-99-produce")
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
