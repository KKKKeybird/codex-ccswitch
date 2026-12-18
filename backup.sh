#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
mkdir -p backups
echo 'Finish all active Codex work before taking this offline backup.'
docker compose stop codex ccswitch
out="backups/state-$(date +%Y%m%d-%H%M%S).tar.gz"
# On NAS run this script as a user who can read uid 1000 files.
tar -czf "$out" data/codex data/ccswitch-home .env
chmod 600 "$out"
echo "Sensitive backup created: $out"
echo 'Services remain stopped intentionally. Start ccswitch first, verify routing, then codex.'
