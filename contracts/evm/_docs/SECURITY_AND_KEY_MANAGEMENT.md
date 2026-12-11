# 🔐 EVM Security & Key Management Guide

## Table of Contents

1. [Key Management Best Practices](#key-management)
2. [Environment Setup](#environment-setup)
3. [Hardware Wallet Integration](#hardware-wallets)
4. [Multi-Signature Patterns](#multi-signature)
5. [Common Vulnerabilities](#vulnerabilities)
6. [Security Checklist](#checklist)
7. [Emergency Procedures](#emergency)

## 🔑 Key Management Best Practices {#key-management}

### NEVER Do This

```bash
# ❌ NEVER hardcode private keys
const PRIVATE_KEY = "0x<private-key-pasted-into-source>"

# ❌ NEVER commit .env files
git add .env

# ❌ NEVER use brain wallets
const key = sha256("password123")

# ❌ NEVER share screens with private keys visible
```

### ALWAYS Do This

```bash
# ✅ Use environment variables
export PRIVATE_KEY=$(op read "op://blockchain/deployer/private-key")

# ✅ Use hardware wallets for mainnet
forge script Deploy.s.sol --ledger --hd-paths "m/44'/60'/0'/0/0"

# ✅ Use separate keys for each network
MAINNET_DEPLOYER_KEY=
TESTNET_DEPLOYER_KEY=
LOCAL_DEPLOYER_KEY=
```

## 🛡️ Environment Setup {#environment-setup}

### 1. Secure Key Storage Options

#### Option A: 1Password CLI (Recommended)

```bash
# Install 1Password CLI
brew install --cask 1password-cli

# Store key securely
op item create --category=password --title="Deployer Key" --vault="Blockchain" password="YOUR_PRIVATE_KEY"

# Use in scripts
export PRIVATE_KEY=$(op read "op://Blockchain/Deployer Key/password")
```

#### Option B: macOS Keychain

```bash
# Store key
security add-generic-password -a "$USER" -s "ETH_DEPLOYER_KEY" -w "YOUR_PRIVATE_KEY"

# Retrieve key
export PRIVATE_KEY=$(security find-generic-password -a "$USER" -s "ETH_DEPLOYER_KEY" -w)
```

#### Option C: Linux Secret Service

```bash
# Store using secret-tool
echo -n "YOUR_PRIVATE_KEY" | secret-tool store --label="ETH Deployer" account deployer

# Retrieve
export PRIVATE_KEY=$(secret-tool lookup account deployer)
```

### 2. .env File Template

```bash
# .env.example - COMMIT THIS
MAINNET_RPC_URL=https://eth-mainnet.g.alchemy.com/v2/YOUR-API-KEY
SEPOLIA_RPC_URL=https://eth-sepolia.g.alchemy.com/v2/YOUR-API-KEY

# DO NOT COMMIT THESE - Use secure storage
DEPLOYER_PRIVATE_KEY=
OWNER_PRIVATE_KEY=

# Etherscan for verification
ETHERSCAN_API_KEY=

# Security settings
REQUIRE_HARDWARE_WALLET=true
CONFIRM_MAINNET_DEPLOY=true
```

### 3. Git Security

```bash
# .gitignore - MUST HAVE
.env
.env.*
!.env.example
*.pem
*.key
*seed*
*mnemonic*
.secret

# Pre-commit hook to prevent accidents
#!/bin/bash
# .git/hooks/pre-commit
if git diff --cached --name-only | grep -E "(\.env|private|secret|mnemonic)"; then
    echo "⚠️  Attempting to commit sensitive files!"
    exit 1
fi
```

## 🔐 Hardware Wallet Integration {#hardware-wallets}

### Ledger Setup

```solidity
// Deploy script with Ledger support
contract DeployWithLedger is Script {
    function run() external {
        // Ledger derivation path
        uint256 deployerIndex = vm.envUint("LEDGER_ACCOUNT_INDEX");

        // Will prompt for Ledger confirmation
        vm.startBroadcast();

        MyContract deployed = new MyContract();

        vm.stopBroadcast();
    }
}
```

```bash
# Deploy with Ledger
forge script script/Deploy.s.sol \
    --rpc-url $RPC_URL \
    --ledger \
    --hd-paths "m/44'/60'/0'/0/0" \
    --broadcast
```

### Trezor Support

```bash
# Using Frame wallet for Trezor
forge script script/Deploy.s.sol \
    --rpc-url $RPC_URL \
    --with-gas-price 20000000000 \
    --broadcast \
    --verify
```

## 👥 Multi-Signature Patterns {#multi-signature}

### Safe (Gnosis Safe) Integration

```solidity
// Deploy through Safe
contract SafeDeploy is Script {
    address constant SAFE = 0x...; // Your Safe address

    function run() external {
        bytes memory deployData = abi.encodeWithSignature(
            "deployContracts()"
        );

        // Create Safe transaction
        console.log("Safe tx data:", deployData);
        console.log("Execute through Safe UI");
    }
}
```

### Deployment Key Hierarchy

```
Production Keys:
├── Cold Storage (Hardware)
│   └── Owner/Admin Keys
├── Warm Storage (Safe)
│   ├── Deployer Keys (2/3 multisig)
│   └── Operator Keys (2/3 multisig)
└── Hot Storage (Never for mainnet!)
    └── Development Keys Only
```

## 🚨 Common Vulnerabilities & Prevention {#vulnerabilities}

### 1. Reentrancy

```solidity
// ❌ Vulnerable
function withdraw(uint256 amount) external {
    require(balances[msg.sender] >= amount);
    (bool success, ) = msg.sender.call{value: amount}("");
    require(success);
    balances[msg.sender] -= amount; // State change after call
}

// ✅ Safe - CEI Pattern
function withdraw(uint256 amount) external {
    require(balances[msg.sender] >= amount);
    balances[msg.sender] -= amount; // State change before call
    (bool success, ) = msg.sender.call{value: amount}("");
    require(success);
}

// ✅ Better - ReentrancyGuard
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

function withdraw(uint256 amount) external nonReentrant {
    // ...
}
```

### 2. Integer Overflow (Pre 0.8.0)

```solidity
// ❌ Vulnerable (Solidity < 0.8.0)
uint256 balance = 100;
balance += userInput; // Can overflow

// ✅ Safe (Solidity >= 0.8.0 - automatic checks)
uint256 balance = 100;
balance += userInput; // Reverts on overflow

// ✅ Explicit handling
if (balance > type(uint256).max - userInput) revert Overflow();
balance += userInput;
```

### 3. Access Control

```solidity
// ❌ Vulnerable
mapping(address => bool) admins;

function addAdmin(address admin) external {
    admins[admin] = true; // Anyone can call!
}

// ✅ Safe
import "@openzeppelin/contracts/access/AccessControl.sol";

bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

function addAdmin(address admin) external onlyRole(DEFAULT_ADMIN_ROLE) {
    grantRole(ADMIN_ROLE, admin);
}
```

### 4. Front-Running Protection

```solidity
// ❌ Vulnerable to sandwich attacks
function swap(uint256 amountIn) external {
    uint256 amountOut = getAmountOut(amountIn);
    // No slippage protection!
}

// ✅ Protected
function swap(
    uint256 amountIn,
    uint256 minAmountOut,
    uint256 deadline
) external {
    require(block.timestamp <= deadline, "Expired");
    uint256 amountOut = getAmountOut(amountIn);
    require(amountOut >= minAmountOut, "Slippage");
}
```

## ✅ Security Checklist {#checklist}

### Pre-Deployment

- [ ] All functions have explicit visibility
- [ ] No floating pragmas (`^0.8.0` → `0.8.25`)
- [ ] Custom errors used instead of require strings
- [ ] No delegatecall to untrusted contracts
- [ ] No tx.origin authentication
- [ ] CEI pattern followed everywhere
- [ ] Reentrancy guards on all external calls
- [ ] Input validation on all parameters
- [ ] No unlimited loops
- [ ] Gas limits considered

### Testing Requirements

- [ ] 100% line coverage
- [ ] 100% branch coverage
- [ ] Fuzz tests for all inputs
- [ ] Invariant tests defined
- [ ] Fork tests against mainnet
- [ ] Gas optimization tests
- [ ] Failure case tests

### Audit Preparation

- [ ] Slither run with no high/medium
- [ ] Mythril scan completed
- [ ] Echidna fuzzing passed
- [ ] Code4rena checklist completed
- [ ] Known issues documented
- [ ] Deployment parameters documented

### Deployment Security

- [ ] Deploy from hardware wallet/Safe
- [ ] Verify source code immediately
- [ ] Transfer ownership to multisig
- [ ] Enable monitoring/alerts
- [ ] Document emergency procedures
- [ ] Test on fork first

## 🚨 Emergency Procedures {#emergency}

### 1. Incident Response Plan

```solidity
contract EmergencyPausable {
    bool public paused;
    address public guardian;

    modifier whenNotPaused() {
        require(!paused, "Paused");
        _;
    }

    function emergencyPause() external {
        require(msg.sender == guardian, "Not guardian");
        paused = true;
        emit EmergencyPause(msg.sender);
    }
}
```

### 2. War Room Contacts

```markdown
# Emergency Contacts (store encrypted)

- Security Lead: @handle
- Dev Lead: @handle
- Comms Lead: @handle
- Legal: @handle

# War Room Procedure

1. Pause affected contracts
2. Assess damage/exploit
3. Prepare fix
4. Communicate to users
5. Deploy fix through timelock
6. Post-mortem
```

### 3. Key Rotation Procedure

```bash
#!/bin/bash
# rotate-keys.sh

# 1. Generate new keys (use hardware wallet)
NEW_OWNER=$(cast wallet new)

# 2. Queue ownership transfer
forge script script/TransferOwnership.s.sol \
    --sig "queue(address)" $NEW_OWNER

# 3. Wait timelock period

# 4. Execute transfer
forge script script/TransferOwnership.s.sol \
    --sig "execute(address)" $NEW_OWNER

# 5. Verify transfer
cast call $CONTRACT "owner()(address)"
```

## 🔍 Security Tools

### Static Analysis

```bash
# Slither
pip install slither-analyzer
slither . --exclude naming-convention,external-function,solc-version

# Mythril
docker run -v $(pwd):/tmp mythril/myth analyze /tmp/contracts/MyContract.sol

# Aderyn
cargo install aderyn
aderyn check
```

### Dynamic Analysis

```bash
# Echidna (Fuzzing)
docker run -v $(pwd):/src trailofbits/echidna echidna-test /src/contracts/test/MyContract.t.sol

# Foundry Invariants
forge test --match-test invariant
```

### Formal Verification

```bash
# Certora
certoraRun contracts/MyContract.sol --verify MyContract:specs/MyContract.spec

# Halmos
halmos --contract MyContract --function testProve
```

## 📚 Additional Resources

- [Consensys Smart Contract Best Practices](https://consensys.github.io/smart-contract-best-practices/)
- [OpenZeppelin Security](https://docs.openzeppelin.com/contracts/4.x/security)
- [Trail of Bits Security Guidance](https://github.com/crytic/building-secure-contracts)
- [Sigma Prime Solidity Security](https://blog.sigmaprime.io/solidity-security.html)

Remember: **Security is not a feature, it's a process!**
