defmodule GermanB1.Uploads do
  @moduledoc "Local image uploads for personal cards."

  @max_bytes 5_000_000
  @allowed_extensions ~w(.jpg .jpeg .png .webp)

  def dir do
    dir =
      Application.get_env(:german_b1, :uploads_dir) ||
        Path.join(Path.dirname(database_path()), "uploads")

    File.mkdir_p!(dir)
    dir
  end

  def url(filename) when is_binary(filename), do: "/uploads/" <> filename

  def store(source_path, original_name) do
    ext = original_name |> to_string() |> Path.extname() |> String.downcase()

    if ext not in @allowed_extensions do
      {:error, :invalid_type}
    else
      case File.stat(source_path) do
        {:ok, %{type: :regular, size: size}} when size > @max_bytes ->
          {:error, :too_large}

        {:ok, %{type: :regular}} ->
          filename =
            Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false) <> ext

          case File.cp(source_path, Path.join(dir(), filename)) do
            :ok -> {:ok, filename}
            {:error, _reason} -> {:error, :missing}
          end

        _other ->
          {:error, :missing}
      end
    end
  end

  defp database_path do
    :german_b1
    |> Application.fetch_env!(GermanB1.Repo)
    |> Keyword.fetch!(:database)
  end
end
