#!/usr/bin/env bash
# Local Sui network with faucet, owned by the harness.
#
#   localnet.sh up       start in the background, wait until RPC and faucet answer
#   localnet.sh down     stop it
#   localnet.sh status   exit 0 when ready
#   localnet.sh reset    stop, wipe chain state, regenerate genesis
#   localnet.sh run      foreground (for nx continuous tasks)
#
# State persists in .sui/localnet across restarts until `reset`. Local deployment
# records are wiped on reset because their object IDs no longer exist.
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

GENESIS_MARKER="$SUI_LOCALNET_DIR/network.yaml"
LOGFILE="$SUI_LOCALNET_DIR/sui.log"
READY_TIMEOUT="${SUI_LOCALNET_READY_TIMEOUT:-120}"

ensure_genesis() {
  [[ -f "$GENESIS_MARKER" ]] && return 0
  log "generating localnet genesis in $SUI_LOCALNET_DIR"
  mkdir -p "$SUI_LOCALNET_DIR"
  sui_cli genesis --working-dir "$SUI_LOCALNET_DIR" --with-faucet -f -q >/dev/null
}

port_owner() {
  ss -ltnpH "sport = :${SUI_LOCALNET_RPC##*:}" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2
}

start_args() {
  printf '%s\n' start --network.config "$SUI_LOCALNET_DIR" --with-faucet="${SUI_LOCALNET_FAUCET##*/}"
}

wait_ready() {
  local deadline=$((SECONDS + READY_TIMEOUT))
  until localnet_ready; do
    if ! localnet_pid >/dev/null; then
      tail -n 20 "$LOGFILE" >&2 || true
      die "localnet exited during startup; log: $LOGFILE"
    fi
    (( SECONDS < deadline )) || die "localnet not ready after ${READY_TIMEOUT}s; log: $LOGFILE"
    sleep 1
  done
}

cmd_up() {
  require_client
  if pid="$(localnet_pid)"; then
    wait_ready
    log "localnet already running (pid $pid)"
    return 0
  fi
  if owner="$(port_owner)" && [[ -n "$owner" ]]; then
    die "port ${SUI_LOCALNET_RPC##*:} is held by pid $owner, not this harness. Stop it first."
  fi
  ensure_genesis
  resolve_sui_bin
  mapfile -t args < <(start_args)
  log "starting localnet ($SUI_LOCALNET_RPC, faucet $SUI_LOCALNET_FAUCET)"
  setsid "$SUI_BIN" "${args[@]}" </dev/null >"$LOGFILE" 2>&1 &
  echo $! >"$SUI_LOCALNET_DIR/sui.pid"
  wait_ready
  log "localnet ready (pid $(localnet_pid), chain $(SUI_TIMEOUT=10 sui_client --client.env local chain-identifier | awk '/Hex:/ {print $2}'))"
}

cmd_down() {
  if pid="$(localnet_pid)"; then
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid"
    for _ in $(seq 30); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
    kill -0 "$pid" 2>/dev/null && kill -KILL -- "-$pid" 2>/dev/null
    log "localnet stopped"
  else
    log "localnet not running"
  fi
  rm -f "$SUI_LOCALNET_DIR/sui.pid"
}

cmd_status() {
  if pid="$(localnet_pid)" && localnet_ready; then
    log "localnet ready (pid $pid)"
  else
    log "localnet not ready"
    return 1
  fi
}

cmd_reset() {
  cmd_down
  rm -rf "$SUI_LOCALNET_DIR" "$SUI_DEPLOYMENTS_DIR/local"
  ensure_genesis
  log "localnet reset; run 'up' to start it"
}

cmd_run() {
  require_client
  ensure_genesis
  resolve_sui_bin
  mapfile -t args < <(start_args)
  exec "$SUI_BIN" "${args[@]}" </dev/null
}

case "${1:-}" in
  up | down | status | reset | run) "cmd_$1" ;;
  *) die "usage: localnet.sh up|down|status|reset|run" ;;
esac
