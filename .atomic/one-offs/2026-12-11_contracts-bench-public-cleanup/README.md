# Public cleanup, 11 Dec 2026: CI drafts

`ci.yml.draft` (gitleaks over full history, `forge test`, `sui move test`, `anchor build` and `cargo test-sbf`) and
`dependabot.yml.draft` are proposals. They are not under `.github/` on purpose: a CI change
needs the owner's yes. To adopt, move them to `.github/workflows/ci.yml` and
`.github/dependabot.yml`, and pin each action to a commit sha.
