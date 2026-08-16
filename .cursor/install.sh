#!/usr/bin/env bash
# Installs the toolchain docker_monitor.sh needs. Safe to re-run.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

APT_OPTS=(-y -qq -o Dpkg::Options::=--force-confold)
export DEBIAN_FRONTEND=noninteractive

missing_packages() {
    local pkg
    for pkg in "$@"; do
        dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q '^install ok installed$' || printf '%s\n' "$pkg"
    done
}

# fuse-overlayfs is required because the Cloud Agent VM is itself containerized
# and the kernel does not allow the default overlay2 storage driver there.
BASE_PACKAGES=(fuse3 fuse-overlayfs iptables shellcheck)
DOCKER_PACKAGES=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)

if [ ! -f /etc/apt/keyrings/docker.gpg ]; then
    sudo install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg |
        sudo gpg --dearmor --yes -o /etc/apt/keyrings/docker.gpg
    sudo chmod a+r /etc/apt/keyrings/docker.gpg
fi

UBUNTU_CODENAME=""
VERSION_CODENAME=""
# shellcheck disable=SC1091
. /etc/os-release
DOCKER_LIST="deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${UBUNTU_CODENAME:-$VERSION_CODENAME} stable"
if [ "$(cat /etc/apt/sources.list.d/docker.list 2>/dev/null)" != "$DOCKER_LIST" ]; then
    printf '%s\n' "$DOCKER_LIST" | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
    sudo apt-get update -qq
fi

mapfile -t NEEDED < <(missing_packages "${BASE_PACKAGES[@]}" "${DOCKER_PACKAGES[@]}")
if [ "${#NEEDED[@]}" -gt 0 ]; then
    sudo apt-get update -qq
    sudo apt-get install "${APT_OPTS[@]}" "${NEEDED[@]}"
fi

sudo install -m 0755 -d /etc/docker
printf '%s\n' '{"storage-driver":"fuse-overlayfs"}' | sudo tee /etc/docker/daemon.json >/dev/null

# Lets the agent user reach the daemon socket without sudo, as the README expects.
id -nG "$USER" | tr ' ' '\n' | grep -qx docker || sudo usermod -aG docker "$USER"

chmod +x docker_monitor.sh

bash -n docker_monitor.sh
docker --version
shellcheck --version | sed -n '2p'
