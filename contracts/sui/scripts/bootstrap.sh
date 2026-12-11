#!/usr/bin/env bash
# Creates the harness client config (contracts/sui/.sui/client) without prompting.
# Idempotent: re-running only adds missing envs. The recovery phrase of the
# generated key is written to RECOVERY.txt (0600) instead of a terminal.
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

declare -A ENVS=(
  [local]="$SUI_LOCALNET_RPC"
  [devnet]="https://fullnode.devnet.sui.io:443"
  [testnet]="https://fullnode.testnet.sui.io:443"
  [mainnet]="https://fullnode.mainnet.sui.io:443"
)

# Localnet only by default: a public network is registered when it is named on
# purpose, e.g. SUI_ENVS="local testnet" bootstrap.sh. The active env stays local
# unless SUI_ENV names one of them.
read -r -a wanted <<<"${SUI_ENVS:-local}"
for alias in "${wanted[@]}"; do
  [[ -n "${ENVS[$alias]:-}" ]] || die "unknown env $alias in SUI_ENVS (local, devnet, testnet or mainnet)"
done

mkdir -p "$SUI_CLIENT_DIR"
chmod 700 "$SUI_STATE_DIR" "$SUI_CLIENT_DIR"

if [[ ! -f "$SUI_CLIENT_CONFIG" ]]; then
  log "creating client config in $SUI_CLIENT_DIR"
  umask 077
  sui_cli client --client.config "$SUI_CLIENT_CONFIG" -y envs >"$SUI_CLIENT_DIR/RECOVERY.txt" 2>&1 ||
    die "client init failed; see $SUI_CLIENT_DIR/RECOVERY.txt"
  log "recovery phrase for the generated key saved to $SUI_CLIENT_DIR/RECOVERY.txt"
fi

existing="$(sui_client envs --json | tr -d '\n')"
for alias in "${wanted[@]}"; do
  if ! grep -q "\"alias\": *\"$alias\"" <<<"$existing"; then
    sui_client new-env --alias "$alias" --rpc "${ENVS[$alias]}" >/dev/null
    log "added env $alias -> ${ENVS[$alias]}"
  fi
done

sui_client switch --env "${SUI_ENV:-local}" >/dev/null
log "active env: $(sui_client active-env)  address: $(sui_client active-address)"
