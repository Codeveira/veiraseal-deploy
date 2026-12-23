#!/usr/bin/env bash
# Put a backup from ./backup.sh back as the vault's database. The veira
# service must be stopped (make restore does that). The current database,
# with its -wal/-shm files, is moved to data/pre-restore-<time>/ rather
# than deleted, and a stale -wal is never left next to the restored file
# (SQLite would replay it into the wrong database). The restored file is
# given to the image's nonroot UID (65532), mode 0600, whoever owned the
# snapshot.
#
# Usage: ./restore.sh backup/veira-<timestamp>.db
set -euo pipefail
cd "$(dirname "$0")"

file="${1:-}"
if [ -z "$file" ] || [ ! -f "$file" ]; then
    echo "usage: ./restore.sh backup/veira-<timestamp>.db" >&2
    exit 2
fi
if [ -n "$(docker compose ps -q --status running veira 2>/dev/null)" ]; then
    echo "veira is running: stop it first (make restore does)." >&2
    exit 1
fi

exec 9>"deploy.lock"
flock -n 9 || {
    echo "another deploy operation (backup.sh/upgrade.sh) is already running here." >&2
    exit 1
}

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
docker run --rm --network none \
    -v "$PWD/data":/data -v "$(realpath "$file")":/restore.db:ro \
    busybox:1.37 sh -euc "
        keep=/data/pre-restore-$stamp
        mkdir \$keep
        for f in veira.db veira.db-wal veira.db-shm; do
            if [ -e /data/\$f ]; then mv /data/\$f \$keep/; fi
        done
        cp /restore.db /data/veira.db.restoring
        chown 65532:65532 /data/veira.db.restoring \$keep
        chmod 600 /data/veira.db.restoring
        mv /data/veira.db.restoring /data/veira.db
    "
echo "restored $file; the database it replaced is in data/pre-restore-$stamp/"
