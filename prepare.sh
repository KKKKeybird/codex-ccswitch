#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
mkdir -p data/codex data/ccswitch-home/.vnc workspace backups
# Use a dedicated set of directories; do not import a live Codex home.
if [[ ! -f .env ]]; then cp .env.example .env; fi
# Only adjust our dedicated directories (not arbitrary NAS paths).
if [[ "$(id -u)" != 1000 ]]; then
  echo 'Run: sudo chown -R 1000:1000 data/codex data/ccswitch-home workspace'
fi
echo 'Next: follow README, pull the CC Switch image and set VNC password before launching it.'
