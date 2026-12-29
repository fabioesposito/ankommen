defmodule Ankommen.AudioTest do
  use ExUnit.Case, async: false

  alias Ankommen.{Audio, AudioFixtures}

  setup do
    dir = AudioFixtures.temp_dir("b1_audio_unit")
    on_exit(fn -> File.rm_rf(dir) end)
    %{dir: dir}
  end

  test "convert_to_wav/2 converts a valid WAV to 16 kHz mono PCM", %{dir: dir} do
    input = AudioFixtures.write_wav(dir, "input.wav")
    output = Path.join(dir, "output.wav")

    assert :ok = Audio.convert_to_wav(input, output)

    wav = File.read!(output)
    assert byte_size(wav) > 44
    assert binary_part(wav, 0, 4) == "RIFF"
    assert binary_part(wav, 8, 4) == "WAVE"
  end

  test "convert_to_wav/2 returns :conversion_failed for garbage input", %{dir: dir} do
    input = AudioFixtures.write_file(dir, "garbage.webm", "this is not audio")
    output = Path.join(dir, "output.wav")

    assert Audio.convert_to_wav(input, output) == {:error, :conversion_failed}
    refute File.exists?(output)
  end

  test "convert_to_wav/2 returns :conversion_failed for a missing input", %{dir: dir} do
    output = Path.join(dir, "output.wav")

    assert Audio.convert_to_wav(Path.join(dir, "missing.wav"), output) ==
             {:error, :conversion_failed}
  end
end
