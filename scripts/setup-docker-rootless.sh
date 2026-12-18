#!/usr/bin/env bash
# Installs Ubuntu's docker.io and runs it rootless: the daemon is the owner's
# own process, there is no system daemon, no root socket and no docker group.
# Run once, by hand, as the owner (not with sudo; it asks for sudo itself).
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
    echo "Run this as yourself, not as root. It calls sudo where it must." >&2
    exit 1
fi

echo "== installing docker.io, buildx, rootlesskit, slirp4netns =="
sudo apt-get install -y docker.io docker-buildx rootlesskit slirp4netns uidmap

echo "== turning off the system-wide (root) daemon =="
sudo systemctl disable --now docker.service docker.socket || true

if id -nG | tr ' ' '\n' | grep -qx docker; then
    echo "== leaving the docker group (it is root-equivalent) =="
    sudo gpasswd -d "$USER" docker
fi

setuptool="$(command -v dockerd-rootless-setuptool.sh || true)"
if [ -z "$setuptool" ] && [ -x /usr/share/docker.io/contrib/dockerd-rootless-setuptool.sh ]; then
    setuptool=/usr/share/docker.io/contrib/dockerd-rootless-setuptool.sh
fi
if [ -z "$setuptool" ]; then
    echo "dockerd-rootless-setuptool.sh was not found; docker.io's layout has changed." >&2
    exit 1
fi
export PATH="$(dirname "$setuptool"):$PATH"

echo "== setting up the rootless daemon as a user service =="
"$setuptool" install --force

systemctl --user enable --now docker
docker context inspect rootless >/dev/null 2>&1 \
    || docker context create rootless --docker "host=unix://$XDG_RUNTIME_DIR/docker.sock" >/dev/null
docker context use rootless

echo "== checking =="
docker info --format '{{.SecurityOptions}}' | grep -q rootless \
    && echo "OK: the daemon is rootless" \
    || { echo "FAIL: the daemon is not rootless" >&2; exit 1; }
[ -S /var/run/docker.sock ] \
    && echo "WARN: a root socket still exists at /var/run/docker.sock" \
    || echo "OK: no root socket"
id -nG | tr ' ' '\n' | grep -qx docker \
    && echo "WARN: still in the docker group until you log out and back in" \
    || echo "OK: not in the docker group"
echo "Done. Docker now runs as $USER; the context 'rootless' is the default."
