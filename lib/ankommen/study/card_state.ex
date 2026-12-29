defmodule Ankommen.Study.CardState do
  use Ecto.Schema
  import Ecto.Changeset

  alias Ankommen.Study.Card

  schema "card_states" do
    field :state, Ecto.Enum, values: [:new, :learning, :review], default: :new
    field :due_at, :utc_datetime
    field :interval_days, :integer, default: 0
    field :ease, :float, default: 2.5
    field :repetitions, :integer, default: 0
    field :lapses, :integer, default: 0
    field :step, :integer, default: 0
    field :introduced_at, :utc_datetime

    belongs_to :card, Card
    belongs_to :profile, Ankommen.Profiles.Profile

    timestamps(type: :utc_datetime)
  end

  def changeset(state, attrs) do
    state
    |> cast(attrs, [
      :state,
      :due_at,
      :interval_days,
      :ease,
      :repetitions,
      :lapses,
      :step,
      :introduced_at,
      :card_id,
      :profile_id
    ])
    |> validate_required([
      :state,
      :interval_days,
      :ease,
      :repetitions,
      :lapses,
      :step,
      :profile_id
    ])
  end
end
