counts = Ankommen.Seed.seed!()

IO.puts(
  "Seed deck: #{counts.inserted} inserted, #{counts.updated} updated, #{counts.removed} removed (#{counts.total} total)"
)
