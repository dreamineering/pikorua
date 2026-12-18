# Pikorua

A multi-chain smart contract bench in one Nx workspace: Solidity on Foundry (EVM), Move on Sui
and Rust on Solana (Anchor), with every toolchain pinned in one file and run natively or in a
digest-pinned container. The idea is Scaffold-ETH's loop (change a contract, see the result)
across chains and oracles in one repository. It is a place to experiment, not a library:
nothing here is audited or deployed where it holds value. No token is issued, offered or planned:
every token contract here is a teaching example.

## Start

```bash
bash tools/setup      # or: pnpm install && pnpm nx run pikorua:setup
```

One command, on a laptop, in the devcontainer or for an agent. It installs the workspace,
fetches forge-std at its pinned commit, installs the pinned Sui CLI (Linux x86_64, checksum
verified) or pulls its image, bootstraps the Sui harness (repo-local keys, never `~/.sui`) and
ends with the doctor. Then:

```bash
pnpm nx run pikorua:doctor           # what is on this machine: native, image, or SKIP
pnpm nx run evm:build                # forge build
pnpm nx run evm:test                 # forge test
pnpm nx run sui:test                 # sui move test on every package
pnpm nx run svm:build                # anchor build: the counter program and its IDL
pnpm nx run svm:test                 # Mollusk tests of the counter, in process, no validator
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
contracts/svm/          Solana: Anchor workspace, programs/counter (program and Mollusk tests)
.devcontainer/          the pinned development image
.atomic/blueprint.yaml  environment blueprint for agents
```

## Solana: the counter starter

`contracts/svm/programs/counter` is a per-wallet counter: `initialize` creates the caller's
counter at the PDA `["counter", wallet]`, and `increment` adds one, for that wallet only. Its
tests (`programs/counter/tests/counter.rs`) run the built program in process with
[Mollusk](https://github.com/anza-xyz/mollusk), so they need no validator: a counter starts at
zero and belongs to its caller, increments add one, a stranger's increment fails its seeds
check, and a second `initialize` fails.

Two things to know before you change it:

- The on-chain build uses Solana's platform-tools v1.43, whose cargo is 1.79. The program
  declares `rust-version = "1.79"`, and `Cargo.lock` holds a few crates below their newest
  release (`blake3` 1.5.5, `ahash` 0.8.11, `async-compression` 0.4.18) because the newest use
  Rust 2024. After `cargo update`, rebuild; if a manifest fails to parse, pin that crate back with
  `cargo update -p <crate> --precise <version>`.
- The program id in `declare_id!` and `Anchor.toml` is the bench's. Before you deploy your own,
  run `pnpm nx run svm:keys-sync`, which writes the id of your local keypair
  (`target/deploy/counter-keypair.json`, gitignored) into both.

## Proof

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs gitleaks over the full history,
`evm:test`, `sui:test`, `svm:build` and `svm:test` on every pull request and on `main`.

Recorded at release (11 Dec 2026), on Linux x86_64 with docker 29.8.2:

| Command | Ran in | Result |
| ------- | ------ | ------ |
| `pnpm nx run evm:test` (`forge test`, every test) | Foundry image via `tc` | `29 tests passed, 0 failed` |
| `pnpm nx run sui:test` | native sui 1.82.2 | every package green, none quarantined |
| `pnpm nx run svm:build` | Anchor image via `tc` | `counter.so` and `target/idl/counter.json` |
| `pnpm nx run svm:test` (`cargo test-sbf`) | Anchor image via `tc` | `4 passed; 0 failed` (Mollusk) |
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
| 6 Anchor programs from the source workspace | Solana programs | None compiled under Anchor 0.31.1; the starter `counter` program in `contracts/svm` takes their place |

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
- The Anchor image is about 7 GB and carries Solana 2.1.0 (platform-tools v1.43, cargo 1.79);
  the devcontainer installs 2.1.15 on top. A cold `svm:build` takes about 15 minutes, most of it
  the IDL build; later builds reuse the cache in `~/.cache/pikorua/anchor`.
- `tools/tc` prefers any native binary on PATH, whatever its version. Use `TC_MODE=container`
  for the pinned one.
- With rootful docker the Anchor image runs as root (its toolchain lives in `/root`); `tools/tc`
  hands what it wrote back to you when the command ends. Rootless podman maps it to you.
- The Sui package `prediction_game` sets its display image URL to an `example.com` placeholder
  (`sources/receipt.move`); point it at your own host before publishing.
- Dependency licences (read with `pnpm licenses list`): mostly MIT, ISC, BSD and Apache-2.0.
  `@chainlink/contracts`, `@chainlink/contracts-ccip` and `@arbitrum/nitro-contracts` (pulled in
  by Chainlink) are BUSL-1.1 as packages; every Chainlink file the bench imports carries
  `SPDX-License-Identifier: MIT`, and the bench does not redistribute them. The Solana crates
  (`cargo metadata` in `contracts/svm`) are MIT, Apache-2.0, BSD, ISC, Zlib or Unicode-3.0,
  except `webpki-roots` 0.25.4 (MPL-2.0), which only the Mollusk test harness pulls in. The root Sui package's `Move.toml`
  says Apache-2.0, as it did at the source. The repository's own code is MIT.

## Licence

MIT, see [`LICENSE`](LICENSE). Credits: [`CREDITS.md`](CREDITS.md). Contributing:
[`CONTRIBUTING.md`](CONTRIBUTING.md). Security: [`SECURITY.md`](SECURITY.md).
