# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :german_b1,
  ecto_repos: [GermanB1.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :german_b1, GermanB1Web.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: GermanB1Web.ErrorHTML, json: GermanB1Web.ErrorJSON],
    layout: false
  ],
  pubsub_server: GermanB1.PubSub,
  live_view: [signing_salt: "sZDQ9SeM"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  german_b1: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
