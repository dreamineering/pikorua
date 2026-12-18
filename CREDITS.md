# Credits

Pikorua stands on other people's work. Thank you.

## Teaching and style

- **Patrick Collins and Cyfrin Updraft**: the contract layout order, NatSpec conventions,
  Foundry profiles and fuzz and invariant test structure follow his Foundry course
  ([Cyfrin/foundry-full-course-f23](https://github.com/Cyfrin/foundry-full-course-f23)).
  These files used to carry an `@author Patrick Collins Style Guide` tag, now credited here:
  - `contracts/evm/contracts/chainlink/AutomationConsumer.sol`
  - `contracts/evm/contracts/chainlink/CCIPTokenSender.sol`
  - `contracts/evm/contracts/chainlink/DataStreamsConsumer.sol`
  - `contracts/evm/test/fuzzing/AMM.invariant.t.sol`
  - `contracts/evm/test/fuzzing/Stablecoin.fuzz.t.sol`

  The same style shapes `contracts/evm/contracts/templates/PatrickCollinsTemplate.sol`,
  `examples/ExampleToken.sol`, `RandomNumberConsumer.sol`, `TokenPriceFeed.sol` and the profiles in
  `contracts/evm/foundry.toml`.
- **Scaffold-ETH**: the loop this bench aims for, where you change a contract and see the result.
- **Uniswap V2**: `SimpleAMM` follows the constant-product design of the V2 pair (minimum
  liquidity, 0.3% fee, reserve sync). It is a rewrite on OpenZeppelin ERC20; no Uniswap source is
  included.

## Libraries the code builds on

| Library | Licence | Used for |
| ------- | ------- | -------- |
| [forge-std](https://github.com/foundry-rs/forge-std) | MIT or Apache-2.0 | Foundry tests and scripts |
| [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts) | MIT | ERC20, ERC721, access control, guards |
| [Chainlink contracts](https://github.com/smartcontractkit/chainlink) | Package BUSL-1.1; every imported file MIT | Price feeds, VRF, Automation, Functions, CCIP |
| [Sui framework](https://github.com/MystenLabs/sui) | Apache-2.0 | Every Move package |
| [Anchor](https://github.com/solana-foundation/anchor) (`anchor-lang`) and [Solana](https://github.com/anza-xyz/agave) (`solana-program`) | Apache-2.0 | The counter program |
| [Mollusk](https://github.com/anza-xyz/mollusk) | MIT | In-process tests of the counter |
| [Foundry](https://github.com/foundry-rs/foundry), [Sui CLI](https://github.com/MystenLabs/sui), [Walrus](https://github.com/MystenLabs/walrus), [Anchor](https://github.com/solana-foundation/anchor), [gitleaks](https://github.com/gitleaks/gitleaks) | Their own | Pinned toolchains, run as published |

Full dependency licences: `pnpm licenses list`.
