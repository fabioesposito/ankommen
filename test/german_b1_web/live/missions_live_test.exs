defmodule GermanB1Web.MissionsLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{MissionSeed, Missions, Repo, Seed, Study}
  alias GermanB1.Missions.Mission
  alias GermanB1.Study.Setting

  @template_keys ~w(
    start-nachbarn-begruessen
    start-hund-haus
    start-cafe-restaurant
    travel-einladung-haus
  )

  defp expected_templates do
    templates = MissionSeed.load() |> Enum.filter(&(&1["seed_key"] in @template_keys))
    keys = templates |> Enum.flat_map(& &1["item_keys"]) |> MapSet.new()

    MissionSeed.load()
    |> Enum.filter(fn template ->
      Enum.any?(template["item_keys"], &MapSet.member?(keys, &1))
    end)
  end

  defp import_templates do
    templates = MissionSeed.load() |> Enum.filter(&(&1["seed_key"] in @template_keys))
    keys = templates |> Enum.flat_map(& &1["item_keys"]) |> MapSet.new()
    cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
    {:ok, _} = Study.import_seed(cards)
    :ok
  end

  defp mission_by_key(profile_id, seed_key) do
    Repo.get_by!(Mission, profile_id: profile_id, seed_key: seed_key)
  end

  describe "missions list page" do
    test "renders seeded missions in order, current mission, progress and nav", %{
      conn: conn,
      profile: profile
    } do
      import_templates()
      {:ok, view, html} = live(conn, ~p"/missionen")

      assert html =~ "Missionen"
      assert html =~ ~s(href="/missionen")

      titles = Enum.map(expected_templates(), &String.replace(&1["title"], "&", "&amp;"))
      positions = for title <- titles, do: :binary.match(html, title)
      assert Enum.all?(positions, &(&1 != :nomatch))
      assert positions == Enum.sort(positions)

      current = Missions.current_mission(profile.id)
      assert current.seed_key == "start-nachbarn-begruessen"
      current_html = view |> element("#current-mission") |> render()
      assert current_html =~ current.title

      first = mission_by_key(profile.id, "start-nachbarn-begruessen")
      progress = Missions.progress(profile.id, first.id)
      row_html = view |> element("#mission-#{first.id}") |> render()
      assert row_html =~ "0 / #{progress.total}"
      assert row_html =~ ~s(href="/missionen/#{first.id}")
      assert row_html =~ "Details"

      {:ok, _today, today_html} = live(conn, ~p"/")
      assert today_html =~ ~s(href="/missionen")
    end

    test "creates a custom mission and shows validation errors", %{conn: conn, profile: profile} do
      import_templates()
      {:ok, view, _html} = live(conn, ~p"/missionen")
      before_count = length(Missions.list_missions(profile.id))

      html =
        view
        |> form("#mission-form", %{
          "mission" => %{"title" => "  Abend an der Bar  ", "situation" => "  Small Talk  "}
        })
        |> render_submit()

      assert html =~ "Mission angelegt."
      missions = Missions.list_missions(profile.id)
      assert length(missions) == before_count + 1
      custom = List.last(missions)
      assert custom.title == "Abend an der Bar"
      assert custom.situation == "Small Talk"
      assert custom.arc == "custom"
      assert html =~ "Abend an der Bar"

      html =
        view
        |> form("#mission-form", %{
          "mission" => %{"title" => "   ", "situation" => "   "}
        })
        |> render_submit()

      assert html =~ "Bitte einen Titel angeben."
      assert html =~ "Bitte eine Situation angeben."
      assert length(Missions.list_missions(profile.id)) == before_count + 1
    end

    test "sets another mission as current", %{conn: conn, profile: profile} do
      import_templates()
      {:ok, view, _html} = live(conn, ~p"/missionen")
      target = mission_by_key(profile.id, "start-hund-haus")

      html = render_click(view, "set_current", %{"id" => Integer.to_string(target.id)})
      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == target.id
      current_html = view |> element("#current-mission") |> render()
      assert current_html =~ String.replace(target.title, "&", "&amp;")
      assert html =~ "Aktuelle Mission"
    end

    test "completing the current mission advances and reopening restores it", %{
      conn: conn,
      profile: profile
    } do
      import_templates()
      {:ok, view, _html} = live(conn, ~p"/missionen")

      current = Missions.current_mission(profile.id)
      html = render_click(view, "complete", %{"id" => Integer.to_string(current.id)})
      assert Repo.get!(Mission, current.id).done_at != nil

      suggested = Missions.suggested_mission(profile.id)
      assert Repo.get_by!(Setting, profile_id: profile.id).current_mission_id == suggested.id
      assert suggested.id != current.id
      assert html =~ "Wieder öffnen"

      row_html = view |> element("#mission-#{current.id}") |> render()
      assert row_html =~ "Wieder öffnen"

      html = render_click(view, "reopen", %{"id" => Integer.to_string(current.id)})
      assert Repo.get!(Mission, current.id).done_at == nil
      assert html =~ "Erledigt"

      refute render(view) =~ "Wieder öffnen"
    end

    test "sets, clears and rejects a target date; overdue renders without locking", %{
      conn: conn,
      profile: profile
    } do
      import_templates()
      {:ok, view, _html} = live(conn, ~p"/missionen")
      mission = mission_by_key(profile.id, "start-hund-haus")

      html =
        render_submit(view, "set_target", %{
          "id" => Integer.to_string(mission.id),
          "date" => "2027-06-01"
        })

      assert Repo.get!(Mission, mission.id).target_date == ~D[2027-06-01]
      days = Date.diff(~D[2027-06-01], Date.utc_today())
      assert html =~ "noch #{days} Tage"

      html =
        render_submit(view, "set_target", %{
          "id" => Integer.to_string(mission.id),
          "date" => ""
        })

      assert Repo.get!(Mission, mission.id).target_date == nil
      assert html =~ "Datum gespeichert."

      html =
        render_submit(view, "set_target", %{
          "id" => Integer.to_string(mission.id),
          "date" => "nope"
        })

      assert html =~ "Bitte ein gültiges Datum angeben."
      assert Repo.get!(Mission, mission.id).target_date == nil

      yesterday = Date.add(Date.utc_today(), -1)

      html =
        render_submit(view, "set_target", %{
          "id" => Integer.to_string(mission.id),
          "date" => Date.to_iso8601(yesterday)
        })

      assert html =~ "überfällig"
      assert html =~ "Erledigt"
      assert view |> element("#mission-#{mission.id}") |> render() =~ "überfällig"
    end
  end
end
