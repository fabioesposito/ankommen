defmodule GermanB1.Repo.Migrations.AddScenarioFocus do
  use Ecto.Migration

  def change do
    alter table(:cards) do
      add :scenario, :string
      add :item_type, :string
    end

    create index(:cards, [:scenario])
    create index(:cards, [:item_type])

    drop_if_exists index(:cards, [:grammar_topic])

    alter table(:cards) do
      remove :grammar_topic
    end
  end
end
