# Contributing

Thanks for looking. Pikorua is an experiment bench: nothing here is audited or meant to
hold value (see [SECURITY.md](SECURITY.md)). Contributions that make the loop faster, clearer or
more honest are welcome.

## Set up

```bash
bash tools/setup
pnpm nx run pikorua:doctor
```

Every toolchain version lives in [`toolchains.env`](toolchains.env). `tools/tc` runs the
native binary when it is on PATH and otherwise the digest-pinned image.

## Before you open a pull request

1. `pnpm nx run evm:test`, `pnpm nx run sui:test` and `pnpm nx run svm:test` are green. CI runs
   them, and gitleaks, on every pull request.
2. A new contract or Move package comes with tests that exercise it.
3. A package or test that cannot pass yet goes in its project's `quarantine.txt` with the reason,
   not into a green suite by being skipped silently.
4. No secrets, real private keys or RPC keys. Use the placeholders in
   `contracts/evm/.env.example`. gitleaks runs with [`.gitleaks.toml`](.gitleaks.toml).
5. Code you copy in keeps its licence notice, and its author goes in [CREDITS.md](CREDITS.md).
   Only MIT-compatible code, please.
6. Bumping a pin? Change `toolchains.env` only, then run the doctor and both test targets.

## Reporting

Bugs and ideas: open an issue. Vulnerabilities: report them privately, as
[SECURITY.md](SECURITY.md) describes, never in a public issue.

## Licence

By contributing you agree your contribution is licensed under the repository's
[MIT licence](LICENSE).
