# 🔷 EVM Development Checklist

## 🚀 Project Setup

### Initial Setup

- [ ] Initialize with Foundry: `forge init --vscode`
- [ ] Configure `.env` file (never commit!)
- [ ] Set up `.gitignore` with security patterns
- [ ] Install OpenZeppelin: `forge install OpenZeppelin/openzeppelin-contracts`
- [ ] Configure `foundry.toml` with optimizer settings
- [ ] Set up VS Code with Solidity extensions

### Key Management

- [ ] Install 1Password CLI or similar
- [ ] Configure hardware wallet for mainnet
- [ ] Set up multisig for treasury
- [ ] Document key rotation process
- [ ] Test deployment scripts with test keys

## 📝 Smart Contract Development

### Contract Structure (Patrick Collins Style)

- [ ] Add SPDX license identifier
- [ ] Specify pragma version (lock to specific)
- [ ] Order imports properly
- [ ] Define custom errors at top
- [ ] Declare interfaces before contract
- [ ] Order state variables by visibility
- [ ] Group functions by visibility/type
- [ ] Add NatSpec comments for all public functions

### Security Checklist

- [ ] Use `ReentrancyGuard` for external calls
- [ ] Implement `Pausable` for emergency stops
- [ ] Add `Ownable` or `AccessControl`
- [ ] Check for integer overflow (pre-0.8)
- [ ] Validate all inputs
- [ ] Use `SafeERC20` for token transfers
- [ ] Implement proper CEI pattern
- [ ] Add event logging for all state changes

### Gas Optimization

- [ ] Pack struct variables
- [ ] Use `immutable` and `constant`
- [ ] Minimize storage writes
- [ ] Use `unchecked` blocks carefully
- [ ] Cache array lengths in loops
- [ ] Use `calldata` over `memory`
- [ ] Implement batch operations

## 🧪 Testing Requirements

### Unit Tests

- [ ] Test happy path for all functions
- [ ] Test revert conditions
- [ ] Test edge cases (0, max values)
- [ ] Test access control
- [ ] Achieve 100% line coverage
- [ ] Document test scenarios

### Fuzz Testing

- [ ] Create fuzz tests for numeric inputs
- [ ] Bound inputs appropriately
- [ ] Test with extreme values
- [ ] Run with high iterations (10,000+)
- [ ] Document assumptions

### Invariant Testing

- [ ] Define system invariants
- [ ] Create handler contracts
- [ ] Test token conservation
- [ ] Test accounting accuracy
- [ ] Run overnight invariant campaigns

### Integration Tests

- [ ] Test with real protocols
- [ ] Use forked mainnet
- [ ] Test upgrade scenarios
- [ ] Simulate MEV attacks
- [ ] Test under high gas conditions

## 🔗 Chainlink Integration

### Price Feeds

- [ ] Use latest aggregator interface
- [ ] Implement price staleness checks
- [ ] Add circuit breaker logic
- [ ] Handle decimals properly
- [ ] Test with mock price feeds

### VRF (Randomness)

- [ ] Set up subscription
- [ ] Configure gas limits
- [ ] Handle callback failures
- [ ] Test request/fulfill cycle
- [ ] Monitor subscription balance

### Automation (Keepers)

- [ ] Implement checkUpkeep
- [ ] Optimize performUpkeep gas
- [ ] Test automation conditions
- [ ] Monitor upkeep performance
- [ ] Set up fallback mechanisms

### Functions

- [ ] Configure DON secrets
- [ ] Implement request building
- [ ] Handle response parsing
- [ ] Test error scenarios
- [ ] Monitor request costs

### CCIP

- [ ] Configure chain selectors
- [ ] Implement fee calculation
- [ ] Test message limits
- [ ] Handle failed messages
- [ ] Monitor cross-chain state

## 🚢 Deployment Process

### Pre-deployment

- [ ] Run all tests
- [ ] Check gas estimates
- [ ] Verify on testnet first
- [ ] Get security audit
- [ ] Prepare deployment docs
- [ ] Set up monitoring

### Deployment Script

- [ ] Use deterministic deployment
- [ ] Verify constructor args
- [ ] Check contract sizes (<24KB)
- [ ] Test upgrade path
- [ ] Verify source code

### Post-deployment

- [ ] Verify on Etherscan
- [ ] Transfer ownership to multisig
- [ ] Update documentation
- [ ] Set up monitoring alerts
- [ ] Test all functions on mainnet
- [ ] Announce deployment

## 📊 Monitoring & Maintenance

### On-chain Monitoring

- [ ] Set up event indexing
- [ ] Monitor gas usage
- [ ] Track transaction failures
- [ ] Alert on unusual activity
- [ ] Monitor contract balance

### Security Monitoring

- [ ] Subscribe to security alerts
- [ ] Monitor for similar exploits
- [ ] Set up pause mechanisms
- [ ] Plan incident response
- [ ] Schedule security reviews

## 🎯 Quality Gates

### Before Testnet

- [ ] 100% test coverage
- [ ] No high/critical Slither issues
- [ ] Fuzz tests pass 100k runs
- [ ] Gas optimization complete
- [ ] Internal review complete

### Before Mainnet

- [ ] External audit complete
- [ ] Testnet battle-tested (2+ weeks)
- [ ] Economic model validated
- [ ] Incident response planned
- [ ] Community review period

### Success Metrics

- [ ] Gas costs within budget
- [ ] No security incidents
- [ ] User adoption targets met
- [ ] Integration partnerships secured
- [ ] TVL growth trajectory
