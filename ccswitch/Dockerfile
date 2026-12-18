FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0
ARG TARGETARCH
ARG CCSWITCH_VERSION=4.0.56
ARG CCSWITCH_SHA256=0d82f0543d08da2794a6e6538d01a81e3c987601fe6bf82565560a0c44aab4ff
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl jq xvfb x11-utils x11vnc novnc websockify openbox dbus-daemon dbus-x11 fonts-dejavu fonts-noto-cjk; \
    case "$TARGETARCH" in amd64) arch=x86_64;; arm64) arch=arm64;; *) echo "Unsupported architecture: $TARGETARCH" >&2; exit 1;; esac; \
    asset="CC-Switch-v${CCSWITCH_VERSION}-Linux-${arch}.deb"; \
    base=https://github.com/farion1231/cc-switch/releases/download/v${CCSWITCH_VERSION}; \
    curl -fsSL --retry 3 "$base/$asset" -o /tmp/cc-switch.deb; \
    echo "$CCSWITCH_SHA256  /tmp/cc-switch.deb" | sha256sum -c -; \
    apt-get install -y --no-install-recommends /tmp/cc-switch.deb; \
    test -x /usr/bin/cc-switch; \
    rm -rf /var/lib/apt/lists/* /tmp/cc-switch.deb; \
    useradd -m -u 1000 -s /bin/bash codex
COPY --chmod=755 start.sh /usr/local/bin/ccswitch-start
USER codex
ENV HOME=/home/codex DISPLAY=:99
WORKDIR /home/codex
ENTRYPOINT ["dbus-run-session", "--", "/usr/local/bin/ccswitch-start"]
