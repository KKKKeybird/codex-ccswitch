#!/bin/bash
set -euo pipefail
umask 077
export XDG_RUNTIME_DIR="$(mktemp -d /tmp/ccswitch-runtime.XXXXXX)"
chmod 700 "$XDG_RUNTIME_DIR"
pids=()
cleanup() {
  if (("${#pids[@]}")); then
    kill -TERM "${pids[@]}" 2>/dev/null || true
    wait "${pids[@]}" 2>/dev/null || true
  fi
  rm -rf "$XDG_RUNTIME_DIR"
}
trap cleanup EXIT
trap 'exit 0' TERM INT
test -r "$HOME/.vnc/passwd" || { echo "Set VNC password using README first" >&2; exit 1; }
Xvfb "$DISPLAY" -screen 0 1440x900x24 -nolisten tcp & pids+=("$!")
for i in {1..50}; do
  if xdpyinfo -display "$DISPLAY" >/dev/null 2>&1; then break; fi
  sleep 0.2
done
xdpyinfo -display "$DISPLAY" >/dev/null
openbox & pids+=("$!")
x11vnc -display "$DISPLAY" -localhost -rfbport 5900 -rfbauth "$HOME/.vnc/passwd" -forever -shared & pids+=("$!")
websockify --web /usr/share/novnc 0.0.0.0:6080 127.0.0.1:5900 & pids+=("$!")
/usr/bin/cc-switch & pids+=("$!")
# Restart the container if any essential process exits.
wait -n "${pids[@]}" || true
exit 1
