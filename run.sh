#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

mix deps.get
mix ecto.create --quiet
mix ecto.migrate --quiet
mix run priv/repo/seeds.exs
mix assets.build
exec mix phx.server
