#!/usr/bin/env bash
set -euo pipefail

# Run an explicit command when one is given (docker run IMAGE multica login).
if [ "$#" -gt 0 ]; then
  exec "$@"
fi

export MULTICA_DAEMON_DEVICE_NAME="${MULTICA_DAEMON_DEVICE_NAME:-${HOSTNAME}}"
# exec makes the daemon PID 1 so Kubernetes' SIGTERM reaches it directly.
exec multica daemon start --foreground
