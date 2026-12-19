# B1 Kompass production image: Elixir release with SQLite data and ffmpeg for voice input.
ARG ELIXIR_VERSION=1.20.5
ARG OTP_VERSION=29.2
ARG DEBIAN_VERSION=trixie-20261218-slim

ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="debian:${DEBIAN_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

RUN apt-get update \
  && apt-get install -y --no-install-recommends build-essential git ca-certificates \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN mix local.hex --force \
  && mix local.rebar --force

ENV MIX_ENV=prod

COPY mix.exs mix.lock ./
RUN mix deps.get --only "$MIX_ENV"

RUN mkdir config
COPY config/config.exs config/prod.exs config/
RUN mix deps.compile

RUN mix assets.setup

COPY priv priv
COPY lib lib
RUN mix compile

COPY assets assets
RUN mix assets.deploy

COPY config/runtime.exs config/
RUN mix release

FROM ${RUNNER_IMAGE} AS final

RUN apt-get update \
  && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    ffmpeg \
    libncurses6 \
    libstdc++6 \
    openssl \
  && rm -rf /var/lib/apt/lists/*

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    MIX_ENV=prod

WORKDIR /app
RUN mkdir -p /app/data && chown nobody:root /app/data

COPY --from=builder --chown=nobody:root /app/_build/prod/rel/german_b1 ./
COPY --chown=nobody:root docker-entrypoint.sh /app/bin/docker-entrypoint
RUN chmod +x /app/bin/docker-entrypoint

USER nobody
EXPOSE 4000

CMD ["/app/bin/docker-entrypoint"]
