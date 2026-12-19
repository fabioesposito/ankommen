defmodule GermanB1.AnswerCheck do
  @moduledoc "Pure text checks for dictation and spoken-recall cards."

  @stopwords ~w(
    der die das den dem des ein eine einen einem einer eines und oder aber ich du er sie es wir ihr
    ist bin bist sind habe hast hat haben wird werden zu mit in im am auf für von bei nach aus an als
    auch nicht kein keine mich mir sich
  )

  def normalize(text) when is_binary(text) do
    text
    |> String.downcase()
    |> then(&Regex.replace(~r/[^\p{L}\p{N}\s]/u, &1, " "))
    |> then(&Regex.replace(~r/\s+/u, &1, " "))
    |> String.trim()
  end

  def dictation_correct?(input, expected) when is_binary(input) and is_binary(expected) do
    normalized = normalize(input)
    normalized != "" and normalized == normalize(expected)
  end

  def diff_tokens(expected, actual) do
    expected_tokens = expected |> normalize() |> String.split()
    actual_tokens = actual |> normalize() |> String.split()

    expected_tokens
    |> List.myers_difference(actual_tokens)
    |> Enum.reject(fn {_op, words} -> words == [] end)
  end

  def speak_hint(transcript, expected) do
    transcript_tokens = transcript |> normalize() |> String.split() |> MapSet.new()

    expected_tokens = expected |> normalize() |> String.split()
    content_words = expected_tokens |> Enum.reject(&(&1 in @stopwords)) |> Enum.uniq()

    content_words =
      if content_words == [] do
        Enum.uniq(expected_tokens)
      else
        content_words
      end

    {matched, missing} =
      Enum.split_with(content_words, &MapSet.member?(transcript_tokens, &1))

    %{matched: matched, missing: missing, all_matched: missing == []}
  end
end
