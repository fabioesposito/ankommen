SHELL := /bin/sh
.DEFAULT_GOAL := help

.PHONY: help build up down reset logs ps shell test check

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*## "}; /^[a-zA-Z0-9_-]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)

build: ## Build the Docker image
	docker compose build

up: ## Build and start the app in the background at http://localhost:4000
	docker compose up --build -d

down: ## Stop and remove the container (keeps the data volume)
	docker compose down

reset: ## Stop the container and delete the data volume (resets progress)
	docker compose down -v

logs: ## Follow app logs
	docker compose logs -f app

ps: ## Show container status and health
	docker compose ps

shell: ## Open a shell in the running container
	docker compose exec app /bin/sh

test: ## Run the ExUnit suite locally
	mix test

check: ## Format check, compile with warnings as errors, test, build assets
	mix format --check-formatted
	mix compile --warnings-as-errors
	mix test
	mix assets.build
