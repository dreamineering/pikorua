# Security

## Status

This is an experiment bench. No contract in it is deployed where it holds value, and none
has been audited. Do not deploy any of it to a network where it would hold value without an
audit of its own.

## Reporting

Report a vulnerability privately through GitHub's "Report a vulnerability" (Security tab →
Advisories). Please do not open a public issue for it.

## Known open dependency alerts (11 Dec 2026)

Read with `pnpm audit` at release, after the security overrides carried over from
the stackmates workspace (`pnpm-workspace.yaml`, the `overrides` block). Before those
overrides the same lockfile had 42 findings (22 high); after them it has 4, none high:

| Package    | Severity | Advisory            | Resolved | Comes in through                                                                 | Why it is held                                                                                          |
| ---------- | -------- | ------------------- | -------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| minimatch  | moderate | GHSA-g3hv-75wg-m249 | 10.2.5   | `nx`                                                                             | Fixed only in minimatch 11, which drops `makeRe`; Nx 22 calls it. Dev tooling only; no untrusted globs. |
| minimatch  | moderate | GHSA-c859-jr93-m5j4 | 10.2.5   | `nx`                                                                             | Same: the fix is in 11.0.8.                                                                             |
| minimatch  | low      | GHSA-3924-r96c-gp9w | 11.0.9   | `@chainlink/contracts > @arbitrum/nitro-contracts > patch-package > rimraf > glob` | Install-time tooling of a dependency whose build script does not run here (`ignoredBuiltDependencies`). |
| elliptic   | low      | GHSA-848j-6mx2-7j84 | 6.6.1    | `@chainlink/contracts > @eth-optimism/... > @ethersproject/signing-key`          | No patched version exists. Not used: the bench imports Chainlink's Solidity sources, not its JavaScript. |

The JavaScript packages are development dependencies: the bench compiles Solidity sources
from them and ships no JavaScript runtime.

## The Solana (Rust) alerts did not come across

The source workspace's Solana Cargo lockfile carried open Rust advisories (among them
rustls-webpki, through the Solana client crates' reqwest 0.11). No Solana program moved to
this repository (see the README, "Deliberately absent"), so there is no `Cargo.lock` here and
none of those alerts applies to it. When the first Solana program comes back, its lockfile's
advisories are read again and listed here.
