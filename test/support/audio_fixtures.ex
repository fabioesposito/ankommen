defmodule Ankommen.AudioFixtures do
  @moduledoc "Tiny valid PCM WAV fixtures for audio tests."

  def wav_bytes(duration_ms \\ 100) do
    samples = div(16_000 * duration_ms, 1000)
    data = :binary.copy(<<0::16>>, samples)
    size = byte_size(data)

    "RIFF" <>
      <<36 + size::little-32>> <>
      "WAVE" <>
      "fmt " <>
      <<16::little-32, 1::little-16, 1::little-16, 16_000::little-32, 32_000::little-32,
        2::little-16, 16::little-16>> <>
      "data" <> <<size::little-32>> <> data
  end

  def temp_dir(prefix \\ "b1_test") do
    dir =
      Path.join(System.tmp_dir!(), "#{prefix}_#{System.unique_integer([:positive, :monotonic])}")

    File.mkdir_p!(dir)
    dir
  end

  def write_wav(dir, filename \\ "audio.wav") do
    path = Path.join(dir, filename)
    File.write!(path, wav_bytes())
    path
  end

  def write_file(dir, filename, contents) do
    path = Path.join(dir, filename)
    File.write!(path, contents)
    path
  end
end
