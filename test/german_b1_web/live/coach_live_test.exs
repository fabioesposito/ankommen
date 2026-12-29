defmodule GermanB1Web.CoachLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.{Coach, Missions, MissionSeed, Repo, Seed, Study}
  alias GermanB1.Missions.Mission

  setup do
    key = System.get_env("DEEPSEEK_API_KEY")
    model = System.get_env("DEEPSEEK_MODEL")

    on_exit(fn ->
      restore_env("DEEPSEEK_API_KEY", key)
      restore_env("DEEPSEEK_MODEL", model)
    end)

    System.delete_env("DEEPSEEK_API_KEY")
    System.delete_env("DEEPSEEK_MODEL")
    :ok
  end

  defp restore_env(var, nil), do: System.delete_env(var)
  defp restore_env(var, value), do: System.put_env(var, value)

  defp allow_coach(view) do
    Req.Test.allow(GermanB1.Coach, self(), view.pid)
    :ok
  end

  test "without a key shows setup hint and keeps the app usable", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/coach")

    assert html =~ "DEEPSEEK_API_KEY"
    assert html =~ ".env"
    assert html =~ "B1 Kompass"
    assert html =~ "Ohne Schlüssel funktioniert der Rest der App normal"
    refute html =~ ~s(id="chat-form")
    refute html =~ "Nachricht senden"
  end

  test "runs a scenario roleplay, splits correction and resets the chat", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-super-secret-key")

    Req.Test.stub(GermanB1.Coach, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [
          %{
            "message" => %{
              "content" =>
                "Alles klar, wir schauen uns den Fehler gemeinsam an.\nKorrektur: „Problem beim Deployment“ klingt natürlicher als „Problem mit dem Deployment“."
            }
          }
        ]
      })
    end)

    {:ok, view, html} = live(conn, ~p"/coach")
    allow_coach(view)

    assert html =~ "Behörde"
    assert html =~ "Arbeit"
    assert html =~ "Alltag"
    refute html =~ "sk-super-secret-key"

    html = render_click(view, "select_scenario", %{"id" => "arbeit"})
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten. Woran arbeitest du heute?"

    render_submit(view, "send", %{"message" => "Ich habe ein Problem mit dem Deployment."})
    html = render_async(view)

    assert html =~ "Alles klar, wir schauen uns den Fehler gemeinsam an."
    assert html =~ ~s(class="correction")
    assert html =~ "Korrektur:"
    assert html =~ "Problem beim Deployment"
    refute html =~ "Coach antwortet"
    refute html =~ "sk-super-secret-key"

    html = render_click(view, "reset")
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten."
    refute html =~ "Ich habe ein Problem mit dem Deployment."
    refute html =~ "Alles klar, wir schauen uns den Fehler gemeinsam an."
  end

  test "shows listen buttons for starter and roleplay reply without the correction", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    Req.Test.stub(GermanB1.Coach, fn conn ->
      Req.Test.json(conn, %{
        "choices" => [%{"message" => %{"content" => "Guten Morgen!\nKorrektur: —"}}]
      })
    end)

    {:ok, view, _html} = live(conn, ~p"/coach")
    allow_coach(view)

    html = render_click(view, "select_scenario", %{"id" => "arbeit"})

    assert html =~ "Vorlesen"

    assert html =~
             ~s(data-speak="Guten Morgen! Lass uns mit dem Stand-up starten. Woran arbeitest du heute?")

    render_submit(view, "send", %{"message" => "Morgen!"})
    html = render_async(view)

    assert html =~ "Vorlesen"
    assert html =~ ~s(data-speak="Guten Morgen!")
    refute html =~ ~s(data-speak="Guten Morgen!\nKorrektur: —")
    assert html =~ "Korrektur:"
  end

  test "renders the VoiceInput hook and mic button when configured", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    {:ok, view, _html} = live(conn, ~p"/coach")
    html = render_click(view, "select_scenario", %{"id" => "arbeit"})

    assert html =~ ~s(phx-hook="VoiceInput")
    assert html =~ ~s(id="mic-button")
    assert html =~ "data-mic-button"
    assert html =~ "Aufnehmen"
    assert html =~ "data-voice-status"
  end

  test "appends transcripts to the input without sending", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    {:ok, view, _html} = live(conn, ~p"/coach")
    render_click(view, "select_scenario", %{"id" => "arbeit"})
    render_submit(view, "change_input", %{"message" => "Ich habe"})

    html = render_submit(view, "transcript", %{"text" => "Kopfschmerzen."})

    assert html =~ "Ich habe Kopfschmerzen."
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten."
    refute html =~ ~s(class="msg msg-user")

    html = render_submit(view, "transcript", %{"text" => "   "})
    assert html =~ "Ich habe Kopfschmerzen."

    render_click(view, "select_scenario", %{"id" => "alltag"})
    html = render_submit(view, "transcript", %{"text" => "Guten Tag"})

    assert html =~ ">Guten Tag</textarea>"
    refute html =~ "Ich habe Kopfschmerzen."
  end

  test "transcript clears a voice error and preserves messages", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    {:ok, view, _html} = live(conn, ~p"/coach")
    render_click(view, "select_scenario", %{"id" => "arbeit"})

    html = render_submit(view, "voice_error", %{"message" => "Bitte Mikrofonzugriff erlauben."})
    assert html =~ "Bitte Mikrofonzugriff erlauben."
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten."

    html = render_submit(view, "transcript", %{"text" => "Hallo"})
    refute html =~ "Bitte Mikrofonzugriff erlauben."
    assert html =~ ">Hallo</textarea>"
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten."
    refute html =~ ~s(class="msg msg-user")
  end

  test "voice_error trims messages, preserves input and uses a fallback", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    {:ok, view, _html} = live(conn, ~p"/coach")
    render_click(view, "select_scenario", %{"id" => "arbeit"})
    render_submit(view, "change_input", %{"message" => "Ich habe"})

    html = render_submit(view, "voice_error", %{"message" => "  Kein Mikrofon gefunden.  "})
    assert html =~ "Kein Mikrofon gefunden."
    refute html =~ "  Kein Mikrofon gefunden.  "
    assert html =~ ">Ich habe</textarea>"
    assert html =~ "Guten Morgen! Lass uns mit dem Stand-up starten."

    html = render_submit(view, "voice_error", %{"message" => "   "})
    assert html =~ "Sprachaufnahme fehlgeschlagen."
    assert html =~ ">Ich habe</textarea>"

    html = render_submit(view, "voice_error", %{})
    assert html =~ "Sprachaufnahme fehlgeschlagen."
    assert html =~ ">Ich habe</textarea>"
  end

  test "shows a friendly error and preserves the conversation on API failure", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")

    Req.Test.stub(GermanB1.Coach, fn conn ->
      conn
      |> Plug.Conn.put_status(500)
      |> Req.Test.json(%{"error" => "boom"})
    end)

    {:ok, view, _html} = live(conn, ~p"/coach")
    allow_coach(view)

    render_click(view, "select_scenario", %{"id" => "behoerde"})
    render_submit(view, "send", %{"message" => "Guten Tag, ich habe einen Termin."})
    html = render_async(view)

    assert html =~ Coach.error_message(:api_error)
    assert html =~ "Guten Tag, ich habe einen Termin."
    refute html =~ "Coach antwortet"
    assert html =~ "Nachricht senden"
    refute html =~ "disabled"
  end

  test "ignores blank messages without calling the API", %{conn: conn} do
    System.put_env("DEEPSEEK_API_KEY", "sk-secret")
    test_pid = self()

    Req.Test.stub(GermanB1.Coach, fn conn ->
      send(test_pid, :http_called)
      Req.Test.json(conn, %{"choices" => [%{"message" => %{"content" => "Hallo"}}]})
    end)

    {:ok, view, _html} = live(conn, ~p"/coach")
    allow_coach(view)

    html = render_click(view, "select_scenario", %{"id" => "alltag"})
    assert html =~ "Guten Tag! Was darf ich Ihnen bringen?"

    html = render_submit(view, "send", %{"message" => "   \n  "})
    refute_receive :http_called, 50

    assert html =~ "Bitte schreibe eine Nachricht."
    assert html =~ "Guten Tag! Was darf ich Ihnen bringen?"
    refute html =~ "Coach antwortet"

    html = render_submit(view, "change_input", %{"message" => "Ich habe Kopfschmerzen."})
    refute html =~ "Bitte schreibe eine Nachricht."
  end

  describe "mission context" do
    defp seeded_mission(profile) do
      template =
        Enum.find(MissionSeed.load(), &(&1["seed_key"] == "start-nachbarn-begruessen"))

      keys = MapSet.new(template["item_keys"])
      cards = Seed.load_cards() |> Enum.filter(&MapSet.member?(keys, &1["item_key"]))
      {:ok, _} = Study.import_seed(cards)
      Repo.get_by!(Mission, profile_id: profile.id, seed_key: "start-nachbarn-begruessen")
    end

    test "starts directly in the mission context and uses its coach prompt", %{
      conn: conn,
      profile: profile
    } do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      mission = seeded_mission(profile)
      test_pid = self()

      Req.Test.stub(GermanB1.Coach, fn conn ->
        body = conn |> Req.Test.raw_body() |> IO.iodata_to_binary() |> Jason.decode!()
        send(test_pid, {:system, hd(body["messages"])["content"]})

        Req.Test.json(conn, %{
          "choices" => [%{"message" => %{"content" => "Hallo!\nKorrektur: —"}}]
        })
      end)

      {:ok, view, html} = live(conn, ~p"/coach?mission=#{mission.id}")
      allow_coach(view)

      assert html =~ mission.title
      assert html =~ mission.situation
      assert html =~ Coach.get_scenario("nachbarn").starter
      refute html =~ "Wähle ein Rollenspiel"

      render_submit(view, "send", %{"message" => "Hallo, wie geht es dir?"})
      html = render_async(view)
      assert html =~ "Hallo!"
      expected_prompt = mission.coach_prompt
      assert_received {:system, ^expected_prompt}

      html = render_click(view, "reset")
      assert html =~ mission.title
      assert html =~ Coach.get_scenario("nachbarn").starter
    end

    test "ignores another profile's mission and unknown mission ids", %{
      conn: conn,
      profile: profile
    } do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      other = GermanB1.Fixtures.profile_fixture(%{name: "Andere"})

      {:ok, secret} =
        Missions.create_mission(other.id, %{
          "title" => "Geheime Mission",
          "situation" => "Geheimer Satz"
        })

      {:ok, _view, html} = live(conn, ~p"/coach?mission=#{secret.id}")
      assert html =~ "Nachbarn &amp; Hund"
      assert html =~ "Arbeit"
      refute html =~ "Geheime Mission"
      refute html =~ "Geheimer Satz"

      {:ok, _view, html} = live(conn, ~p"/coach?mission=999999")
      assert html =~ "Nachbarn &amp; Hund"

      {:ok, _view, html} = live(conn, ~p"/coach?mission=abc")
      assert html =~ "Nachbarn &amp; Hund"
      assert profile.id != other.id
    end

    test "without a key shows the setup hint even with a mission param", %{
      conn: conn,
      profile: profile
    } do
      System.delete_env("DEEPSEEK_API_KEY")
      mission = seeded_mission(profile)

      {:ok, _view, html} = live(conn, ~p"/coach?mission=#{mission.id}")

      assert html =~ "DEEPSEEK_API_KEY"
      refute html =~ ~s(id="chat-form")
    end
  end
end
