defmodule GermanB1.Study.Setting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "settings" do
    field :new_per_day, :integer, default: 5
    field :start_date, :date
    field :target_date, :date

    timestamps(type: :utc_datetime)
  end

  def changeset(setting, attrs) do
    setting
    |> cast(attrs, [:new_per_day, :start_date, :target_date])
    |> validate_required([:new_per_day, :start_date, :target_date])
    |> validate_number(:new_per_day, greater_than_or_equal_to: 0, less_than_or_equal_to: 10)
  end
end
