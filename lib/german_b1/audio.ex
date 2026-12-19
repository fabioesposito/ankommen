defmodule GermanB1.Audio do
  @moduledoc "Converts uploaded recordings to the 16 kHz mono PCM WAV DeepSeek ASR expects."

  def convert_to_wav(input_path, output_path) do
    case System.find_executable("ffmpeg") do
      nil ->
        {:error, :conversion_failed}

      ffmpeg ->
        args = [
          "-y",
          "-loglevel",
          "error",
          "-i",
          input_path,
          "-ac",
          "1",
          "-ar",
          "16000",
          "-c:a",
          "pcm_s16le",
          output_path
        ]

        case System.cmd(ffmpeg, args, stderr_to_stdout: true) do
          {_output, 0} ->
            case File.stat(output_path) do
              {:ok, %{type: :regular, size: size}} when size > 44 -> :ok
              _ -> failure(output_path)
            end

          {_output, _status} ->
            failure(output_path)
        end
    end
  end

  defp failure(output_path) do
    File.rm(output_path)
    {:error, :conversion_failed}
  end
end
