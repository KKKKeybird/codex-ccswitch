#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
docker compose config -q
docker compose ps
docker compose exec -T codex codex --version
docker compose exec -T codex codex login status
docker compose exec -T codex bash -c 'timeout 5 bash -c "</dev/tcp/ccswitch/15721"'
echo 'TCP reachable (does NOT establish model, credential or mobile compatibility).'
