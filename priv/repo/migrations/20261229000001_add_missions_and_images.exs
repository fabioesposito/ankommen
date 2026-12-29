defmodule Ankommen.Repo.Migrations.AddMissionsAndImages do
  use Ecto.Migration

  def change do
    alter table(:cards) do
      add :image_path, :string
    end

    create table(:missions) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :seed_key, :string
      add :title, :string, null: false
      add :situation, :text, null: false
      add :scenario, :string
      add :arc, :string, null: false, default: "custom"
      add :target_date, :date
      add :coach_prompt, :text
      add :done_at, :utc_datetime
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:missions, [:profile_id, :position])
    create unique_index(:missions, [:profile_id, :seed_key])

    create table(:mission_cards) do
      add :mission_id, references(:missions, on_delete: :delete_all), null: false
      add :card_id, references(:cards, on_delete: :delete_all), null: false
      add :source, :string, null: false, default: "user"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:mission_cards, [:mission_id, :card_id])
    create index(:mission_cards, [:card_id])

    create table(:mission_checklist_items) do
      add :mission_id, references(:missions, on_delete: :delete_all), null: false
      add :label, :string, null: false
      add :done, :boolean, null: false, default: false
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:mission_checklist_items, [:mission_id])

    alter table(:settings) do
      add :current_mission_id, references(:missions, on_delete: :nilify_all)
    end
  end
end
