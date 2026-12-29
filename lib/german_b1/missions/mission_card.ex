defmodule GermanB1.Missions.MissionCard do
  use Ecto.Schema
  import Ecto.Changeset

  alias GermanB1.Missions.Mission
  alias GermanB1.Study.Card

  schema "mission_cards" do
    field :source, Ecto.Enum, values: [:seed, :user], default: :user

    belongs_to :mission, Mission
    belongs_to :card, Card

    timestamps(type: :utc_datetime)
  end

  def changeset(mission_card, attrs) do
    mission_card
    |> cast(attrs, [:mission_id, :card_id, :source])
    |> validate_required([:mission_id, :card_id, :source])
    |> unique_constraint(:card_id, name: :mission_cards_mission_id_card_id_index)
  end
end
