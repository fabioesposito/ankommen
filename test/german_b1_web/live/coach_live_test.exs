defmodule GermanB1Web.CoachLiveTest do
  use GermanB1Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias GermanB1.Coach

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
    assert html =~ "Guten Tag! Sie sind heute in der Arztpraxis."

    html = render_submit(view, "send", %{"message" => "   \n  "})
    refute_receive :http_called, 50

    assert html =~ "Bitte schreibe eine Nachricht."
    assert html =~ "Guten Tag! Sie sind heute in der Arztpraxis."
    refute html =~ "Coach antwortet"

    html = render_submit(view, "change_input", %{"message" => "Ich habe Kopfschmerzen."})
    refute html =~ "Bitte schreibe eine Nachricht."
  end
end
