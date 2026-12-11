#!/usr/bin/env bash
# Publishes one Move package and records the result for scripts and TS spikes.
#
#   publish.sh <package-dir> [--env local|devnet|testnet|mainnet] [--gas-budget N]
#
# local:   ephemeral test-publish; the CLI's Pub.local.toml lives in .sui/localnet
#          and is wiped with the chain on `localnet reset`.
# others:  real publish, refused unless CONFIRM_PUBLISH=<env>:<package> is set; the
#          CLI writes Published.toml in the package (commit it). mainnet also needs
#          CONFIRM_MAINNET=<package>.
# Every env also gets deployments/<env>/<package>.json (local is gitignored).
source "$(dirname "${BASH_SOURCE[0]}")/lib/harness.sh"

pkg="" env="${SUI_ENV:-local}" budget="${GAS_BUDGET:-500000000}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) env="$2"; shift 2 ;;
    --env=*) env="${1#*=}"; shift ;;
    --gas-budget) budget="$2"; shift 2 ;;
    --gas-budget=*) budget="${1#*=}"; shift ;;
    -*) die "unknown option $1" ;;
    *) pkg="$1"; shift ;;
  esac
done
[[ -n "$pkg" ]] || die "usage: publish.sh <package-dir> [--env local|devnet|testnet|mainnet]"
[[ "$pkg" = /* ]] || pkg="$SUI_ROOT/$pkg"
[[ -f "$pkg/Move.toml" ]] || die "no Move.toml in $pkg"
name="$(basename "$pkg")"

case "$env" in
  local | devnet | testnet | mainnet) ;;
  *) die "unknown env $env (local, devnet, testnet or mainnet)" ;;
esac
# A publish beyond localnet is public and cannot be taken back, so the network and
# the package are named on purpose, in the environment, every time.
if [[ "$env" != local && "${CONFIRM_PUBLISH:-}" != "$env:$name" ]]; then
  die "publish to $env is real and permanent; rerun with CONFIRM_PUBLISH=$env:$name"
fi
if [[ "$env" == mainnet && "${CONFIRM_MAINNET:-}" != "$name" ]]; then
  die "mainnet publish needs CONFIRM_MAINNET=$name"
fi

out="$(mktemp)"; err="$(mktemp)"
trap 'rm -f "$out" "$err"' EXIT

if [[ "$env" == local ]]; then
  localnet_ready || die "localnet not ready. Run: pnpm nx run sui:localnet-up"
  sui_client --client.env local test-publish "$pkg" \
    --build-env "${SUI_BUILD_ENV:-testnet}" \
    --pubfile-path "$SUI_LOCALNET_DIR/Pub.local.toml" \
    --with-unpublished-dependencies --gas-budget "$budget" --json >"$out" 2>"$err" || {
    sed 's/\x1b\[[0-9;]*m//g' "$err" | grep -E -A3 '^error' >&2 || tail -n 20 "$err" >&2
    die "publish of $name to local failed"
  }
else
  sui_client --client.env "$env" publish "$pkg" --gas-budget "$budget" --json >"$out" 2>"$err" || {
    sed 's/\x1b\[[0-9;]*m//g' "$err" | grep -E -A3 '^error' >&2 || tail -n 20 "$err" >&2
    die "publish of $name to $env failed"
  }
fi

mkdir -p "$SUI_DEPLOYMENTS_DIR/$env"
record="$SUI_DEPLOYMENTS_DIR/$env/$name.json"
chain="$(SUI_TIMEOUT=30 sui_client --client.env "$env" chain-identifier | tail -n1 | awk '{print $NF}')"
node - "$out" "$record" "$name" "$env" "$chain" "$SUI_CLI_VERSION" <<'JS'
const fs = require('node:fs');
const [, , outPath, recordPath, name, env, chainId, toolchain] = process.argv;
const tx = JSON.parse(fs.readFileSync(outPath, 'utf8'));
if (tx.effects?.status?.status !== 'success') {
  console.error(JSON.stringify(tx.effects?.status));
  process.exit(1);
}
const changes = tx.objectChanges ?? [];
const pkg = changes.find((c) => c.type === 'published');
const created = changes
  .filter((c) => c.type === 'created')
  .map(({ objectId, objectType, owner }) => ({ objectId, objectType, owner }));
const record = {
  package: name,
  env,
  chainId,
  packageId: pkg.packageId,
  modules: pkg.modules,
  upgradeCap: created.find((c) => c.objectType === '0x2::package::UpgradeCap')?.objectId ?? null,
  created,
  digest: tx.digest,
  toolchain,
  publishedAt: new Date(Number(tx.timestampMs ?? Date.now())).toISOString(),
};
fs.writeFileSync(recordPath, `${JSON.stringify(record, null, 2)}\n`);
console.log(record.packageId);
JS
log "published $name to $env: $(node -p "require('$record').packageId") (record: ${record#"$SUI_ROOT"/})"
