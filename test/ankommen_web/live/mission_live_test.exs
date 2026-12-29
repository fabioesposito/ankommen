defmodule AnkommenWeb.MissionLiveTest do
  use AnkommenWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias Ankommen.{Missions, MissionSeed, Profiles, Repo, Seed, Study}
  alias Ankommen.Missions.{ChecklistItem, Mission, MissionCard}
  alias Ankommen.Study.Card

  defp import_template!(profile, seed_key) do
    template = Enum.find(MissionSeed.load(), &(&1["seed_key"] == seed_key))
    keys = MapSet.new(template["item_keys"])
    cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
    {:ok, _} = Study.import_seed(cards)
    Repo.get_by!(Mission, profile_id: profile.id, seed_key: seed_key)
  end

  defp html_escape(text), do: Phoenix.HTML.html_escape(text) |> Phoenix.HTML.safe_to_string()

  defp checklist_items(mission_id) do
    Repo.all(
      from c in ChecklistItem,
        where: c.mission_id == ^mission_id,
        order_by: [asc: c.position, asc: c.id]
    )
  end

  describe "mission detail" do
    test "shows seeded mission, target date, checklist, cards, progress and links", %{
      conn: conn,
      profile: profile
    } do
      mission = import_template!(profile, "behoerde-deadline")

      {:ok, view, html} = live(conn, ~p"/missionen/#{mission.id}")

      assert html =~ mission.title
      assert html =~ mission.situation
      assert html =~ "Bürgeramt &amp; Ausländerbehörde"
      assert html =~ Calendar.strftime(mission.target_date, "%d.%m.%Y")

      days = Date.diff(mission.target_date, Date.utc_today())
      assert html =~ "noch #{days} Tage"

      :ok = Missions.seed_for_profile(profile.id)
      deadline = Missions.get_mission(profile.id, mission.id)
      assert length(deadline.checklist_items) == 8

      checklist_html = view |> element("#checklist") |> render()

      for item <- deadline.checklist_items do
        assert checklist_html =~ item.label
      end

      assert checklist_html =~ ~s(aria-pressed="false")

      cards = Missions.mission_card_list(profile.id, mission.id)
      progress = Missions.progress(profile.id, mission.id)
      assert progress.total == length(cards)
      assert length(cards) == 24
      assert html =~ "#{progress.seen} / #{progress.total}"

      cards_html = view |> element("#mission-cards") |> render()
      assert cards_html =~ hd(cards).prompt
      assert html =~ "/dialoge?scenario=behoerde"
      assert html =~ "/coach?mission=#{mission.id}"
    end

    test "edits title, situation and target date and validates input", %{
      conn: conn,
      profile: profile
    } do
      mission = import_template!(profile, "start-nachbarn-begruessen")
      {:ok, view, _html} = live(conn, ~p"/missionen/#{mission.id}")

      html =
        view
        |> form("#mission-edit-form", %{
          "mission" => %{
            "title" => "  Neue Nachbarn  ",
            "situation" => "  Neue Lage  ",
            "target_date" => "2027-03-01"
          }
        })
        |> render_submit()

      assert html =~ "Mission gespeichert."
      updated = Repo.get!(Mission, mission.id)
      assert updated.title == "Neue Nachbarn"
      assert updated.situation == "Neue Lage"
      assert updated.target_date == ~D[2027-03-01]

      html =
        view
        |> form("#mission-edit-form", %{
          "mission" => %{
            "title" => "   ",
            "situation" => "Lage",
            "target_date" => ""
          }
        })
        |> render_submit()

      assert html =~ "Bitte einen Titel angeben."
      assert Repo.get!(Mission, mission.id).title == "Neue Nachbarn"

      html =
        view
        |> form("#mission-edit-form", %{
          "mission" => %{
            "title" => "Titel",
            "situation" => "Lage",
            "target_date" => "not-a-date"
          }
        })
        |> render_submit()

      assert html =~ "Bitte ein gültiges Datum angeben."
      assert Repo.get!(Mission, mission.id).target_date == ~D[2027-03-01]

      html =
        view
        |> form("#mission-edit-form", %{
          "mission" => %{"title" => "Titel", "situation" => "Lage", "target_date" => ""}
        })
        |> render_submit()

      assert html =~ "Mission gespeichert."
      assert Repo.get!(Mission, mission.id).target_date == nil
    end

    test "adds, toggles and deletes checklist items", %{conn: conn, profile: profile} do
      mission = import_template!(profile, "behoerde-deadline")
      {:ok, view, _html} = live(conn, ~p"/missionen/#{mission.id}")
      before_count = length(checklist_items(mission.id))

      html =
        view
        |> form("#checklist-form", %{"label" => "  Neuer Punkt  "})
        |> render_submit()

      assert html =~ "Punkt hinzugefügt."
      items = checklist_items(mission.id)
      assert length(items) == before_count + 1
      added = List.last(items)
      assert added.label == "Neuer Punkt"
      assert html =~ "Neuer Punkt"

      html = view |> form("#checklist-form", %{"label" => "   "}) |> render_submit()
      assert html =~ "Bitte einen Punkt angeben."
      assert length(checklist_items(mission.id)) == before_count + 1

      html = render_click(view, "toggle_checklist", %{"id" => Integer.to_string(added.id)})
      assert Repo.get!(ChecklistItem, added.id).done == true

      row_html =
        view |> element("#checklist-item-#{added.id}") |> render()

      assert row_html =~ ~s(aria-pressed="true")
      assert html =~ added.label

      render_click(view, "delete_checklist", %{"id" => Integer.to_string(added.id)})
      assert Repo.get(ChecklistItem, added.id) == nil
      refute view |> element("#checklist") |> render() =~ "Neuer Punkt"
    end

    test "searches, adds and removes library and personal cards", %{
      conn: conn,
      profile: profile
    } do
      mission = import_template!(profile, "start-nachbarn-begruessen")

      other_template = Enum.find(MissionSeed.load(), &(&1["seed_key"] == "start-hund-haus"))
      other_keys = MapSet.new(other_template["item_keys"])

      other_cards =
        Seed.load_cards() |> Enum.filter(&MapSet.member?(other_keys, &1["item_key"]))

      {:ok, _} = Study.import_seed(other_cards)

      {:ok, view, _html} = live(conn, ~p"/missionen/#{mission.id}")

      assert has_element?(view, "#card-search")

      html = render_submit(view, "search", %{"q" => "Hund"})
      assert html =~ "Ask how your neighbour&#39;s dog is doing."
      refute html =~ "Ask for the bill"

      card = Repo.get_by!(Card, external_id: "p-nachbarn-05-produce")

      html = render_click(view, "add_card", %{"id" => Integer.to_string(card.id)})
      assert html =~ "Karte hinzugefügt."
      assert Repo.get_by(MissionCard, mission_id: mission.id, card_id: card.id)
      cards_html = view |> element("#mission-cards") |> render()
      assert cards_html =~ html_escape(card.prompt)

      render_submit(view, "search", %{"q" => "Hund"})
      avail_html = view |> element("#available-cards") |> render()
      refute avail_html =~ html_escape(card.prompt)

      duplicate_html = render_click(view, "add_card", %{"id" => Integer.to_string(card.id)})
      assert duplicate_html =~ "Karte konnte nicht hinzugefügt werden."

      assert Repo.aggregate(
               from(mc in MissionCard,
                 where: mc.mission_id == ^mission.id and mc.card_id == ^card.id
               ),
               :count,
               :id
             ) == 1

      render_click(view, "remove_card", %{"id" => Integer.to_string(card.id)})
      refute Repo.get_by(MissionCard, mission_id: mission.id, card_id: card.id)
      assert Repo.get(Card, card.id) != nil

      {:ok, personal} =
        Study.create_card(profile.id, %{
          "prompt" => "Mein persönlicher Satz",
          "answer" => "Mein Satz auf Deutsch",
          "track" => "alltag"
        })

      html = render_submit(view, "search", %{"q" => "persönlich"})
      assert html =~ "Mein persönlicher Satz"

      html = render_click(view, "add_card", %{"id" => Integer.to_string(personal.id)})
      assert html =~ "Karte hinzugefügt."
      assert Repo.get_by(MissionCard, mission_id: mission.id, card_id: personal.id)
      cards_html = view |> element("#mission-cards") |> render()
      assert cards_html =~ html_escape(personal.prompt)
      assert cards_html =~ html_escape(personal.answer)
    end

    test "does not reveal another profile's mission or accept invalid ids", %{
      conn: conn,
      profile: profile
    } do
      {:ok, other} = Profiles.create_profile(%{"name" => "Andere"})

      {:ok, secret} =
        Missions.create_mission(other.id, %{
          "title" => "Geheime Mission",
          "situation" => "Darf nicht sichtbar sein"
        })

      {:ok, _} =
        Missions.add_checklist_item(other.id, secret.id, "Geheimer Punkt")

      {:ok, _view, html} = live(conn, ~p"/missionen/#{secret.id}")

      assert html =~ "Mission nicht gefunden."
      refute html =~ "Geheime Mission"
      refute html =~ "Darf nicht sichtbar sein"
      refute html =~ "Geheimer Punkt"
      assert html =~ ~s(href="/missionen")

      {:ok, _view, html} = live(conn, ~p"/missionen/999999")
      assert html =~ "Mission nicht gefunden."

      {:ok, _view, html} = live(conn, ~p"/missionen/abc")
      assert html =~ "Mission nicht gefunden."

      assert profile.id != other.id
    end
  end
end
