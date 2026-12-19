defmodule GermanB1.Speech do
  @moduledoc "DeepSeek speech-to-text (ASR) client for the Coach microphone."

  @endpoint "https://api.deepseek.com/v1/tools/asr"

  @error_messages %{
    not_configured:
      "Sprachaufnahme ist nicht konfiguriert. Setze DEEPSEEK_API_KEY in deiner .env-Datei und starte die App neu.",
    unauthorized: "Der DeepSeek-Schlüssel wurde nicht akzeptiert. Prüfe DEEPSEEK_API_KEY.",
    invalid_audio: "Die Aufnahme konnte nicht verstanden werden. Bitte versuche es noch einmal.",
    rate_limited:
      "DeepSeek ist gerade ausgelastet. Bitte versuche es in einem Moment noch einmal.",
    unavailable:
      "Die Sprachauswertung ist gerade nicht erreichbar. Bitte versuche es noch einmal.",
    network:
      "Keine Verbindung zu DeepSeek. Prüfe deine Internetverbindung und versuche es erneut.",
    invalid_response:
      "Die Antwort der Sprachauswertung war unlesbar. Bitte versuche es noch einmal."
  }

  def configured? do
    case fetch_api_key() do
      {:ok, _key} -> true
      {:error, _} -> false
    end
  end

  def transcribe(wav_path) when is_binary(wav_path) do
    with {:ok, api_key} <- fetch_api_key() do
      req_options =
        :german_b1
        |> Application.get_env(__MODULE__, [])
        |> Keyword.get(:req_options, [])

      options =
        Keyword.merge(req_options,
          form_multipart: [
            file: {File.read!(wav_path), filename: "audio.wav", content_type: "audio/wav"}
          ],
          headers: [{"authorization", "Bearer #{api_key}"}],
          receive_timeout: 30_000,
          retry: false
        )

      case Req.post(@endpoint, options) do
        {:ok, %Req.Response{status: 200, body: body}} ->
          parse_reply(body)

        {:ok, %Req.Response{status: 400}} ->
          {:error, :invalid_audio}

        {:ok, %Req.Response{status: status}} when status in [401, 403] ->
          {:error, :unauthorized}

        {:ok, %Req.Response{status: 429}} ->
          {:error, :rate_limited}

        {:ok, %Req.Response{status: status}} when status in 500..599 ->
          {:error, :unavailable}

        {:ok, %Req.Response{}} ->
          {:error, :invalid_response}

        {:error, _reason} ->
          {:error, :network}
      end
    end
  end

  def error_message(reason) do
    Map.get(
      @error_messages,
      reason,
      "Die Sprachauswertung ist gerade nicht erreichbar. Bitte versuche es noch einmal."
    )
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

  defp parse_reply(%{"text" => text}) when is_binary(text) do
    case String.trim(text) do
      "" -> {:error, :invalid_response}
      trimmed -> {:ok, trimmed}
    end
  end

  defp parse_reply(_body), do: {:error, :invalid_response}
end
