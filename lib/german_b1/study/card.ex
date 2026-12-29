defmodule GermanB1.Study.Card do
  use Ecto.Schema
  import Ecto.Changeset

  alias GermanB1.Study.CardState

  schema "cards" do
    field :external_id, :string
    field :prompt, :string
    field :answer, :string
    field :example, :string
    field :explanation, :string

    field :track, Ecto.Enum, values: [:wortschatz, :arbeit, :alltag, :behoerde, :sprache]

    field :kind, Ecto.Enum, values: [:recognize, :produce, :cloze, :listen, :speak, :understand]

    field :week, :integer, default: 0
    field :position, :integer, default: 0
    field :item_key, :string
    field :scenario, Ecto.Enum, values: [:nachbarn, :alltag, :behoerde, :arbeit]
    field :item_type, Ecto.Enum, values: [:phrase, :vocab]
    field :source, Ecto.Enum, values: [:seed, :user, :ai], default: :seed
    field :image_path, :string

    belongs_to :profile, GermanB1.Profiles.Profile
    has_one :state, CardState

    timestamps(type: :utc_datetime)
  end

  def seed_changeset(card, attrs) do
    card
    |> cast(attrs, [
      :external_id,
      :prompt,
      :answer,
      :example,
      :explanation,
      :track,
      :kind,
      :week,
      :position,
      :item_key,
      :scenario,
      :item_type,
      :source
    ])
    |> validate_required([
      :external_id,
      :prompt,
      :answer,
      :track,
      :kind,
      :week,
      :position,
      :source
    ])
    |> validate_number(:week, greater_than_or_equal_to: 0, less_than_or_equal_to: 12)
  end

  def custom_changeset(card, attrs) do
    card
    |> cast(attrs, [:prompt, :answer, :example, :explanation, :track, :image_path])
    |> trim(:prompt)
    |> trim(:answer)
    |> trim_or_nil(:example)
    |> trim_or_nil(:explanation)
    |> trim_or_nil(:image_path)
    |> validate_required([:prompt, :answer, :track])
    |> validate_length(:prompt, max: 500)
    |> validate_length(:answer, max: 500)
    |> validate_length(:image_path, max: 255)
    |> validate_format(:image_path, ~r/^[A-Za-z0-9_-]+\.(jpg|jpeg|png|webp)$/,
      message: "is invalid"
    )
    |> validate_number(:week, greater_than_or_equal_to: 0, less_than_or_equal_to: 12)
  end

  defp trim(changeset, field) do
    update_change(changeset, field, &String.trim/1)
  end

  defp trim_or_nil(changeset, field) do
    update_change(changeset, field, fn value ->
      case String.trim(value) do
        "" -> nil
        trimmed -> trimmed
      end
    end)
  end
end
