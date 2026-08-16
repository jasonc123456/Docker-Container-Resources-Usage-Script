#!/usr/bin/env bash
# Brings the Docker daemon up on every boot. Safe to re-run.
set -euo pipefail

DOCKERD_LOG=/var/log/dockerd.log

docker_ready() {
    sudo docker info >/dev/null 2>&1
}

if docker_ready; then
    echo "Docker daemon already running."
else
    # systemd is not the init process in this VM, so dockerd is supervised directly.
    sudo rm -f /var/run/docker.pid
    sudo sh -c "nohup dockerd >>'$DOCKERD_LOG' 2>&1 &"

    for _ in $(seq 1 60); do
        docker_ready && break
        sleep 1
    done

    if ! docker_ready; then
        echo "Docker daemon failed to become ready. Last log lines:" >&2
        sudo tail -n 40 "$DOCKERD_LOG" >&2 || true
        exit 1
    fi
    echo "Docker daemon is ready."
fi

sudo docker version --format 'Server {{.Server.Version}} ({{.Server.Os}}/{{.Server.Arch}})'
