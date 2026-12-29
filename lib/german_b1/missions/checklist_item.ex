defmodule GermanB1.Missions.ChecklistItem do
  use Ecto.Schema
  import Ecto.Changeset

  alias GermanB1.Missions.Mission

  schema "mission_checklist_items" do
    field :label, :string
    field :done, :boolean, default: false
    field :position, :integer, default: 0

    belongs_to :mission, Mission

    timestamps(type: :utc_datetime)
  end

  def changeset(item, attrs) do
    item
    |> cast(attrs, [:mission_id, :label, :done, :position])
    |> update_change(:label, fn value -> value && String.trim(value) end)
    |> validate_required([:mission_id, :label, :position])
    |> validate_length(:label, max: 200)
  end
end
