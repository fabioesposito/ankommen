defmodule GermanB1.Missions.Mission do
  use Ecto.Schema
  import Ecto.Changeset

  alias GermanB1.Missions.{ChecklistItem, MissionCard}
  alias GermanB1.Profiles.Profile

  schema "missions" do
    field :seed_key, :string
    field :title, :string
    field :situation, :string
    field :scenario, Ecto.Enum, values: [:nachbarn, :alltag, :behoerde, :arbeit]
    field :arc, :string, default: "custom"
    field :target_date, :date
    field :coach_prompt, :string
    field :done_at, :utc_datetime
    field :position, :integer, default: 0

    belongs_to :profile, Profile
    has_many :mission_cards, MissionCard
    has_many :checklist_items, ChecklistItem

    timestamps(type: :utc_datetime)
  end

  def changeset(mission, attrs) do
    mission
    |> cast(attrs, [
      :profile_id,
      :seed_key,
      :title,
      :situation,
      :scenario,
      :arc,
      :target_date,
      :coach_prompt,
      :done_at,
      :position
    ])
    |> update_change(:title, &trim/1)
    |> update_change(:situation, &trim/1)
    |> validate_required([:profile_id, :title, :situation, :arc, :position])
    |> validate_length(:title, max: 120)
    |> validate_length(:situation, max: 500)
    |> validate_length(:coach_prompt, max: 4000)
  end

  defp trim(value) when is_binary(value), do: String.trim(value)
  defp trim(value), do: value
end
