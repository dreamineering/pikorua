# Pikorua: notes for agents

- Start with `bash tools/setup`; `bash tools/doctor` says what is on the machine.
- Run work through Nx targets (`pnpm nx run evm:test`, `pnpm nx run sui:test`). Chain commands go
  through `tools/tc`, which uses a native binary or the digest-pinned image from `toolchains.env`.
- Every version and image digest lives in `toolchains.env` and nowhere else.
- Never call `sui` directly: the Sui harness keeps its key in `contracts/sui/.sui` (gitignored),
  never `~/.sui`, and never prompts. See `contracts/sui/README.md`.
- A test or package that fails on arrival goes in its project's `quarantine.txt` with the reason;
  everything else stays green.
- Solana lives in `contracts/svm` (`pnpm nx run svm:test`). Its `Cargo.lock` is held to crates that
  platform-tools' cargo 1.79 can parse (README, "Solana: the counter starter").
