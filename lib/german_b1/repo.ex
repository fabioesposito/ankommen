defmodule GermanB1.Repo do
  use Ecto.Repo,
    otp_app: :german_b1,
    adapter: Ecto.Adapters.SQLite3
end
