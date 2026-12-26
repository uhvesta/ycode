#!/usr/bin/env bash
# Rolls a release out and waits for it.
set -euo pipefail

release=${1:?usage: roll.sh RELEASE [VALUES]}
values=${2:-values.yaml}

wait_for() {
  local tries=0
  until kubectl rollout status "deployment/$1" --timeout=30s; do
    if (( ++tries > 5 )); then
      echo "gave up on $1 after $tries tries" >&2
      return 1
    fi
  done
}

helm upgrade --install "$release" . --values "$values"
wait_for "$release-beacon"
