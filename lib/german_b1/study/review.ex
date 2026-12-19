defmodule GermanB1.Study.Review do
  use Ecto.Schema
  import Ecto.Changeset

  alias GermanB1.Study.Card

  schema "reviews" do
    field :rating, :integer
    field :prev_state, Ecto.Enum, values: [:new, :learning, :review]
    field :new_state, Ecto.Enum, values: [:new, :learning, :review]
    field :reviewed_at, :utc_datetime
    field :interval_after, :integer, default: 0

    belongs_to :card, Card
    belongs_to :profile, GermanB1.Profiles.Profile
  end

  def changeset(review, attrs) do
    review
    |> cast(attrs, [
      :card_id,
      :rating,
      :prev_state,
      :new_state,
      :reviewed_at,
      :interval_after,
      :profile_id
    ])
    |> validate_required([
      :card_id,
      :rating,
      :prev_state,
      :new_state,
      :reviewed_at,
      :interval_after,
      :profile_id
    ])
    |> validate_number(:rating, greater_than_or_equal_to: 1, less_than_or_equal_to: 4)
  end
end
