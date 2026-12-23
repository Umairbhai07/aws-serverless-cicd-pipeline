.PHONY: help install lint test build run stop smoke tf-check bootstrap teardown

IMAGE ?= pulse-api:local

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-12s %s\n", $$1, $$2}'

install: ## Create a virtualenv with app and dev dependencies
	python3 -m venv .venv && .venv/bin/pip install -r requirements-dev.txt

lint: ## Ruff lint + format check
	.venv/bin/ruff check . && .venv/bin/ruff format --check .

test: ## Run unit tests
	.venv/bin/pytest

build: ## Build the runtime image
	docker build --target runtime --build-arg APP_VERSION=local -t $(IMAGE) .

run: build ## Run the image on http://localhost:8080
	docker run -d --rm --name pulse-api -p 8080:8080 --read-only --tmpfs /tmp $(IMAGE)

stop: ## Stop the local container
	docker stop pulse-api

smoke: ## Call the running container
	curl -fsS http://localhost:8080/health && echo && curl -fsS http://localhost:8080/

tf-check: ## terraform fmt + validate (no AWS account needed)
	cd infra && terraform fmt -check -recursive && terraform init -backend=false -input=false >/dev/null && terraform validate && terraform test

bootstrap: ## First deploy to AWS (see README)
	./scripts/bootstrap.sh

teardown: ## Delete all AWS resources
	./scripts/teardown.sh
