defmodule Ankommen.MissionSeed do
  @moduledoc "Loads and validates seeded mission templates."

  @scenarios ~w(nachbarn alltag behoerde arbeit)
  @arcs ~w(start travel work behoerde)

  defp seed_path, do: Path.join(:code.priv_dir(:ankommen), "seed/missions.json")

  def load do
    decoded = seed_path() |> File.read!() |> Jason.decode!()
    validate!(decoded)
    Map.fetch!(decoded, "missions")
  end

  def validate!(%{"missions" => missions}) when is_list(missions) and missions != [] do
    Enum.each(missions, &validate_mission!/1)
    ensure_unique!(missions, "seed_key")
    ensure_unique!(missions, "position")

    deadlines = Enum.filter(missions, &(&1["deadline"] == true))

    unless length(deadlines) == 1 do
      raise ArgumentError, "Invalid mission seed: expected exactly one deadline mission"
    end

    deadline = hd(deadlines)

    unless is_list(deadline["checklist"]) and deadline["checklist"] != [] do
      raise ArgumentError, "Invalid mission seed: deadline mission needs a checklist"
    end

    :ok
  end

  def validate!(_),
    do: raise(ArgumentError, "Invalid mission seed: expected a non-empty missions list")

  defp validate_mission!(mission) when is_map(mission) do
    id = mission["seed_key"] || "unknown"

    for field <- ["seed_key", "title", "situation", "coach_prompt"] do
      value = mission[field]

      if not is_binary(value) or String.trim(value) == "" do
        raise ArgumentError, "Invalid mission seed #{id}: missing #{field}"
      end
    end

    unless mission["scenario"] in @scenarios do
      raise ArgumentError, "Invalid mission seed #{id}: invalid scenario"
    end

    unless mission["arc"] in @arcs do
      raise ArgumentError, "Invalid mission seed #{id}: invalid arc"
    end

    unless is_integer(mission["position"]) and mission["position"] > 0 do
      raise ArgumentError, "Invalid mission seed #{id}: invalid position"
    end

    unless is_boolean(mission["deadline"]) do
      raise ArgumentError, "Invalid mission seed #{id}: invalid deadline flag"
    end

    item_keys = mission["item_keys"]

    unless is_list(item_keys) and item_keys != [] and
             Enum.all?(item_keys, &(is_binary(&1) and String.trim(&1) != "")) do
      raise ArgumentError, "Invalid mission seed #{id}: invalid item_keys"
    end

    if length(Enum.uniq(item_keys)) != length(item_keys) do
      raise ArgumentError, "Invalid mission seed #{id}: duplicate item_keys"
    end

    checklist = mission["checklist"]

    unless is_list(checklist) and
             Enum.all?(checklist, &(is_binary(&1) and String.trim(&1) != "")) do
      raise ArgumentError, "Invalid mission seed #{id}: invalid checklist"
    end

    :ok
  end

  defp validate_mission!(mission) do
    raise ArgumentError, "Invalid mission seed #{inspect(mission)}: expected object"
  end

  defp ensure_unique!(missions, field) do
    values = Enum.map(missions, & &1[field])

    if length(Enum.uniq(values)) != length(values) do
      raise ArgumentError, "Invalid mission seed: duplicate #{field}"
    end
  end
end
