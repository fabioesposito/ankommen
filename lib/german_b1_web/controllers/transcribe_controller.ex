defmodule GermanB1Web.TranscribeController do
  use GermanB1Web, :controller

  alias GermanB1.{Audio, Speech}

  @max_upload_bytes 10_000_000

  def create(conn, %{"audio" => %Plug.Upload{path: path}}) when is_binary(path) do
    case File.stat(path) do
      {:ok, %{type: :regular, size: size}} when size > @max_upload_bytes ->
        send_error(conn, 413, "Die Aufnahme ist zu groß.")

      {:ok, %{type: :regular}} ->
        transcribe_upload(conn, path)

      _ ->
        send_error(conn, 400, "Keine Audioaufnahme erhalten.")
    end
  end

  def create(conn, _params) do
    send_error(conn, 400, "Keine Audioaufnahme erhalten.")
  end

  defp transcribe_upload(conn, path) do
    dir =
      Path.join(
        System.tmp_dir!(),
        "b1_audio_#{System.unique_integer([:positive, :monotonic])}"
      )

    File.mkdir_p!(dir)

    try do
      input = Path.join(dir, "input")
      output = Path.join(dir, "audio.wav")

      with :ok <- File.cp(path, input),
           :ok <- Audio.convert_to_wav(input, output) do
        case Speech.transcribe(output) do
          {:ok, text} ->
            json(conn, %{text: text})

          {:error, reason} ->
            error_response(conn, reason)
        end
      else
        {:error, :conversion_failed} ->
          send_error(
            conn,
            422,
            "Audio konnte nicht verarbeitet werden (ffmpeg erforderlich)."
          )

        {:error, _} ->
          send_error(conn, 400, "Keine Audioaufnahme erhalten.")
      end
    after
      File.rm_rf(dir)
    end
  end

  defp error_response(conn, :not_configured) do
    send_error(conn, 503, Speech.error_message(:not_configured))
  end

  defp error_response(conn, :invalid_audio) do
    send_error(conn, 422, Speech.error_message(:invalid_audio))
  end

  defp error_response(conn, :rate_limited) do
    send_error(conn, 429, Speech.error_message(:rate_limited))
  end

  defp error_response(conn, reason) do
    send_error(conn, 502, Speech.error_message(reason))
  end

  defp send_error(conn, status, message) do
    conn
    |> put_status(status)
    |> json(%{error: message})
  end
end
