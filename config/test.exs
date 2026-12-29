import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
File.mkdir_p!(Path.expand("../data", __DIR__))

config :german_b1, GermanB1.Repo,
  database: System.get_env("DATABASE_PATH") || Path.expand("../data/german_b1_test.db", __DIR__),
  pool_size: 1,
  busy_timeout: 5000,
  log: false,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :german_b1, GermanB1Web.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "sAAHPSBP+gCkfEKTp4UBuOymF9QoqvKjG/TLYKWUC86IgvU/tU82FhuTpi1ccI6k",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Store test image uploads under the git-ignored tmp directory.
config :german_b1, uploads_dir: Path.expand("../tmp/uploads", __DIR__)

# Mock DeepSeek HTTP calls in tests.
config :german_b1, GermanB1.Coach, req_options: [plug: {Req.Test, GermanB1.Coach}]
config :german_b1, GermanB1.Speech, req_options: [plug: {Req.Test, GermanB1.Speech}]
