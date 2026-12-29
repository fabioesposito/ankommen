defmodule Ankommen.SpeechTest do
  use ExUnit.Case, async: false

  alias Ankommen.Speech

  setup do
    key = System.get_env("DEEPSEEK_API_KEY")

    on_exit(fn ->
      case key do
        nil -> System.delete_env("DEEPSEEK_API_KEY")
        value -> System.put_env("DEEPSEEK_API_KEY", value)
      end
    end)

    System.delete_env("DEEPSEEK_API_KEY")

    dir = Path.join(System.tmp_dir!(), "b1_speech_test_#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)

    path = Path.join(dir, "audio.wav")
    File.write!(path, "RIFF" <> :binary.copy(<<0>>, 32) <> "WAVEfmt " <> "data")
    %{wav_path: path}
  end

  defp set_key(value), do: System.put_env("DEEPSEEK_API_KEY", value)

  defp stub_status(status, body) do
    Req.Test.stub(Ankommen.Speech, fn conn ->
      conn = Plug.Conn.put_status(conn, status)

      case body do
        {:json, data} -> Req.Test.json(conn, data)
        {:text, text} -> Plug.Conn.send_resp(conn, status, text)
      end
    end)
  end

  test "configured?/0 requires a non-empty key" do
    refute Speech.configured?()

    set_key("   ")
    refute Speech.configured?()

    set_key("sk-test")
    assert Speech.configured?()
  end

  test "transcribe/1 posts the WAV as multipart file and trims the transcript", %{wav_path: path} do
    set_key("sk-secret")
    test_pid = self()

    Req.Test.stub(Ankommen.Speech, fn conn ->
      raw = conn |> Req.Test.raw_body() |> IO.iodata_to_binary()
      headers = Plug.Conn.get_req_header(conn, "authorization")
      send(test_pid, {:request, conn, raw, headers})

      Req.Test.json(conn, %{
        "request_id" => "r1",
        "text" => "  Guten Tag  ",
        "duration_ms" => 1000
      })
    end)

    assert {:ok, "Guten Tag"} = Speech.transcribe(path)

    assert_received {:request, conn, raw, headers}
    assert conn.host == "api.deepseek.com"
    assert conn.method == "POST"
    assert conn.request_path == "/v1/tools/asr"
    assert headers == ["Bearer sk-secret"]
    assert raw =~ ~s(name="file")
    assert raw =~ ~s(filename="audio.wav")
    assert raw =~ "RIFF"
    assert raw =~ "WAVE"
    refute raw =~ ~s(name="language")
    refute raw =~ "sk-secret"
  end

  test "transcribe/1 does not call HTTP when the key is missing", %{wav_path: path} do
    test_pid = self()

    Req.Test.stub(Ankommen.Speech, fn conn ->
      send(test_pid, :http_called)
      Req.Test.json(conn, %{"text" => "Hallo"})
    end)

    assert Speech.transcribe(path) == {:error, :not_configured}
    refute_receive :http_called, 50

    set_key("   ")
    assert Speech.transcribe(path) == {:error, :not_configured}
    refute_receive :http_called, 50
  end

  test "transcribe/1 maps HTTP errors", %{wav_path: path} do
    set_key("sk-secret")

    stub_status(400, {:json, %{"error" => "bad audio"}})
    assert Speech.transcribe(path) == {:error, :invalid_audio}

    stub_status(401, {:json, %{"error" => "unauthorized"}})
    assert Speech.transcribe(path) == {:error, :unauthorized}

    stub_status(403, {:json, %{"error" => "forbidden"}})
    assert Speech.transcribe(path) == {:error, :unauthorized}

    stub_status(429, {:json, %{"error" => "too many"}})
    assert Speech.transcribe(path) == {:error, :rate_limited}

    stub_status(503, {:json, %{"error" => "busy"}})
    assert Speech.transcribe(path) == {:error, :unavailable}

    stub_status(504, {:json, %{"error" => "timeout"}})
    assert Speech.transcribe(path) == {:error, :unavailable}

    stub_status(500, {:json, %{"error" => "boom"}})
    assert Speech.transcribe(path) == {:error, :unavailable}
  end

  test "transcribe/1 maps malformed responses", %{wav_path: path} do
    set_key("sk-secret")

    stub_status(200, {:json, %{"text" => "   "}})
    assert Speech.transcribe(path) == {:error, :invalid_response}

    stub_status(200, {:json, %{"request_id" => "r1"}})
    assert Speech.transcribe(path) == {:error, :invalid_response}

    stub_status(200, {:text, "not json"})
    assert Speech.transcribe(path) == {:error, :invalid_response}

    stub_status(302, {:text, "redirect"})
    assert Speech.transcribe(path) == {:error, :invalid_response}
  end

  test "transcribe/1 maps transport errors to :network", %{wav_path: path} do
    set_key("sk-secret")

    Req.Test.stub(Ankommen.Speech, fn conn ->
      Req.Test.transport_error(conn, :timeout)
    end)

    assert Speech.transcribe(path) == {:error, :network}
  end

  test "error_message/1 returns German text for every error atom" do
    for reason <- [
          :not_configured,
          :unauthorized,
          :invalid_audio,
          :rate_limited,
          :unavailable,
          :network,
          :invalid_response
        ] do
      message = Speech.error_message(reason)
      assert String.trim(message) != ""
      refute message =~ "sk-"
    end

    assert Speech.error_message(:not_configured) =~ "DEEPSEEK_API_KEY"
    assert Speech.error_message(:unauthorized) =~ "DEEPSEEK_API_KEY"
  end
end
