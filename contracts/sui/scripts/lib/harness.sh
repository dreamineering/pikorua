#!/usr/bin/env bash
# Shared environment for every Sui harness script. Source it; do not execute it.
#
# Guarantees:
# - Never reads or writes ~/.sui: client state lives in contracts/sui/.sui/client.
# - Never prompts: stdin is closed and every CLI call has a timeout.
# - Uses the pinned CLI from toolchains.env (native, else the pinned image via tools/tc),
#   or fails with a fix.

set -euo pipefail

SUI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SUI_STATE_DIR="${SUI_HARNESS_STATE_DIR:-$SUI_ROOT/.sui}"
SUI_CLIENT_DIR="$SUI_STATE_DIR/client"
SUI_LOCALNET_DIR="$SUI_STATE_DIR/localnet"
SUI_DEPLOYMENTS_DIR="$SUI_ROOT/deployments"
WALRUS_STATE_DIR="$SUI_STATE_DIR/walrus"

SUI_LOCALNET_RPC="${SUI_LOCALNET_RPC:-http://127.0.0.1:9000}"
SUI_LOCALNET_FAUCET="${SUI_LOCALNET_FAUCET:-http://127.0.0.1:9123}"
SUI_TIMEOUT="${SUI_TIMEOUT:-600}"

# shellcheck source=../../toolchain.env
source "$SUI_ROOT/toolchain.env"

SUI_INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/pikorua/sui/$SUI_RELEASE"
WALRUS_INSTALL_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/pikorua/walrus/$WALRUS_RELEASE"

export SUI_CONFIG_DIR="$SUI_CLIENT_DIR"
export SUI_CLIENT_CONFIG="$SUI_CLIENT_DIR/client.yaml"
# Walrus reads WALRUS_CONFIG; never ~/.config/walrus. Its wallet_config.path is
# written to point at the harness Sui client, so blob payments and ownership
# come from the same repo-local key as every other harness operation.
export WALRUS_CONFIG="$WALRUS_STATE_DIR/client_config.yaml"

log() { printf '[sui-harness] %s\n' "$*" >&2; }
die() { printf '[sui-harness] error: %s\n' "$*" >&2; exit 1; }

# Prints the version of a sui binary, e.g. 1.82.2, or nothing.
sui_binary_version() {
  "$1" --version 2>/dev/null </dev/null | awk '{print $2}' | cut -d- -f1
}

# Resolves the pinned binary: the harness install first, then PATH if it matches.
resolve_sui_bin() {
  if [[ -n "${SUI_BIN:-}" ]]; then return 0; fi
  local candidate
  for candidate in "$SUI_INSTALL_DIR/sui" "$(command -v sui 2>/dev/null || true)"; do
    if [[ -n "$candidate" && -x "$candidate" && "$(sui_binary_version "$candidate")" == "$SUI_CLI_VERSION" ]]; then
      SUI_BIN="$candidate"
      return 0
    fi
  done
  # No native pin: run the digest-pinned image through tools/tc when a runtime exists.
  if [[ -z "${SUI_NO_CONTAINER:-}" ]] && { command -v podman >/dev/null 2>&1 || command -v docker >/dev/null 2>&1; }; then
    SUI_BIN="$SUI_ROOT/../../tools/bin/sui"
    export TC_MODE=container
    return 0
  fi
  local found="none"
  if command -v sui >/dev/null 2>&1; then found="$(sui_binary_version "$(command -v sui)")"; fi
  die "sui $SUI_CLI_VERSION required (found: $found). Run: pnpm nx run sui:install"
}

# Prints the version of a walrus binary, e.g. 1.59.0, or nothing. `walrus
# --version` prints "walrus 1.59.0-<commit>", so the commit suffix is dropped.
walrus_binary_version() {
  "$1" --version 2>/dev/null </dev/null | awk '{print $2}' | cut -d- -f1
}

resolve_walrus_bin() {
  if [[ -n "${WALRUS_BIN:-}" ]]; then return 0; fi
  local candidate
  for candidate in "$WALRUS_INSTALL_DIR/walrus" "$(command -v walrus 2>/dev/null || true)"; do
    if [[ -n "$candidate" && -x "$candidate" && "$(walrus_binary_version "$candidate")" == "$WALRUS_CLI_VERSION" ]]; then
      WALRUS_BIN="$candidate"
      return 0
    fi
  done
  local found="none"
  if command -v walrus >/dev/null 2>&1; then found="$(walrus_binary_version "$(command -v walrus)")"; fi
  die "walrus $WALRUS_CLI_VERSION required (found: $found). Run: pnpm nx run sui:install"
}

# Runs the pinned Walrus CLI non-interactively against the harness config.
walrus_cli() {
  resolve_walrus_bin
  require_walrus_config
  timeout --foreground "$SUI_TIMEOUT" "$WALRUS_BIN" --config "$WALRUS_CONFIG" --context "$WALRUS_CONTEXT" "$@" </dev/null
}

require_walrus_config() {
  [[ -f "$WALRUS_CONFIG" ]] || die "no harness walrus config. Run: pnpm nx run sui:walrus-config"
}

# Runs the pinned CLI non-interactively with the harness config.
sui_cli() {
  resolve_sui_bin
  timeout --foreground "$SUI_TIMEOUT" "$SUI_BIN" "$@" </dev/null
}

# Runs a `sui client` subcommand against the harness config and a chosen env.
sui_client() {
  require_client
  sui_cli client --client.config "$SUI_CLIENT_CONFIG" "$@"
}

require_client() {
  [[ -f "$SUI_CLIENT_CONFIG" ]] || die "no harness client config. Run: pnpm nx run sui:bootstrap"
}

# Lists Move packages that can actually build: a Move.toml next to sources/.
move_packages() {
  find "$SUI_ROOT/move" -name Move.toml -not -path '*/build/*' -printf '%h\n' | sort | while read -r dir; do
    [[ -d "$dir/sources" ]] && printf '%s\n' "${dir#"$SUI_ROOT"/}"
  done
}

localnet_pid() {
  local pidfile="$SUI_LOCALNET_DIR/sui.pid"
  [[ -f "$pidfile" ]] || return 1
  local pid; pid="$(cat "$pidfile")"
  kill -0 "$pid" 2>/dev/null || return 1
  printf '%s\n' "$pid"
}

localnet_ready() {
  curl -fsS -m 2 -o /dev/null "$SUI_LOCALNET_FAUCET/" 2>/dev/null &&
    SUI_TIMEOUT=10 sui_client --client.env local chain-identifier >/dev/null 2>&1
}
