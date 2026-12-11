# Pikorua

A multi-chain smart contract bench in one Nx workspace: Solidity on Foundry (EVM) and Move on
Sui, with every toolchain pinned in one file and run natively or in a digest-pinned container.
The idea is Scaffold-ETH's loop (change a contract, see the result) across chains and oracles in
one repository: EVM and Sui today, with Solana's toolchain pinned and a first program to come. It is a place to experiment, not a library: nothing here is audited or deployed
where it holds value.

## Start

```bash
bash tools/setup      # or: pnpm install && pnpm nx run pikorua:setup
```

One command, on a laptop, in the devcontainer or for an agent. It installs the workspace,
fetches forge-std at its pinned commit, installs the pinned Sui CLI (Linux x86_64, checksum
verified) or pulls its image, bootstraps the Sui harness (repo-local keys, never `~/.sui`) and
ends with the doctor. Then:

```bash
pnpm nx run pikorua:doctor   # what is on this machine: native, image, or SKIP
pnpm nx run evm:build                # forge build
pnpm nx run evm:test                 # forge test
pnpm nx run sui:test                 # sui move test on every package
pnpm nx run sui:localnet-up          # managed Sui localnet; see contracts/sui/README.md
pnpm nx run evm:anvil                # local EVM chain on :8545
```

Requirements: Node (`.nvmrc`) and pnpm (`packageManager`), plus either the chain binaries or
podman/docker. With neither a binary nor a container runtime, a target prints
`[tc] SKIP <cmd>: ...` with the reason and exits 0; set `TC_STRICT=1` to make that a failure.

### Devcontainer

`.devcontainer/devcontainer.json` builds `localhost/pikorua-dev:toolchains` through
`tools/dev-image-build` (its `initializeCommand`), which passes every pin in `toolchains.env`
to `.devcontainer/Dockerfile` as a build argument. The image starts from the pinned Anchor
image (Rust 1.86.0, anchor-cli 0.31.1), adds Solana 2.1.15 as `Anchor.toml` would ask, the
Foundry binaries from the pinned Foundry image, Sui 1.82.2 and Walrus 1.59.0 from their
release archives checked against the pinned sha256, and Node and pnpm at their pins. Its
`postCreateCommand` is `bash tools/setup`.

### Agents

`.atomic/blueprint.yaml` (Devin semantics): `initialize` runs `tools/setup`, `maintenance`
refreshes dependencies and runs the doctor, `knowledge` says where the pins live and how
targets run.

## Pins

Every version and image digest is in [`toolchains.env`](toolchains.env), and only there.
`tools/tc`, `tools/setup`, `tools/doctor`, `tools/dev-image-build` and
`contracts/sui/toolchain.env` all read it.

| Tool       | Pin                                                       |
| ---------- | --------------------------------------------------------- |
| Node, pnpm | 26.13.1, 10.20.0                                          |
| Foundry    | v1.10.1, `ghcr.io/foundry-rs/foundry@sha256:477ed6a2…`    |
| forge-std  | v1.11.0 at 8e40513d                                       |
| Anchor     | 0.31.1, `quay.io/ottersec/anchor@sha256:21ab8a16…`        |
| Solana     | 2.1.15 (the Anchor image itself carries 2.1.0)            |
| Rust       | 1.86.0 (from the Anchor image)                            |
| Sui        | 1.82.2, `docker.io/mysten/sui-tools@sha256:e9a7ab52…`     |
| Walrus     | 1.59.0 (native only; no image)                            |
| gitleaks   | v8.30.1, `ghcr.io/gitleaks/gitleaks@sha256:c00b6bd0…`     |

`tools/tc <cmd>` runs `forge`, `cast`, `anvil`, `chisel`, `anchor`, `cargo`, `rustc`,
`solana*` or `sui` natively when the binary is on PATH, otherwise in the pinned image with the
repository mounted at its own path. `TC_MODE=container` forces the image. The Sui harness is
stricter: it uses a native `sui` only at the pinned version, else the image.

## Layout

```text
toolchains.env          every pin
tools/                  setup, doctor, tc, dev-image-build, forge-std-fetch
contracts/evm/          Foundry: contracts/, test/, script/, examples/, src/ (wagmi hook)
contracts/sui/          Sui Move packages under move/, the dev harness (scripts/), quarantine.txt
.devcontainer/          the pinned development image
.atomic/blueprint.yaml  environment blueprint for agents
```

## Proof

