defmodule Ankommen.Release do
  @moduledoc "Release tasks run by the Docker entrypoint before the server starts."

  @app :ankommen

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
    _counts = Ankommen.Seed.seed!()
    :ok
  end

  defp repos, do: Application.fetch_env!(@app, :ecto_repos)

  defp load_app do
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
