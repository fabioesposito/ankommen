defmodule Ankommen.Repo.Migrations.DropTargetDate do
  use Ecto.Migration

  def change do
    alter table(:settings) do
      remove :target_date
    end
  end
end
