#!/bin/bash
set -euo pipefail
if [[ "${WAIT_FOR_PROXY:-0}" == 1 ]]; then
  ready() {
    timeout 3 bash -c '</dev/tcp/ccswitch/15721' 2>/dev/null &&
      grep -Eq '^[[:space:]]*(openai_base_url|base_url)[[:space:]]*=[[:space:]]*"http://ccswitch:15721/' "$CODEX_HOME/config.toml" &&
      test -s "$CODEX_HOME/cc-switch-model-catalog.json"
  }
  until ready && sleep 2 && ready; do
    echo 'Waiting for CC Switch listener and generated Codex aggregation config...'
    sleep 5
  done
fi
exec codex remote-control start
