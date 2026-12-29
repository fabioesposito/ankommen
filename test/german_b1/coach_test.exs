defmodule GermanB1.CoachTest do
  use ExUnit.Case, async: false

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

  defp stub_reply(status, body) do
    Req.Test.stub(GermanB1.Coach, fn conn ->
      conn = Plug.Conn.put_status(conn, status)

      case body do
        {:json, data} -> Req.Test.json(conn, data)
        {:text, text} -> Plug.Conn.send_resp(conn, status, text)
      end
    end)
  end

  defp valid_completion(content) do
    %{"choices" => [%{"message" => %{"content" => content}}]}
  end

  describe "configuration and scenarios" do
    test "configured?/0 requires a non-empty key" do
      refute Coach.configured?()

      System.put_env("DEEPSEEK_API_KEY", "   ")
      refute Coach.configured?()

      System.put_env("DEEPSEEK_API_KEY", "sk-test")
      assert Coach.configured?()
    end

    test "exposes the four day-to-day scenarios with roleplay prompts" do
      scenarios = Coach.scenarios()
      assert Enum.map(scenarios, & &1.id) == ["nachbarn", "alltag", "behoerde", "arbeit"]

      assert Enum.map(scenarios, & &1.title) == [
               "Nachbarn & Hund",
               "Alltag",
               "Bürgeramt & Ausländerbehörde",
               "Fintech-Team"
             ]

      for scenario <- scenarios do
        assert scenario.title != ""
        assert scenario.subtitle != ""
        assert scenario.goal != ""
        assert scenario.starter != ""
        prompt = scenario.system_prompt
        assert prompt =~ "B1"
        assert prompt =~ "German"
        assert String.downcase(prompt) =~ "roleplay"
        assert prompt =~ "Korrektur"
        assert prompt =~ "day-to-day"
        assert prompt =~ "follow-up question"
      end

      assert Coach.get_scenario("arbeit").id == "arbeit"
      assert Coach.get_scenario("unknown") == nil
    end

    test "model defaults to deepseek-flash and can be overridden" do
      assert Coach.model() == "deepseek-flash"
      System.put_env("DEEPSEEK_MODEL", "deepseek-v4-pro")
      assert Coach.model() == "deepseek-v4-pro"
    end
  end

  describe "reply/2" do
    test "sends the documented request, trims history to 12 and parses the reply" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      test_pid = self()

      Req.Test.stub(GermanB1.Coach, fn conn ->
        raw = conn |> Req.Test.raw_body() |> IO.iodata_to_binary()
        body = Jason.decode!(raw)
        headers = Plug.Conn.get_req_header(conn, "authorization")
        send(test_pid, {:request, conn, body, headers})
        Req.Test.json(conn, valid_completion("Guten Tag!\nKorrektur: —"))
      end)

      messages =
        for i <- 1..14 do
          %{role: if(rem(i, 2) == 0, do: "assistant", else: "user"), content: "msg #{i}"}
        end

      assert {:ok, "Guten Tag!\nKorrektur: —"} = Coach.reply("arbeit", messages)

      assert_received {:request, conn, body, headers}

      assert conn.host == "api.deepseek.com"
      assert conn.request_path == "/chat/completions"
      assert headers == ["Bearer sk-secret"]

      assert body["model"] == "deepseek-flash"
      assert body["stream"] == false
      assert body["thinking"] == %{"type" => "disabled"}
      assert body["temperature"] == 0.7
      assert body["max_tokens"] == 400

      [system | history] = body["messages"]
      assert system["role"] == "system"
      assert system["content"] == Coach.get_scenario("arbeit").system_prompt
      assert length(history) == 12
      assert List.first(history)["content"] == "msg 3"
      assert List.last(history)["content"] == "msg 14"
      refute Enum.any?(history, &(&1["content"] == "msg 2"))
    end

    test "uses DEEPSEEK_MODEL override when set" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      System.put_env("DEEPSEEK_MODEL", "deepseek-v4-pro")
      test_pid = self()

      Req.Test.stub(GermanB1.Coach, fn conn ->
        body = conn |> Req.Test.raw_body() |> IO.iodata_to_binary() |> Jason.decode!()
        send(test_pid, {:model, body["model"]})
        Req.Test.json(conn, valid_completion("Hallo\nKorrektur: —"))
      end)

      assert {:ok, "Hallo\nKorrektur: —"} =
               Coach.reply("alltag", [%{role: "user", content: "Hi"}])

      assert_received {:model, "deepseek-v4-pro"}
    end

    test "returns :not_configured without calling HTTP when key is missing" do
      assert Coach.reply("arbeit", [%{role: "user", content: "Hallo"}]) ==
               {:error, :not_configured}

      System.put_env("DEEPSEEK_API_KEY", "   ")

      assert Coach.reply("arbeit", [%{role: "user", content: "Hallo"}]) ==
               {:error, :not_configured}
    end

    test "returns :unknown_scenario before calling HTTP" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      assert Coach.reply("nope", []) == {:error, :unknown_scenario}
    end

    test "maps HTTP and parsing errors" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")

      stub_reply(401, {:json, %{"error" => "unauthorized"}})
      assert Coach.reply("arbeit", []) == {:error, :unauthorized}

      stub_reply(429, {:json, %{"error" => "rate limit"}})
      assert Coach.reply("arbeit", []) == {:error, :rate_limited}

      stub_reply(500, {:json, %{"error" => "boom"}})
      assert Coach.reply("arbeit", []) == {:error, :api_error}

      stub_reply(200, {:json, %{"choices" => []}})
      assert Coach.reply("arbeit", []) == {:error, :invalid_response}

      stub_reply(200, {:json, %{"choices" => [%{"message" => %{"content" => "   "}}]}})
      assert Coach.reply("arbeit", []) == {:error, :invalid_response}

      stub_reply(200, {:text, "not json"})
      assert Coach.reply("arbeit", []) == {:error, :invalid_response}
    end

    test "maps transport errors to :network" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")

      Req.Test.stub(GermanB1.Coach, fn conn ->
        Req.Test.transport_error(conn, :timeout)
      end)

      assert Coach.reply("arbeit", []) == {:error, :network}
    end
  end

  describe "mission_context/1 and reply_for/2" do
    test "uses coach_prompt verbatim and the scenario starter" do
      mission = %{
        id: 7,
        title: "An der Bar",
        situation: "Bestellen und small talken",
        scenario: :alltag,
        coach_prompt: "Custom mission prompt"
      }

      context = Coach.mission_context(mission)
      assert context.id == "mission-7"
      assert context.title == "An der Bar"
      assert context.subtitle == "Bestellen und small talken"
      assert context.goal == "Bestellen und small talken"
      assert context.system_prompt == "Custom mission prompt"
      assert context.starter == Coach.get_scenario("alltag").starter
      assert context.mission_id == 7

      no_scenario = %{
        id: 8,
        title: "Bar",
        situation: "Abend",
        scenario: nil,
        coach_prompt: "Eigener Prompt"
      }

      assert Coach.mission_context(no_scenario).starter == "Guten Tag! Was kann ich für Sie tun?"
    end

    test "falls back to the scenario prompt plus situation, or a generic prompt" do
      mission = %{
        id: 9,
        title: "Termin",
        situation: "Unterlagen beim Bürgeramt",
        scenario: :behoerde,
        coach_prompt: nil
      }

      context = Coach.mission_context(mission)
      assert context.system_prompt =~ Coach.get_scenario("behoerde").system_prompt
      assert context.system_prompt =~ "Termin"
      assert context.system_prompt =~ "Unterlagen beim Bürgeramt"

      generic =
        Coach.mission_context(%{
          id: 10,
          title: "Eigene",
          situation: "Mit dem Nachbarn reden",
          scenario: nil,
          coach_prompt: "  "
        })

      assert generic.system_prompt =~ "Mit dem Nachbarn reden"
      assert generic.system_prompt =~ "Korrektur:"
      assert generic.system_prompt =~ "Do not switch to English"
    end

    test "reply_for/2 sends the context system prompt and keeps key errors" do
      System.put_env("DEEPSEEK_API_KEY", "sk-secret")
      test_pid = self()

      Req.Test.stub(GermanB1.Coach, fn conn ->
        body = conn |> Req.Test.raw_body() |> IO.iodata_to_binary() |> Jason.decode!()
        send(test_pid, {:system, hd(body["messages"])["content"]})
        Req.Test.json(conn, valid_completion("Hallo!\nKorrektur: —"))
      end)

      context =
        Coach.mission_context(%{
          id: 12,
          title: "Bar",
          situation: "Bestellen",
          scenario: :alltag,
          coach_prompt: "Special mission prompt"
        })

      assert {:ok, "Hallo!\nKorrektur: —"} =
               Coach.reply_for(context, [%{role: "user", content: "Ein Bier, bitte."}])

      assert_received {:system, "Special mission prompt"}

      System.delete_env("DEEPSEEK_API_KEY")
      assert Coach.reply_for(context, []) == {:error, :not_configured}
    end
  end

  describe "error_message/1" do
    test "returns a non-empty friendly message for every error atom" do
      for reason <- [
            :not_configured,
            :unknown_scenario,
            :unauthorized,
            :rate_limited,
            :api_error,
            :network,
            :invalid_response
          ] do
        message = Coach.error_message(reason)
        assert String.trim(message) != ""
        refute message =~ "sk-"
      end
    end
  end
end