Recorded at release (11 Dec 2026), on Linux x86_64 with docker 29.8.2:

| Command | Ran in | Result |
| ------- | ------ | ------ |
| `pnpm nx run evm:test` (`forge test`, every test) | Foundry image via `tc` | `29 tests passed, 0 failed` |
| `pnpm nx run sui:test` | native sui 1.82.2 | every package green, none quarantined |
| gitleaks v8.30.1, `git` mode over full history, `.gitleaks.toml` | gitleaks image | `no leaks found` |

Several Sui packages build but have no tests yet (`cross_chain_bridge`, `depin_core`,
`experiments`, `smart_city`); `sui move test` passes them with 0 tests.

## Not included

Left out of this public bench on purpose. Each can come back when it builds under the pins and
has passing tests.

| What | Was | Why it is not here |
| ---- | --- | ------------------ |
| `contracts/evm/contracts/examples/03-Memecoin.sol` | EVM example | Not a lesson we want to publish, and it imported GPL-3.0 Uniswap V2 interfaces (`@uniswap/v2-core`, `@uniswap/v2-periphery`, now removed as dependencies) |
| `contracts/sui/move/collision` | Sui package | Did not build under sui 1.82.2 |
| `contracts/sui/move/device_registry` | Sui package | Did not build |
| `contracts/sui/move/governance` | Sui package | Did not build |
| `contracts/sui/move/healthcare` | Sui package | Did not build |
| `contracts/sui/move/incentives` | Sui package | Did not build |
| `contracts/sui/move/ptb_patterns` | Sui package | Did not build (unbound module, invalid modifiers) |
| `contracts/sui/move/test_framework` | Sui package | Did not build |
| `contracts/sui/move/tokenomics_validation` | Sui package | Did not build |
| `contracts/sui/Move.toml`, `Move.lock` (`stackmates_depin`) | Sui root package | No sources of its own; it swept in every package and the scaffold template and did not build |
| `contracts/sui/move/link`, `identity`, `loyalty` | Sui packages (the Links sketch, with `collision`) | An unfinished sketch: `link` and `identity` had no tests |
| Solana programs (6 Anchor programs) | Not moved from the source workspace | None compiled under Anchor 0.31.1; the toolchain stays pinned (`toolchains.env`, `tools/tc`, the devcontainer) so the first program to come back has a working path |

Three EVM fuzz and invariant tests that failed on arrival were fixed rather than dropped: the AMM
invariant handler minted without being the token owner and asserted three properties an AMM does
not have (K never falling across withdrawals, LP supply within 1% of sqrt(K) despite fees, and a
10x price band), now replaced by the true ones; the stablecoin fuzz tests transferred from an
account with no balance and compared absolute ETH balances to deltas.

## Limits

- Nothing here is audited. The examples and Chainlink consumers are teaching code.
- Linux x86_64 is the tested platform. `contracts/sui/scripts/install.sh` and the devcontainer
  download x86_64 Sui and Walrus archives; elsewhere the Sui target runs in the image (amd64
  under emulation on arm64) and Walrus has no route.
- The Anchor image is about 7 GB and carries Solana 2.1.0, not the 2.1.15 `Anchor.toml` asks
  for; the devcontainer installs 2.1.15 on top. No Solana program is here to build yet.
- `tools/tc` prefers any native binary on PATH, whatever its version. Use `TC_MODE=container`
  for the pinned one.
- With rootful docker the Anchor image runs as root and can leave root-owned files in
  `target/`; rootless podman maps them to you.
- The Sui package `prediction_game` sets its display image URL to an `example.com` placeholder
  (`sources/receipt.move`); point it at your own host before publishing.
- Dependency licences (read with `pnpm licenses list`): mostly MIT, ISC, BSD and Apache-2.0.
  `@chainlink/contracts`, `@chainlink/contracts-ccip` and `@arbitrum/nitro-contracts` (pulled in
  by Chainlink) are BUSL-1.1 as packages; every Chainlink file the bench imports carries
  `SPDX-License-Identifier: MIT`, and the bench does not redistribute them. The root Sui package's `Move.toml`
  says Apache-2.0, as it did at the source. The repository's own code is MIT.

## Licence

MIT, see [`LICENSE`](LICENSE). Credits: [`CREDITS.md`](CREDITS.md). Contributing:
[`CONTRIBUTING.md`](CONTRIBUTING.md). Security: [`SECURITY.md`](SECURITY.md).
