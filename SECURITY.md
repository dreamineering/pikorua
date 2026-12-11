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

## Solana (Rust) advisories in `contracts/svm/Cargo.lock` (11 Dec 2026)

Read with OSV-Scanner v2.2.4 (`osv-scanner scan source --lockfile contracts/svm/Cargo.lock`),
which checks the RustSec and GitHub advisory databases. They come with Solana 2.1 and Anchor
0.31.1, the versions the pinned platform-tools (cargo 1.79) can build. Most of them clear only
when the toolchain pins move to Solana 2.2+ and a newer Anchor.

**In the on-chain program** (`counter`'s normal dependency tree, through `anchor-lang` and
`solana-program` 2.1): `bincode` 1.3.3 (unmaintained), `borsh` 0.10.4, `curve25519-dalek`
4.1.3, `libsecp256k1` 0.6.0 (unmaintained) and `rand` 0.7.3. The counter calls none of the
affected paths: it deserializes its own Anchor account, and does no signature, curve or random
operations.

**Only in the test harness** (Mollusk pulls in the Solana runtime and its HTTP client; none of
it runs on chain, and the tests make no network calls): `rustls` 0.21, `rustls-webpki` 0.101,
`rustls-pemfile`, `webpki-roots` 0.25, `h2` 0.3, `ed25519-dalek` 1.0.1, `curve25519-dalek`
3.2.1, `memmap2` 0.5, `solana_rbpf` 0.8.5, `serde_with` 3.16.1 (its fix needs Rust 1.88, past
the pinned 1.86), `chrono`, `humantime`, `atty`, `derivative` and `paste`. `openssl` was moved to
0.10.80, which clears its three advisories.
