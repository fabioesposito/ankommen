defmodule GermanB1.Repo.Migrations.AddProfiles do
  use Ecto.Migration

  def up do
    create table(:profiles) do
      add :name, :string, null: false

      timestamps(type: :utc_datetime)
    end

    alter table(:settings) do
      add :profile_id, references(:profiles, on_delete: :delete_all)
    end

    create unique_index(:settings, [:profile_id])

    alter table(:card_states) do
      add :profile_id, references(:profiles, on_delete: :delete_all)
    end

    drop index(:card_states, [:card_id])
    create unique_index(:card_states, [:profile_id, :card_id])
    create index(:card_states, [:profile_id, :state, :due_at])

    alter table(:reviews) do
      add :profile_id, references(:profiles, on_delete: :delete_all)
    end

    create index(:reviews, [:profile_id, :reviewed_at])

    alter table(:cards) do
      add :profile_id, references(:profiles, on_delete: :delete_all)
    end

    create index(:cards, [:profile_id])

    flush()
    backfill_existing_data()
  end

  def down do
    drop index(:settings, [:profile_id])
    drop index(:cards, [:profile_id])
    drop index(:reviews, [:profile_id, :reviewed_at])
    drop index(:card_states, [:profile_id, :state, :due_at])
    drop index(:card_states, [:profile_id, :card_id])

    alter table(:cards) do
      remove :profile_id
    end

    alter table(:reviews) do
      remove :profile_id
    end

    alter table(:card_states) do
      remove :profile_id
    end

    alter table(:settings) do
      remove :profile_id
    end

    create unique_index(:card_states, [:card_id])
    drop table(:profiles)
  end

  defp backfill_existing_data do
    %{rows: [[has_data]]} =
      repo().query!(
        """
        SELECT EXISTS(SELECT 1 FROM settings)
          OR EXISTS(SELECT 1 FROM card_states)
          OR EXISTS(SELECT 1 FROM reviews)
          OR EXISTS(SELECT 1 FROM cards WHERE source = 'user')
        """,
        []
      )

    if has_data == 1 do
      now = DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

      repo().query!(
        "INSERT INTO profiles (name, inserted_at, updated_at) VALUES (?, ?, ?)",
        ["Mein Profil", now, now]
      )

      %{rows: [[profile_id]]} = repo().query!("SELECT last_insert_rowid()")

      repo().query!("UPDATE settings SET profile_id = ? WHERE profile_id IS NULL", [profile_id])

      repo().query!("UPDATE card_states SET profile_id = ? WHERE profile_id IS NULL", [
        profile_id
      ])

      repo().query!("UPDATE reviews SET profile_id = ? WHERE profile_id IS NULL", [profile_id])

      repo().query!(
        "UPDATE cards SET profile_id = ? WHERE source = 'user' AND profile_id IS NULL",
        [profile_id]
      )

      repo().query!(
        """
        INSERT INTO card_states
          (card_id, profile_id, state, interval_days, ease, repetitions, lapses, step, inserted_at, updated_at)
        SELECT c.id, ?, 'new', 0, 2.5, 0, 0, 0, ?, ?
        FROM cards c
        WHERE c.source = 'seed'
          AND NOT EXISTS (
            SELECT 1 FROM card_states s WHERE s.card_id = c.id AND s.profile_id = ?
          )
        """,
        [profile_id, now, now, profile_id]
      )
    end
  end
end
