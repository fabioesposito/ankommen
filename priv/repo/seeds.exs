seed_dir = Path.join(to_string(:code.priv_dir(:german_b1)), "seed")

cards =
  seed_dir
  |> Path.join("week_*.json")
  |> Path.wildcard()
  |> Enum.sort()
  |> Enum.flat_map(fn file ->
    file |> File.read!() |> Jason.decode!()
  end)

case GermanB1.Study.import_seed(cards) do
  {:ok, %{inserted: inserted, updated: updated, total: total}} ->
    IO.puts("Seed deck: #{inserted} inserted, #{updated} updated (#{total} total)")

  {:error, changeset} ->
    raise "Failed to import seed deck: #{inspect(changeset.errors)}"
end
