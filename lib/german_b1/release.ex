defmodule GermanB1.Release do
  @moduledoc "Release tasks run by the Docker entrypoint before the server starts."

  @app :german_b1

  def prepare do
    load_app()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn repo ->
          Ecto.Migrator.run(repo, :up, all: true)
          seed!()
        end)
    end

    :ok
  end

  def seed! do
    seed_dir = Path.join(Application.app_dir(@app, "priv"), "seed")

    cards =
      seed_dir
      |> Path.join("week_*.json")
      |> Path.wildcard()
      |> Enum.sort()
      |> Enum.flat_map(fn file ->
        file |> File.read!() |> Jason.decode!()
      end)

    case GermanB1.Study.import_seed(cards) do
      {:ok, _counts} ->
        :ok

      {:error, changeset} ->
        raise "Failed to import seed deck: #{inspect(changeset.errors)}"
    end
  end

  defp repos, do: Application.fetch_env!(@app, :ecto_repos)

  defp load_app do
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
