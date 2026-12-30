defmodule Ankommen.SoundDrill do
  @moduledoc "Minimal-pair listening drill and sentence backchaining from the current mission."

  import Ecto.Query

  alias Ankommen.{Missions, Repo}
  alias Ankommen.Missions.MissionCard
  alias Ankommen.Study.Card

  @pair_fields ~w(id a b ipa_a ipa_b hint)
  @sound_fields ~w(letters ipa example tip)

  defp seed_path, do: Path.join(:code.priv_dir(:ankommen), "seed/sounds.json")

  def load_seed do
    decoded = seed_path() |> File.read!() |> Jason.decode!()
    seed = %{pairs: Map.get(decoded, "pairs"), sounds: Map.get(decoded, "sounds")}
    validate_seed!(seed)
    seed
  end

  def validate_seed!(seed) when is_map(seed) do
    validate_list!(Map.get(seed, :pairs), :pairs, @pair_fields, "pair", "id")
    validate_list!(Map.get(seed, :sounds), :sounds, @sound_fields, "sound", "letters")
    :ok
  end

  def validate_seed!(_seed) do
    raise ArgumentError, "Invalid sound seed: expected pairs and sounds"
  end

  def pairs_for(date, count \\ 3) when is_integer(count) and count >= 0 do
    pairs = load_seed().pairs
    total = length(pairs)
    start = rem(abs(Date.to_gregorian_days(date)), total)

    Enum.map(0..(count - 1)//1, fn offset ->
      Enum.at(pairs, rem(start + offset, total))
    end)
  end

  def backchain_segments(sentence) when is_binary(sentence) do
    words = sentence |> String.trim() |> String.split(~r/\s+/u, trim: true)

    case words do
      [] ->
        []

      _ ->
        last_index = length(words) - 1

        for index <- last_index..0//-1 do
          words |> Enum.drop(index) |> Enum.join(" ")
        end
    end
  end

  def backchain_segments(_sentence), do: []

  def drill(profile_id, date \\ Date.utc_today()) do
    seed = load_seed()

    %{
      pairs: pairs_for(date, 3),
      backchains: backchains_for(profile_id),
      sounds: seed.sounds
    }
  end

  def target_choice(pair, date) do
    hash = :erlang.phash2({pair["id"], Date.to_gregorian_days(date)})
    if rem(hash, 2) == 0, do: "a", else: "b"
  end

  defp backchains_for(profile_id) do
    case Missions.current_mission(profile_id) do
      nil ->
        []

      mission ->
        from(c in Card,
          join: mc in MissionCard,
          on: mc.card_id == c.id and mc.mission_id == ^mission.id,
          where: c.kind == :produce and c.item_type == :phrase,
          order_by: [asc: c.id],
          select: c.answer
        )
        |> Repo.all()
        |> Enum.uniq()
        |> Enum.take(2)
        |> Enum.map(fn sentence ->
          %{sentence: sentence, segments: backchain_segments(sentence)}
        end)
    end
  end

  defp validate_list!(items, list_name, fields, item_name, id_field) do
    unless is_list(items) and items != [] do
      raise ArgumentError, "Invalid sound seed: #{list_name} must be a non-empty list"
    end

    Enum.each(items, fn item ->
      unless is_map(item) do
        raise ArgumentError, "Invalid sound seed #{list_name}: entries must be objects"
      end

      id = Map.get(item, id_field) || "unknown"

      for field <- fields do
        value = Map.get(item, field)

        cond do
          not Map.has_key?(item, field) ->
            raise ArgumentError,
                  "Invalid sound seed #{list_name}: missing #{field} in #{item_name} #{id}"

          not is_binary(value) or String.trim(value) == "" ->
            raise ArgumentError,
                  "Invalid sound seed #{list_name}: #{field} in #{item_name} #{id} must be a non-empty string"

          true ->
            :ok
        end
      end
    end)

    ids = Enum.map(items, & &1[id_field])

    if length(Enum.uniq(ids)) != length(ids) do
      raise ArgumentError,
            "Invalid sound seed: duplicate #{item_name} #{id_field} in #{list_name}"
    end
  end
end
