# Sui dev harness

A reproducible loop for Sui experiments: pinned CLI, repo-local keys, a managed
localnet, and recorded deployments. Nothing here reads or writes `~/.sui`.

## Quick start

```bash
pnpm nx run sui:doctor              # what is missing, and the fix
pnpm nx run sui:localnet-up         # installs + bootstraps on first run
pnpm nx run sui:fund

pnpm nx run sui:new-experiment --args=my_idea
pnpm nx run sui:move-test --args=move/experiments/my_idea
pnpm nx run sui:publish --args=move/experiments/my_idea
cd contracts/sui/experiments-ts/my_idea && pnpm install --ignore-workspace && pnpm smoke
```

## Guarantees

| Problem it removes                                                          | How                                                                                                                                                                             |
| --------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sui` prompts for a config, hangs without a TTY, or aborts on a closed pipe | `bootstrap` creates the config up front; every call closes stdin and has a timeout; the recovery phrase goes to `.sui/client/RECOVERY.txt` (0600), never to a terminal or log   |
| Experiments share and mutate the global `~/.sui` wallet                     | `SUI_CONFIG_DIR=contracts/sui/.sui/client` (gitignored), one per checkout/worktree                                                                                              |
| CLI drift between machines and agents                                       | `toolchains.env` (repository root) pins the release; scripts refuse any other version                                                                                                              |
| "Is localnet up?" via `pgrep` and `sleep`                                   | `localnet-up` waits on the RPC and faucet answering; `localnet-status` exits 0 only when ready                                                                                  |
| Package IDs pasted by hand                                                  | `publish` writes `deployments/<env>/<package>.json`; spikes read it via `harness.ts`                                                                                            |
| One broken package turns the suite red forever                              | `quarantine.txt` lists known-broken packages; everything else must stay green                                                                                                   |
| Walrus reads the global `~/.config/walrus` and an unpinned wallet           | `WALRUS_CONFIG=contracts/sui/.sui/walrus/client_config.yaml`, generated from the upstream config for `WALRUS_RELEASE` with `wallet_config.path` bound to the harness Sui wallet |
| A spike hardcodes `n_shards` and silently computes wrong blob IDs           | `WALRUS_SHARDS` lives in `toolchains.env`; `doctor` reads `n_shards` back from the network and **fails** if they disagree                                                        |

## Targets

| Target                                         | Does                                                                                                                                                                                                                                                |
| ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `install`                                      | Installs `SUI_RELEASE` to `~/.local/share/pikorua/sui/<release>` (checksum-verified, ~1.2 GB) unless the `sui` on PATH already matches                                                                                                           |
| `bootstrap`                                    | Creates `.sui/client` with env `local` only, active env `local`. A public network is added when named on purpose: `SUI_ENVS="local testnet"`                                                                                                        |
| `doctor`                                       | Checks toolchain, config, localnet, package drift, npm pins                                                                                                                                                                                         |
| `build` / `test` / `lint`                      | All buildable, non-quarantined packages (`--build-env testnet`)                                                                                                                                                                                     |
| `move-test --args=<pkg>`                       | One package, ignoring quarantine                                                                                                                                                                                                                    |
| `localnet-up` / `-down` / `-status` / `-reset` | Background localnet with faucet. State persists until `reset`, which also wipes `deployments/local/`                                                                                                                                                |
| `localnet`                                     | Same, in the foreground (Nx continuous task)                                                                                                                                                                                                        |
| `fund`                                         | Faucets the harness address on localnet until it holds 2 gas coins                                                                                                                                                                                  |
| `publish --args="<pkg> [--env testnet]"`       | Local: ephemeral `test-publish`. Other envs: a real, permanent publish, refused unless `CONFIRM_PUBLISH=<env>:<package>` is set; the CLI writes `Published.toml` in the package, which you commit. `mainnet` also needs `CONFIRM_MAINNET=<package>` |
| `new-experiment --args=<name>`                 | Scaffolds `move/experiments/<name>` and `experiments-ts/<name>`                                                                                                                                                                                     |
| `walrus-config`                                | Writes `.sui/walrus/client_config.yaml` from the upstream config for `WALRUS_RELEASE`, binding the harness wallet. Every other context stays verbatim                                                                                               |
| `walrus-info`                                  | System info for `WALRUS_CONTEXT` (epoch, shards, node count, max blob size)                                                                                                                                                                         |
| `walrus-status`                                | Binary, context, config, aggregator, and a live shard check against the pin                                                                                                                                                                         |
| `walrus-get-wal`                               | Exchanges testnet SUI for WAL. Testnet only                                                                                                                                                                                                         |

## Layout

```text
toolchain.env            sources ../../toolchains.env (every pin in the repo)
quarantine.txt           packages that do not build under the pin, with reasons
scripts/lib/harness.sh   shared env: config dir, pinned binary, timeouts
scripts/templates/       experiment scaffold (package.json.tmpl keeps pnpm from adopting it)
experiments-ts/harness.ts  gRPC client + harness signer + deployment records for spikes
.sui/                    (gitignored) client keys, localnet chain state
deployments/<env>/       publish records; local/ is gitignored
```

## Known landmines (sui 1.82.2)

- With the active env set to `local`, `sui move build` refuses to pick
  dependencies. The harness always passes `--build-env testnet`
  (override with `SUI_BUILD_ENV`).
- Builds write `Move.lock` into packages that lack one. The CLI says to commit
  it; for packages on a floating `rev = "framework/testnet"` that is the only
  thing pinning the framework. `doctor` lists those packages.
- Public fullnodes no longer serve JSON-RPC. Spikes use `SuiGrpcClient`.
- The testnet faucet credits an address balance, not `Coin<SUI>` objects, so
  `publish --env testnet` needs a coin materialized first. Localnet is unaffected.
- `@mysten/sui` minors break APIs. Spikes pin `MYSTEN_SUI_NPM` exactly.

## Upgrading the toolchain

1. Edit `toolchains.env` at the repository root: `SUI_RELEASE`, `SUI_CLI_VERSION`, and the checksum
   (`gh api repos/MystenLabs/sui/releases/tags/<release> -q '.assets[]|select(.name|test("ubuntu-x86_64"))|.digest'`).
2. `pnpm nx run sui:install && pnpm nx run sui:test`.
3. Re-check quarantined packages with `move-test --args=<pkg>`; delete lines that now pass.
