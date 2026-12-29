defmodule GermanB1.Coach do
  @moduledoc "Optional DeepSeek roleplay coach. The API key stays server-side."

  @endpoint "https://api.deepseek.com/chat/completions"
  @default_model "deepseek-flash"
  @max_history 12

  @scenarios [
    %{
      id: "nachbarn",
      title: "Nachbarn & Hund",
      subtitle: "Small Talk im Haus und auf der Straße",
      goal: "Begrüße Nachbarn, sprich über deinen Hund, das Wetter und den Alltag.",
      starter: "Hallo! Schön, dich zu sehen. Wie geht es dir und deinem Hund?",
      system_prompt:
        "You are a patient B1 German roleplay partner for everyday day-to-day small talk with neighbours and about the learner's dog. " <>
          "Stay in role as a friendly neighbour and keep the conversation practical: greetings, weekend, weather, dog, house and courtyard. " <>
          "Reply in short, natural German at B1 level (2-3 sentences) and ask one simple follow-up question. Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Be warm and encouraging."
    },
    %{
      id: "alltag",
      title: "Alltag",
      subtitle: "Restaurant, Café & Hotel",
      goal: "Bestelle Essen und Getränke, buche ein Zimmer und löse kleine Probleme.",
      starter: "Guten Tag! Was darf ich Ihnen bringen?",
      system_prompt:
        "You are a patient B1 German roleplay partner for everyday day-to-day situations in Germany: café, restaurant and hotel. " <>
          "Stay in role as the waiter, barista or receptionist and keep replies short, natural and simple at B1 level (2-3 sentences) with one follow-up question. " <>
          "Cover ordering, asking about dishes, paying, booking a room and small problems. Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Keep the situation practical and encouraging."
    },
    %{
      id: "behoerde",
      title: "Bürgeramt & Ausländerbehörde",
      subtitle: "Termin, Unterlagen und freundlich nachfragen",
      goal: "Melde dich an, verlängere deinen Aufenthaltstitel und frage höflich nach.",
      starter:
        "Guten Tag! Sie haben einen Termin bei der Ausländerbehörde. Was kann ich für Sie tun?",
      system_prompt:
        "You are a patient B1 German roleplay partner for everyday day-to-day appointments at the Bürgeramt and Ausländerbehörde. " <>
          "Stay in role as the caseworker and keep the conversation practical: registration, residence permit, documents, deadlines and polite questions. " <>
          "Reply in short, natural German at B1 level (2-3 sentences) and ask one simple follow-up question. Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Be encouraging and never invent legal deadlines."
    },
    %{
      id: "arbeit",
      title: "Fintech-Team",
      subtitle: "Stand-up, Code Review und Incident",
      goal: "Gib Updates, frag nach Hilfe und sprich über Zahlungen und Deployments.",
      starter: "Guten Morgen! Lass uns mit dem Stand-up starten. Woran arbeitest du heute?",
      system_prompt:
        "You are a patient B1 German roleplay partner for everyday day-to-day work talk in a fintech software team: stand-up, code review, planning, deployments and incidents. " <>
          "Stay in role as a friendly colleague and keep replies short, natural and simple at B1 level (2-3 sentences) with one follow-up question. " <>
          "Do not switch to English unless the learner explicitly asks. " <>
          "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
          "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Use practical workplace phrases and help the learner speak up in meetings."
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

  def mission_context(mission) do
    id = field(mission, :id)
    title = field(mission, :title)
    situation = field(mission, :situation)
    scenario = scenario_for(field(mission, :scenario))
    coach_prompt = field(mission, :coach_prompt)

    starter =
      if scenario, do: scenario.starter, else: "Guten Tag! Was kann ich für Sie tun?"

    system_prompt =
      cond do
        is_binary(coach_prompt) and String.trim(coach_prompt) != "" ->
          String.trim(coach_prompt)

        scenario != nil ->
          "#{scenario.system_prompt} Current situation: #{title} — #{situation}."

        true ->
          "You are a patient B1 German roleplay partner for everyday day-to-day situations in Germany. " <>
            "Stay in role for this situation: #{title} — #{situation}. " <>
            "Reply in short, natural German at B1 level (2-3 sentences) and ask one simple follow-up question. " <>
            "Do not switch to English unless the learner explicitly asks. " <>
            "End every reply with a separate line starting with 'Korrektur:' that briefly corrects the learner's last German message " <>
            "(grammar, vocabulary or register), or write 'Korrektur: —' if it was fine. Be warm and encouraging."
      end

    %{
      id: "mission-#{id}",
      title: title,
      subtitle: situation,
      goal: situation,
      starter: starter,
      system_prompt: system_prompt,
      mission_id: id
    }
  end

  def reply(scenario_id, messages) when is_list(messages) do
    with {:ok, scenario} <- fetch_scenario(scenario_id) do
      reply_for(scenario, messages)
    end
  end

  def reply(_scenario_id, _messages), do: {:error, :unknown_scenario}

  def reply_for(%{system_prompt: system_prompt}, messages) when is_list(messages) do
    with {:ok, api_key} <- fetch_api_key() do
      request(system_prompt, messages, api_key)
    end
  end

  def reply_for(_context, _messages), do: {:error, :unknown_scenario}

  defp request(system_prompt, messages, api_key) do
    history =
      messages
      |> Enum.take(-@max_history)
      |> Enum.map(&normalize_message/1)

    body = %{
      "model" => model(),
      "messages" => [%{"role" => "system", "content" => system_prompt} | history],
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

  defp field(map, key) when is_map(map) do
    Map.get(map, key) || Map.get(map, Atom.to_string(key))
  end

  defp scenario_for(nil), do: nil

  defp scenario_for(scenario) when is_atom(scenario), do: get_scenario(Atom.to_string(scenario))

  defp scenario_for(scenario) when is_binary(scenario), do: get_scenario(scenario)
  defp scenario_for(_), do: nil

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
