defmodule GermanB1Web.TranscribeControllerTest do
  use GermanB1Web.ConnCase, async: false

  alias GermanB1.{AudioFixtures, Speech}

  setup do
    key = System.get_env("DEEPSEEK_API_KEY")

    on_exit(fn ->
      case key do
        nil -> System.delete_env("DEEPSEEK_API_KEY")
        value -> System.put_env("DEEPSEEK_API_KEY", value)
      end
    end)

    System.delete_env("DEEPSEEK_API_KEY")

    dir = AudioFixtures.temp_dir("b1_upload")
    on_exit(fn -> File.rm_rf(dir) end)
    %{upload_dir: dir}
  end

  defp upload(dir, contents, filename) do
    path =
      AudioFixtures.write_file(dir, "#{System.unique_integer([:positive])}_#{filename}", contents)

    %Plug.Upload{
      path: path,
      filename: filename,
      content_type: "audio/webm"
    }
  end

  defp set_key, do: System.put_env("DEEPSEEK_API_KEY", "sk-test")

  defp audio_dirs do
    Path.wildcard(Path.join(System.tmp_dir!(), "b1_audio_*"))
  end

  defp stub_asr_json(text) do
    test_pid = self()

    Req.Test.stub(Speech, fn conn ->
      raw = conn |> Req.Test.raw_body() |> IO.iodata_to_binary()
      send(test_pid, {:asr_request, conn, raw})
      Req.Test.json(conn, %{"request_id" => "r1", "text" => text, "duration_ms" => 1000})
    end)
  end

  test "transcribes a valid upload via converted WAV and DeepSeek ASR", %{
    conn: conn,
    upload_dir: dir
  } do
    set_key()
    stub_asr_json("Guten Tag")
    before_dirs = audio_dirs()

    conn =
      post(conn, ~p"/api/transcribe", %{
        "audio" => upload(dir, AudioFixtures.wav_bytes(), "audio.wav")
      })

    assert %{"text" => "Guten Tag"} = json_response(conn, 200)

    assert_received {:asr_request, asr_conn, raw}
    assert asr_conn.host == "api.deepseek.com"
    assert asr_conn.request_path == "/v1/tools/asr"
    assert raw =~ ~s(name="file")
    assert raw =~ ~s(filename="audio.wav")
    assert raw =~ "RIFF"
    assert raw =~ "WAVE"

    assert audio_dirs() -- before_dirs == []
  end

  test "returns 400 when no audio upload is present", %{conn: conn} do
    test_pid = self()

    Req.Test.stub(Speech, fn conn ->
      send(test_pid, :http_called)
      Req.Test.json(conn, %{"text" => "Hallo"})
    end)

    conn = post(conn, ~p"/api/transcribe", %{})

    assert %{"error" => "Keine Audioaufnahme erhalten."} = json_response(conn, 400)
    refute_receive :http_called, 50
  end

  test "returns 422 for garbage audio without calling ASR", %{conn: conn, upload_dir: dir} do
    set_key()
    test_pid = self()

    Req.Test.stub(Speech, fn conn ->
      send(test_pid, :http_called)
      Req.Test.json(conn, %{"text" => "Hallo"})
    end)

    conn =
      post(conn, ~p"/api/transcribe", %{
        "audio" => upload(dir, "this is definitely not audio", "garbage.webm")
      })

    assert %{"error" => "Audio konnte nicht verarbeitet werden (ffmpeg erforderlich)."} =
             json_response(conn, 422)

    refute_receive :http_called, 50
  end

  test "returns 503 when DeepSeek is not configured", %{conn: conn, upload_dir: dir} do
    conn =
      post(conn, ~p"/api/transcribe", %{
        "audio" => upload(dir, AudioFixtures.wav_bytes(), "audio.wav")
      })

    assert %{"error" => error} = json_response(conn, 503)
    assert error == Speech.error_message(:not_configured)
  end

  test "maps ASR errors to statuses and safe messages", %{conn: conn, upload_dir: dir} do
    set_key()

    cases = [
      {400, 422, :invalid_audio},
      {429, 429, :rate_limited},
      {503, 502, :unavailable}
    ]

    for {asr_status, expected_status, reason} <- cases do
      Req.Test.stub(Speech, fn conn ->
        conn
        |> Plug.Conn.put_status(asr_status)
        |> Req.Test.json(%{"error" => "upstream"})
      end)

      conn =
        post(conn, ~p"/api/transcribe", %{
          "audio" => upload(dir, AudioFixtures.wav_bytes(), "audio.wav")
        })

      assert %{"error" => error} = json_response(conn, expected_status)
      assert error == Speech.error_message(reason)
      refute error =~ "sk-"
    end
  end

  test "returns JSON 413 for an oversized real multipart body through Plug.Parsers", %{
    conn: conn
  } do
    boundary = "----b1multipartboundary"
    big = :binary.copy("a", 10_000_001)

    body =
      "--#{boundary}\r\n" <>
        "Content-Disposition: form-data; name=\"audio\"; filename=\"big.webm\"\r\n" <>
        "Content-Type: audio/webm\r\n\r\n" <>
        big <>
        "\r\n--#{boundary}--\r\n"

    conn =
      conn
      |> put_req_header("content-type", "multipart/form-data; boundary=#{boundary}")
      |> post(~p"/api/transcribe", body)

    assert %{"error" => "Die Aufnahme ist zu groß."} = json_response(conn, 413)
  end

  test "returns 413 for uploads larger than 10 MB without calling ASR", %{
    conn: conn,
    upload_dir: dir
  } do
    set_key()
    test_pid = self()

    Req.Test.stub(Speech, fn conn ->
      send(test_pid, :http_called)
      Req.Test.json(conn, %{"text" => "Hallo"})
    end)

    big = :binary.copy("a", 10_000_001)

    conn =
      post(conn, ~p"/api/transcribe", %{
        "audio" => upload(dir, big, "big.webm")
      })

    assert %{"error" => "Die Aufnahme ist zu groß."} = json_response(conn, 413)
    refute_receive :http_called, 50
  end
end
