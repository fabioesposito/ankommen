defmodule GermanB1.Grammar do
  @moduledoc "Static B1 grammar topics and lesson content."

  @topics_path Path.join(:code.priv_dir(:german_b1), "seed/grammar_topics.json")

  def topics do
    @topics_path
    |> File.read!()
    |> Jason.decode!()
    |> Enum.sort_by(&{&1["module"], &1["id"]})
  end

  def get(id) when is_binary(id) do
    Enum.find(topics(), &(&1["id"] == id))
  end

  def get(_id), do: nil
end
