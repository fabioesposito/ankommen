defmodule GermanB1.Coach do
  @moduledoc "Optional DeepSeek roleplay coach. The API key stays server-side."

  @endpoint "https://api.deepseek.com/chat/completions"
  @default_model "deepseek-flash"
  @max_history 12

  @scenarios [
    %{
      id: "behoerde",
      title: "Behörde",
      subtitle: "Termin bei der Ausländerbehörde",
      goal: "Aufenthaltstitel klären, Unterlagen nennen und höflich nachfragen.",
      starter:
        "Guten Tag! Sie haben einen Termin bei der Ausländerbehörde. Was kann ich für Sie tun?",
      system_prompt:
        "You are a patient B1 German roleplay partner for an appointment at the German immigration office (Ausländerbehörde). " <>
          "Stay in role as the caseworker and keep the conversation practical: residence permit, documents, deadlines and polite questions. " <>
          "Reply in short, simple German at B1 level (2-4 sentences). Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Be encouraging and never invent legal deadlines."
    },
    %{
      id: "arbeit",
      title: "Arbeit",
      subtitle: "Meeting im Software-Team",
      goal: "Stand-up, Blocker, Code-Review und Meinungen auf Deutsch.",
      starter: "Guten Morgen! Lass uns mit dem Stand-up starten. Woran arbeitest du heute?",
      system_prompt:
        "You are a patient B1 German roleplay partner for software-engineering meetings: stand-up, planning, code review, deployments and incidents. " <>
          "Stay in role as a friendly colleague and keep replies short, natural and simple at B1 level (2-4 sentences). " <>
          "Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Use common German workplace phrases and help the learner speak up in meetings."
    },
    %{
      id: "alltag",
      title: "Alltag",
      subtitle: "Arztpraxis, Wohnung, Einkauf",
      goal: "Alltagssituationen selbstständig und höflich auf Deutsch meistern.",
      starter: "Guten Tag! Sie sind heute in der Arztpraxis. Was führt Sie zu uns?",
      system_prompt:
        "You are a patient B1 German roleplay partner for everyday situations in Germany (doctor's office, pharmacy, apartment, shopping, bank). " <>
          "Stay in role as the person behind the counter or the receptionist and keep replies short, natural and simple at B1 level (2-4 sentences). " <>
          "Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Keep the situation practical and encouraging."
    }
  ]

  @error_messages %{
    not_configured:
      "Der Coach ist nicht konfiguriert. Setze DEEPSEEK_API_KEY in deiner .env-Datei und starte die App neu.",
    unknown_scenario: "Dieses Szenario ist unbekannt.",
    unauthorized: "Der DeepSeek-Schlüssel wurde nicht akzeptiert. Prüfe DEEPSEEK_API_KEY.",
    rate_limited:
      "DeepSeek ist gerade ausgelastet. Bitte versuche es in einem Moment noch einmal.",
    api_error: "Der Coach konnte gerade nicht antworten. Bitte versuche es noch einmal.",
    network:
      "Keine Verbindung zu DeepSeek. Prüfe deine Internetverbindung und versuche es erneut.",
    invalid_response: "Die Antwort des Coaches war unlesbar. Bitte versuche es noch einmal."
  }

  def scenarios, do: @scenarios

  def get_scenario(id) when is_binary(id), do: Enum.find(@scenarios, &(&1.id == id))
  def get_scenario(_), do: nil

  def configured? do
    case System.get_env("DEEPSEEK_API_KEY") do
      nil -> false
      key -> String.trim(key) != ""
    end
  end

  def model do
    case System.get_env("DEEPSEEK_MODEL") do
      nil ->
        @default_model

      value ->
        case String.trim(value) do
          "" -> @default_model
          trimmed -> trimmed
        end
    end
  end

  def reply(scenario_id, messages) when is_list(messages) do
    with {:ok, scenario} <- fetch_scenario(scenario_id),
         {:ok, api_key} <- fetch_api_key() do
      history =
        messages
        |> Enum.take(-@max_history)
        |> Enum.map(&normalize_message/1)

      body = %{
        "model" => model(),
        "messages" => [%{"role" => "system", "content" => scenario.system_prompt} | history],
        "temperature" => 0.7,
        "max_tokens" => 400,
        "stream" => false,
        "thinking" => %{"type" => "disabled"}
      }

      req_options =
        :german_b1
        |> Application.get_env(__MODULE__, [])
        |> Keyword.get(:req_options, [])

      options =
        Keyword.merge(req_options,
          json: body,
          headers: [{"authorization", "Bearer #{api_key}"}],
          receive_timeout: 30_000,
          retry: false
        )

      case Req.post(@endpoint, options) do
        {:ok, %Req.Response{status: 200, body: response_body}} ->
          parse_reply(response_body)

        {:ok, %Req.Response{status: status}} when status in [401, 403] ->
          {:error, :unauthorized}

        {:ok, %Req.Response{status: 429}} ->
          {:error, :rate_limited}

        {:ok, %Req.Response{}} ->
          {:error, :api_error}

        {:error, _reason} ->
          {:error, :network}
      end
    end
  end

  def reply(_scenario_id, _messages), do: {:error, :unknown_scenario}

  def error_message(reason) do
    Map.get(
      @error_messages,
      reason,
      "Der Coach konnte gerade nicht antworten. Bitte versuche es noch einmal."
    )
  end

  defp fetch_scenario(id) do
    case get_scenario(id) do
      nil -> {:error, :unknown_scenario}
      scenario -> {:ok, scenario}
    end
  end

  defp fetch_api_key do
    case System.get_env("DEEPSEEK_API_KEY") do
      nil ->
        {:error, :not_configured}

      key ->
        case String.trim(key) do
          "" -> {:error, :not_configured}
          trimmed -> {:ok, trimmed}
        end
    end
  end

  defp normalize_message(message) do
    role =
      case Map.get(message, :role) || Map.get(message, "role") do
        "assistant" -> "assistant"
        :assistant -> "assistant"
        _ -> "user"
      end

    content =
      case Map.get(message, :content) || Map.get(message, "content") do
        nil -> ""
        value -> to_string(value)
      end

    %{"role" => role, "content" => content}
  end

  defp parse_reply(%{"choices" => [%{"message" => %{"content" => content}} | _]})
       when is_binary(content) do
    case String.trim(content) do
      "" -> {:error, :invalid_response}
      trimmed -> {:ok, trimmed}
    end
  end

  defp parse_reply(_body), do: {:error, :invalid_response}
end
