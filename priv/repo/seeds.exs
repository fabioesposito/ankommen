cards = GermanB1.Seed.load_cards()

case GermanB1.Study.import_seed(cards) do
  {:ok, %{inserted: inserted, updated: updated, total: total}} ->
    IO.puts("Seed deck: #{inserted} inserted, #{updated} updated (#{total} total)")

  {:error, changeset} ->
    raise "Failed to import seed deck: #{inspect(changeset.errors)}"
end
