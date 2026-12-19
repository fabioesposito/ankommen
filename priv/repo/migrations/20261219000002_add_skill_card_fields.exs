defmodule GermanB1.Repo.Migrations.AddSkillCardFields do
  use Ecto.Migration

  def change do
    alter table(:cards) do
      add :item_key, :string
      add :grammar_topic, :string
    end

    create index(:cards, [:item_key])
    create index(:cards, [:grammar_topic])
  end
end
