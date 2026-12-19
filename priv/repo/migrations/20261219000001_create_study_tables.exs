defmodule GermanB1.Repo.Migrations.CreateStudyTables do
  use Ecto.Migration

  def change do
    create table(:cards) do
      add :external_id, :string
      add :prompt, :text, null: false
      add :answer, :text, null: false
      add :example, :text
      add :explanation, :text
      add :track, :string, null: false
      add :kind, :string, null: false
      add :week, :integer, null: false
      add :position, :integer, null: false, default: 0
      add :source, :string, null: false, default: "seed"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:cards, [:external_id])
    create index(:cards, [:week, :position])
    create index(:cards, [:track])
    create index(:cards, [:source])

    create table(:card_states) do
      add :card_id, references(:cards, on_delete: :delete_all), null: false
      add :state, :string, null: false, default: "new"
      add :due_at, :utc_datetime
      add :interval_days, :integer, null: false, default: 0
      add :ease, :float, null: false, default: 2.5
      add :repetitions, :integer, null: false, default: 0
      add :lapses, :integer, null: false, default: 0
      add :step, :integer, null: false, default: 0
      add :introduced_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:card_states, [:card_id])
    create index(:card_states, [:state, :due_at])

    create table(:reviews) do
      add :card_id, references(:cards, on_delete: :delete_all), null: false
      add :rating, :integer, null: false
      add :prev_state, :string, null: false
      add :new_state, :string, null: false
      add :reviewed_at, :utc_datetime, null: false
      add :interval_after, :integer, null: false, default: 0
    end

    create index(:reviews, [:reviewed_at])
    create index(:reviews, [:card_id, :reviewed_at])

    create table(:settings) do
      add :new_per_day, :integer, null: false, default: 5
      add :start_date, :date, null: false
      add :target_date, :date, null: false

      timestamps(type: :utc_datetime)
    end
  end
end
