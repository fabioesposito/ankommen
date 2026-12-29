defmodule GermanB1.Study.Setting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "settings" do
    field :new_per_day, :integer, default: 6
    field :start_date, :date

    belongs_to :profile, GermanB1.Profiles.Profile
    belongs_to :current_mission, GermanB1.Missions.Mission

    timestamps(type: :utc_datetime)
  end

  def changeset(setting, attrs) do
    setting
    |> cast(attrs, [:new_per_day, :start_date, :profile_id, :current_mission_id])
    |> validate_required([:new_per_day, :start_date, :profile_id])
    |> validate_number(:new_per_day, greater_than_or_equal_to: 0, less_than_or_equal_to: 50)
  end
end
