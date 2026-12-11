#!/usr/bin/env bash
# Walrus operations against the harness wallet and a repo-local config.
#
#   walrus.sh config            write .sui/walrus/client_config.yaml
#   walrus.sh info              print system info for the pinned context
#   walrus.sh get-wal [amount]  exchange testnet SUI for WAL
#   walrus.sh store <file>      store a blob, print its ID
#   walrus.sh blob-id <file>    compute a blob ID locally, no network
#   walrus.sh read <id> [out]   read a blob by ID
#   walrus.sh status            toolchain, config, wallet and WAL balance
#
# Never reads or writes ~/.config/walrus or ~/.sui.
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

# The published system objects differ per context and are what make a blob ID
# verifiable against the right network. They are read from the upstream config
# the CLI ships with, so a context bump does not need hand-transcribed IDs.
write_config() {
  require_client
  mkdir -p "$WALRUS_STATE_DIR"
  resolve_walrus_bin

  local upstream="$WALRUS_STATE_DIR/upstream-client_config.yaml"
  if [[ ! -f "$upstream" ]]; then
    log "fetching upstream walrus client config for $WALRUS_CONTEXT"
    curl -fL --retry 3 -m 60 -o "$upstream" \
      "https://raw.githubusercontent.com/MystenLabs/walrus/$WALRUS_RELEASE/setup/client_config.yaml" ||
      die "could not fetch upstream client config; network required for first setup"
  fi

  WALRUS_CONFIG="$WALRUS_CONFIG" SUI_CLIENT_CONFIG="$SUI_CLIENT_CONFIG" \
  WALRUS_CONTEXT="$WALRUS_CONTEXT" UPSTREAM="$upstream" python3 - <<'PY'
import os, re, sys
from pathlib import Path

upstream = Path(os.environ['UPSTREAM']).read_text()
context = os.environ['WALRUS_CONTEXT']
wallet = os.environ['SUI_CLIENT_CONFIG']

# Keep every upstream context verbatim; only bind the wallet and default
# context. Rewriting the system/staking object IDs by hand is how a config
# silently points at the wrong network.
lines = upstream.splitlines()
out, in_target, bound = [], False, False
for line in lines:
    if re.match(r'^  [a-z0-9_-]+:\s*$', line):
        in_target = line.strip().rstrip(':') == context
    if line.startswith('default_context:'):
        continue
    if in_target and re.match(r'^\s+#?\s*path:\s*', line):
        indent = len(line) - len(line.lstrip())
        out.append(' ' * indent + f'path: {wallet}')
        bound = True
        continue
    out.append(line)

if not bound:
    sys.exit(f'no wallet_config.path placeholder found for context {context}')

out.append(f'default_context: {context}')
Path(os.environ['WALRUS_CONFIG']).write_text('\n'.join(out) + '\n')
PY
  log "wrote $WALRUS_CONFIG (context $WALRUS_CONTEXT, wallet $SUI_CLIENT_CONFIG)"
}

# Reads n_shards back from the network and compares it to the pin. A spike that
# hardcodes shards computes blob IDs that silently stop matching if this drifts.
check_shards() {
  local reported
  reported="$(walrus_cli info 2>/dev/null | sed -n 's/^Number of shards:[[:space:]]*\([0-9]\+\).*/\1/p' | head -1)" || true
  if [[ -z "$reported" ]]; then
    printf 'shards: unknown (walrus info unavailable)\n'
    return 0
  fi
  if [[ "$reported" == "$WALRUS_SHARDS" ]]; then
    printf 'shards: %s (matches WALRUS_SHARDS)\n' "$reported"
  else
    printf 'shards: %s but toolchain.env pins %s — blob IDs computed from the pin are WRONG\n' \
      "$reported" "$WALRUS_SHARDS"
    return 1
  fi
}

case "${1:-}" in
  config) write_config ;;
  info) shift; walrus_cli info "$@" ;;
  get-wal)
    walrus_cli get-wal ${2:+--amount "$2"}
    ;;
  store)
    [[ -n "${2:-}" ]] || die "usage: walrus.sh store <file> [epochs]"
    walrus_cli store "$2" --epochs "${3:-5}"
    ;;
  blob-id)
    [[ -n "${2:-}" ]] || die "usage: walrus.sh blob-id <file>"
    walrus_cli blob-id "$2"
    ;;
  read)
    [[ -n "${2:-}" ]] || die "usage: walrus.sh read <blob-id> [out-file]"
    walrus_cli read "$2" ${3:+--out "$3"}
    ;;
  status)
    resolve_walrus_bin
    printf 'walrus:    %s (%s)\n' "$WALRUS_CLI_VERSION" "$WALRUS_BIN"
    printf 'context:   %s\n' "$WALRUS_CONTEXT"
    printf 'config:    %s\n' "$([[ -f "$WALRUS_CONFIG" ]] && echo "$WALRUS_CONFIG" || echo 'missing -> nx run sui:walrus-config')"
    printf 'aggregator:%s\n' " $WALRUS_AGGREGATOR"
    if [[ -f "$WALRUS_CONFIG" && -f "$SUI_CLIENT_CONFIG" ]]; then
      check_shards || true
      local_wal="$(walrus_cli info 2>/dev/null | head -3 | tr '\n' ' ')" || true
      [[ -n "$local_wal" ]] && printf 'system:    %s\n' "$local_wal"
    fi
    ;;
  *) die "usage: walrus.sh config|info|get-wal|store|blob-id|read|status" ;;
esac
