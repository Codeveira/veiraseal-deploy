SHELL := /bin/bash
.DEFAULT_GOAL := help

.PHONY: help check init reset-password up down restart logs ps build-image backup rotate-master-key restore deploy upgrade clean monitoring-up monitoring-down doctor

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | sort | awk 'BEGIN{FS=":.*## "}{printf "  %-14s %s\n", $$1, $$2}'

check: ## Validate scripts + docker-compose.yml (no Docker daemon needed to run, only the CLI)
	./check.sh

init: ## Create the vault (run once; prints the recovery key — save it offline)
	@if grep -Eq '^VEIRA_ADMIN_PASSWORD=(change-me-before-first-run)?[[:space:]]*$$' .env 2>/dev/null; then echo 'Set VEIRA_ADMIN_PASSWORD in .env first (not empty, not the example'"'"'s).'; exit 1; fi
	mkdir -p data backup
	chmod 777 data # image runs as a fixed distroless nonroot UID (65532)
	docker compose run --rm veira-init

reset-password: ## Forgotten admin password: make reset-password ACCOUNT=admin (asks for the recovery key and a new password)
	@test -n "$(ACCOUNT)" || { echo "usage: make reset-password ACCOUNT=admin"; exit 2; }
	@read -s -p "Recovery key: " rk; echo; read -s -p "New password (12+ characters): " pw; echo; \
	printf '%s\n%s\n' "$$rk" "$$pw" | docker compose run --rm -T --entrypoint /veira veira server reset-password -db /data/veira.db -user "$(ACCOUNT)"

restore: ## Put a backup back: make restore FILE=backup/veira-<timestamp>.db (asks first; keeps the replaced one in data/)
	@test -f "$(FILE)" || { echo "usage: make restore FILE=backup/veira-<timestamp>.db"; exit 2; }
	@read -r -p "This replaces the vault's database with $(FILE); the current one is kept in data/pre-restore-<time>/. Type restore to go on: " answer; [ "$$answer" = restore ] || { echo "Not restored."; exit 1; }
	docker compose stop veira
	./restore.sh "$(FILE)"
	docker compose up -d veira

up: ## Start (or restart) the veira service in the background
	docker compose up -d veira

down: ## Stop the stack
	docker compose down

restart: down up ## Restart the veira service

logs: ## Follow the veira service logs
	docker compose logs -f veira

doctor: ## Offline checks of the running vault: database, key, encryption, disk, licence, database role, backups, proxy trust, Docker log size (changes nothing)
	@# On the host: json-file, Docker's default, keeps every log line
	@# unless told a size, and the logs then fill the disk.
	@if [ "$$(docker info --format '{{.LoggingDriver}}' 2>/dev/null)" = json-file ] && ! grep -qs '"max-size"' /etc/docker/daemon.json "$${XDG_CONFIG_HOME:-$$HOME/.config}/docker/daemon.json"; then \
		echo '[WARN] Docker keeps container logs without a size limit: put {"log-opts": {"max-size": "10m", "max-file": "5"}} in /etc/docker/daemon.json and restart Docker'; \
	fi
	@case "$$(stat -c %a .env 2>/dev/null)" in *[0-7][1-7] | *[1-7][0-7]) \
		echo '[WARN] .env can be read by other users of this host (it holds the admin password and keys): chmod 600 .env';; esac
	@# The compose file publishes 8200 on 127.0.0.1 only, so the proxy is
	@# the one way in; untrusted, it is everyone's address and rate limit.
	@v=$$(sed -n 's/^VEIRA_TRUST_PROXY=//p' .env 2>/dev/null | tail -n 1 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]'); \
	if grep -qs '127.0.0.1:8200:8200' docker-compose.yml; then case "$$v" in ""|0|false|no|off) \
		echo '[WARN] VEIRA_TRUST_PROXY is off behind the reverse proxy: everyone shares its address and its login limit; set VEIRA_TRUST_PROXY=1 in .env';; \
	esac; fi
	docker compose exec -T veira /veira server doctor

ps: ## Show container + health status
	docker compose ps

build-image: ## Build the image from ../veiraseal instead of pulling one
	docker compose build veira

backup: ## Snapshot the vault into ./backup/
	./backup.sh

# Offline, for the key-file setup this compose file ships: a backup first
# (it needs the running vault), then the vault stops, every secret is
# re-encrypted under a fresh master key written to data/veira.key.new,
# the old key file is kept as data/veira.key.old-<time> (inert from that
# moment) and the new one takes its place. For other sealers, run
# `veira server rotate-master-key` by hand (veiraseal README).
rotate-master-key: ## New master key (key-file setup): backup, stop, re-encrypt offline, swap the key file, start; prints a new recovery key
	@read -r -p "This stops the vault and moves it to a new master key. Type rotate to go on: " answer; [ "$$answer" = rotate ] || { echo "Not rotated."; exit 1; }
	./backup.sh
	docker compose stop veira
	docker compose run --rm -T --entrypoint /veira veira server rotate-master-key -db /data/veira.db -keyfile /data/veira.key -new-keyfile /data/veira.key.new
	mv data/veira.key "data/veira.key.old-$$(date -u +%Y%m%dT%H%M%SZ)"
	mv data/veira.key.new data/veira.key
	docker compose up -d veira
	@echo "Done. Save the new recovery key printed above offline; the old key file in data/ no longer opens anything and can be deleted once you've checked the vault unseals."

# The one target meant to be the whole deploy operation, so a human or a
# CI/CD job never has to assemble the steps themselves: backs up ./data
# (via backup.sh), pulls IMAGE_TAG from .env (or the tag set by
# `./upgrade.sh <tag>` beforehand), recreates the veira container, and
# polls `docker compose ps` until the healthcheck reports healthy (or
# warns after 60s without one). Safe to re-run; refuses to continue if the
# backup step fails, and refuses to start if another backup.sh/upgrade.sh
# is already running here (deploy.lock).
deploy: ## Deploy an update: backup, pull IMAGE_TAG, recreate, wait for healthy
	./upgrade.sh

upgrade: deploy ## Alias for `deploy` (kept for anyone/any script still typing `make upgrade`)

clean: ## Stop the stack and remove containers (keeps ./data and ./backup)
	docker compose down --remove-orphans

monitoring-up: ## Start the optional Prometheus + Grafana stack (needs GRAFANA_ADMIN_PASSWORD in .env, and an Extended+ licence)
	docker compose -f docker-compose.yml -f docker-compose.monitoring.yml up -d prometheus grafana

monitoring-down: ## Stop the monitoring stack
	docker compose -f docker-compose.yml -f docker-compose.monitoring.yml down
