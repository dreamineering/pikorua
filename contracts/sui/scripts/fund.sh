#!/usr/bin/env bash
# Funds the harness address on localnet until it holds MIN_COINS gas coins.
# Testnet and devnet faucets are rate-limited and web-gated; this prints the link instead.
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

env="${SUI_ENV:-local}"
min_coins="${MIN_COINS:-2}"
address="$(sui_client active-address)"

gas_coins() {
  sui_client --client.env "$env" gas --json |
    node -e 'let s="";process.stdin.on("data",(d)=>(s+=d)).on("end",()=>process.stdout.write(String(JSON.parse(s).gasCoins?.length ?? 0)))'
}

if [[ "$env" != "local" ]]; then
  log "$env faucet is web-gated: https://faucet.sui.io/?address=$address"
  log "note: testnet faucet credits an address balance, not Coin objects; publishing needs a Coin"
  exit 0
fi

localnet_ready || die "localnet not ready. Run: pnpm nx run sui:localnet-up"

have="$(gas_coins)"
if (( have >= min_coins )); then
  log "$address already has $have gas coins on local"
  exit 0
fi

sui_client --client.env local faucet --url "$SUI_LOCALNET_FAUCET/v2/gas" >/dev/null
for _ in $(seq 30); do
  have="$(gas_coins)"
  (( have >= min_coins )) && { log "$address funded: $have gas coins on local"; exit 0; }
  sleep 1
done
die "faucet request sent but coins did not arrive within 30s"
