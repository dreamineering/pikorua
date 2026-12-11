#!/usr/bin/env bash
# Checks the Sui harness. Exits non-zero only on problems that block work.
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

problems=0
ok() { printf '  ok    %s\n' "$*"; }
warn() { printf '  warn  %s\n' "$*"; }
fail() { printf '  FAIL  %s\n' "$*"; problems=$((problems + 1)); }

echo "toolchain ($SUI_RELEASE)"
if (resolve_sui_bin) 2>/dev/null; then
  resolve_sui_bin; ok "sui $SUI_CLI_VERSION at $SUI_BIN"
else
  fail "sui $SUI_CLI_VERSION not found -> nx run sui:install"
fi
if command -v sui >/dev/null 2>&1; then
  path_version="$(sui_binary_version "$(command -v sui)")"
  [[ "$path_version" == "$SUI_CLI_VERSION" ]] || warn "sui on PATH is $path_version; harness targets ignore it"
fi

echo "client config ($SUI_CLIENT_DIR)"
if [[ -f "$SUI_CLIENT_CONFIG" ]] && (resolve_sui_bin) 2>/dev/null; then
  ok "active env $(sui_client active-env), address $(sui_client active-address)"
  [[ -f "$SUI_CLIENT_DIR/RECOVERY.txt" ]] && ok "recovery phrase on disk (0600): $SUI_CLIENT_DIR/RECOVERY.txt"
else
  fail "missing -> nx run sui:bootstrap"
fi

echo "localnet ($SUI_LOCALNET_RPC)"
if [[ -f "$SUI_CLIENT_CONFIG" ]] && localnet_pid >/dev/null && localnet_ready; then
  ok "running (pid $(localnet_pid))"
else
  warn "not running -> nx run sui:localnet-up"
fi

echo "move packages"
mapfile -t pkgs < <(move_packages)
quarantine_count="$(grep -cEv '^\s*(#|$)' "$SUI_ROOT/quarantine.txt" 2>/dev/null || true)"
ok "${#pkgs[@]} buildable package dir(s), ${quarantine_count:-0} quarantined (quarantine.txt)"
unlocked=()
for pkg in "${pkgs[@]}"; do
  if grep -q 'rev = "framework/' "$SUI_ROOT/$pkg/Move.toml" && ! git -C "$SUI_ROOT" ls-files --error-unmatch "$pkg/Move.lock" >/dev/null 2>&1; then
    unlocked+=("$pkg")
  fi
done
(( ${#unlocked[@]} )) && warn "floating framework rev with no committed Move.lock: ${unlocked[*]}"
find "$SUI_ROOT/move" -mindepth 1 -maxdepth 3 -name Move.toml -printf '%h\n' | while read -r dir; do
  [[ -d "$dir/sources" ]] || warn "${dir#"$SUI_ROOT"/} has Move.toml but no sources/ (skipped)"
done

echo "typescript"
root_pin="$(node -p "require('$SUI_ROOT/../../package.json').dependencies?.['@mysten/sui'] ?? ''" 2>/dev/null || true)"
if [[ -n "$root_pin" && "$root_pin" != "$MYSTEN_SUI_NPM" ]]; then
  warn "root package.json has @mysten/sui \"$root_pin\"; spikes pin $MYSTEN_SUI_NPM exactly"
else
  ok "@mysten/sui $MYSTEN_SUI_NPM"
fi

echo "walrus ($WALRUS_RELEASE, context $WALRUS_CONTEXT)"
if (resolve_walrus_bin) 2>/dev/null; then
  resolve_walrus_bin
  ok "walrus $WALRUS_CLI_VERSION at $WALRUS_BIN"
  if [[ -f "$WALRUS_CONFIG" ]]; then
    if grep -q "path: $SUI_CLIENT_CONFIG" "$WALRUS_CONFIG"; then
      ok "config bound to the harness wallet, not ~/.sui"
    else
      warn "$WALRUS_CONFIG does not bind the harness wallet -> nx run sui:walrus-config"
    fi
    # n_shards is an input to the blob ID encoding. If the network disagrees
    # with the pin, every locally computed blob ID is wrong, so this is a
    # blocking problem rather than a warning.
    reported="$(timeout 60 "$WALRUS_BIN" --config "$WALRUS_CONFIG" --context "$WALRUS_CONTEXT" info 2>/dev/null </dev/null |
      sed -n 's/^Number of shards:[[:space:]]*\([0-9]\+\).*/\1/p' | head -1)" || true
    if [[ -z "$reported" ]]; then
      warn "could not reach $WALRUS_CONTEXT to confirm shard count (offline?)"
    elif [[ "$reported" == "$WALRUS_SHARDS" ]]; then
      ok "n_shards $reported matches WALRUS_SHARDS"
    else
      fail "network reports $reported shards but toolchain.env pins $WALRUS_SHARDS; locally computed blob IDs are wrong"
    fi
  else
    warn "no walrus config -> nx run sui:walrus-config"
  fi
else
  warn "walrus $WALRUS_CLI_VERSION not installed -> nx run sui:install"
fi

walrus_pin="$(node -p "require('$SUI_ROOT/../../package.json').dependencies?.['@mysten/walrus'] ?? ''" 2>/dev/null || true)"
if [[ -n "$walrus_pin" && "$walrus_pin" != "$MYSTEN_WALRUS_NPM" ]]; then
  warn "root package.json has @mysten/walrus \"$walrus_pin\"; spikes pin $MYSTEN_WALRUS_NPM exactly"
fi

echo
if (( problems )); then echo "$problems blocking problem(s)"; exit 1; fi
echo "harness ready"
