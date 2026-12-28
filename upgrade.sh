#!/usr/bin/env bash
# Zero-surprise upgrade: back up first, then pull the new image and
# recreate the container. Refuses to continue if the backup step fails.
#
# Usage: ./upgrade.sh [IMAGE_TAG]
#   ./upgrade.sh            # pull whatever IMAGE_TAG is set to in .env
#   ./upgrade.sh 0.2.0      # upgrade to a specific tag
set -euo pipefail
cd "$(dirname "$0")"

# Same lock backup.sh takes on its own -- acquired once here so the whole
# upgrade is atomic against a second upgrade.sh/backup.sh, and the sentinel
# below tells the backup.sh call further down not to flock an fd this
# process already holds.
exec 9>"deploy.lock"
flock -n 9 || {
    echo "another deploy operation (backup.sh/upgrade.sh) is already running here -- refusing to start a second one concurrently." >&2
    exit 1
}
export VEIRA_DEPLOY_LOCKED=1

if [ $# -ge 1 ]; then
    tag="$1"
    if grep -q '^IMAGE_TAG=' .env 2>/dev/null; then
        sed -i "s/^IMAGE_TAG=.*/IMAGE_TAG=${tag}/" .env
    else
        echo "IMAGE_TAG=${tag}" >>.env
    fi
    echo "IMAGE_TAG set to ${tag}"
fi

# Since v0.1.197 /metrics is off without VEIRA_METRICS_TOKEN, and the
# monitoring overlay reads the token from monitoring/metrics-token.
if grep -q prometheus <<<"$(docker ps --format '{{.Names}}' 2>/dev/null || true)"; then
    if ! grep -qE '^VEIRA_METRICS_TOKEN=.{16,}' .env 2>/dev/null; then
        echo "warning: the monitoring stack is running but .env has no VEIRA_METRICS_TOKEN (16+ characters): from v0.1.197 /metrics answers 404 without one. Set it (openssl rand -hex 32) and put the same value in monitoring/metrics-token." >&2
    elif [ ! -f monitoring/metrics-token ]; then
        echo "warning: monitoring/metrics-token is missing: put VEIRA_METRICS_TOKEN's value in it (one line) before restarting the monitoring stack, or Docker creates a directory there and Prometheus can't scrape." >&2
    fi
fi

echo "==> backing up before upgrade"
./backup.sh

echo "==> pulling image"
docker compose pull veira

echo "==> recreating container"
docker compose up -d veira

echo "==> waiting for it to come back healthy"
for _ in $(seq 1 30); do
    status="$(docker compose ps --format '{{.Health}}' veira 2>/dev/null || true)"
    if [ "$status" = "healthy" ]; then
        echo "upgrade complete: veira is healthy"
        exit 0
    fi
    sleep 2
done

echo "warning: veira did not report healthy within 60s; check 'docker compose logs veira'" >&2
exit 1
