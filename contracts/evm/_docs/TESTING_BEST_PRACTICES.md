# 🧪 Smart Contract Testing Best Practices

## Table of Contents

1. [Testing Philosophy](#philosophy)
2. [Unit Testing](#unit-testing)
3. [Integration Testing](#integration-testing)
4. [Fuzz Testing](#fuzz-testing)
5. [Invariant Testing](#invariant-testing)
6. [Fork Testing](#fork-testing)
7. [Gas Optimization Testing](#gas-testing)
8. [Security Testing](#security-testing)
9. [Coverage Requirements](#coverage)
10. [CI/CD Integration](#cicd)

## 🎯 Testing Philosophy {#philosophy}

### The Testing Pyramid

```
         /\
        /  \  E2E Tests (5%)
       /    \
      /------\ Integration Tests (15%)
     /        \
    /----------\ Fuzz & Invariant Tests (30%)
   /            \
  /--------------\ Unit Tests (50%)
```

### Core Principles

1. **Test behavior, not implementation**
2. **Every bug becomes a test**
3. **Test the unhappy path more than happy path**
4. **Automate everything**
5. **Fast feedback loops**

## 🔬 Unit Testing {#unit-testing}

### Basic Structure

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Test.sol";
import "../src/MyContract.sol";

contract MyContractTest is Test {
    MyContract public myContract;

    // Test users
    address public owner = makeAddr("owner");
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");

    // Events to test
    event Transfer(address indexed from, address indexed to, uint256 value);

    function setUp() public {
        vm.prank(owner);
        myContract = new MyContract();

        // Fund test accounts
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    function test_InitialState() public {
        assertEq(myContract.owner(), owner);
        assertEq(myContract.totalSupply(), 0);
    }

    function testFail_UnauthorizedAccess() public {
        vm.prank(alice);
        myContract.onlyOwnerFunction(); // Should revert
    }
}
```

### Testing Patterns

#### 1. Expect Revert with Custom Errors

```solidity
function test_RevertWithCustomError() public {
    vm.prank(alice);
    vm.expectRevert(MyContract.Unauthorized.selector);
    myContract.restrictedFunction();
}

function test_RevertWithMessage() public {
    vm.expectRevert("Insufficient balance");
    myContract.withdraw(1000 ether);
}
```

#### 2. Event Testing

```solidity
function test_EmitTransferEvent() public {
    vm.expectEmit(true, true, false, true);
    emit Transfer(alice, bob, 100);

    vm.prank(alice);
    myContract.transfer(bob, 100);
}

// Test multiple events
function test_MultipleEvents() public {
    vm.expectEmit(true, true, false, true);
    emit Transfer(alice, bob, 100);

    vm.expectEmit(true, false, false, true);
    emit Approval(alice, bob, 100);

    vm.prank(alice);
    myContract.transferAndApprove(bob, 100);
}
```

#### 3. Time Manipulation

```solidity
function test_TimeLock() public {
    myContract.startTimelock();

    // Fast forward 1 day
    vm.warp(block.timestamp + 1 days);

    assertTrue(myContract.canExecute());
}

function test_BlockManipulation() public {
    uint256 startBlock = block.number;

    // Mine 100 blocks
    vm.roll(block.number + 100);

    assertEq(block.number, startBlock + 100);
}
```

## 🔗 Integration Testing {#integration-testing}

### Multi-Contract Interactions

```solidity
contract IntegrationTest is Test {
    TokenA public tokenA;
    TokenB public tokenB;
    DEX public dex;

    function setUp() public {
        tokenA = new TokenA();
        tokenB = new TokenB();
        dex = new DEX(address(tokenA), address(tokenB));

        // Setup liquidity
        tokenA.mint(address(this), 1000e18);
        tokenB.mint(address(this), 1000e18);

        tokenA.approve(address(dex), type(uint256).max);
        tokenB.approve(address(dex), type(uint256).max);

        dex.addLiquidity(100e18, 100e18);
    }

    function test_SwapIntegration() public {
        uint256 amountIn = 10e18;
        uint256 expectedOut = dex.getAmountOut(amountIn);

        uint256 balanceBefore = tokenB.balanceOf(alice);

        vm.prank(alice);
        dex.swap(address(tokenA), address(tokenB), amountIn);

        assertEq(
            tokenB.balanceOf(alice),
            balanceBefore + expectedOut
        );
    }
}
```

## 🎲 Fuzz Testing {#fuzz-testing}

### Basic Fuzz Test

```solidity
function testFuzz_Transfer(address to, uint256 amount) public {
    // Assume valid inputs
    vm.assume(to != address(0));
    vm.assume(to != address(myContract));

    // Bound amount to reasonable range
    amount = bound(amount, 0, myContract.balanceOf(alice));

    uint256 aliceBalanceBefore = myContract.balanceOf(alice);
    uint256 toBalanceBefore = myContract.balanceOf(to);

    vm.prank(alice);
    myContract.transfer(to, amount);

    assertEq(myContract.balanceOf(alice), aliceBalanceBefore - amount);
    assertEq(myContract.balanceOf(to), toBalanceBefore + amount);
}
```

### Advanced Fuzz Testing

```solidity
function testFuzz_ComplexScenario(
    uint256 seed,
    uint256 numOperations
) public {
    numOperations = bound(numOperations, 1, 100);

    for (uint256 i = 0; i < numOperations; i++) {
        uint256 operation = uint256(keccak256(abi.encode(seed, i))) % 4;

        if (operation == 0) {
            _fuzzDeposit(seed, i);
        } else if (operation == 1) {
            _fuzzWithdraw(seed, i);
        } else if (operation == 2) {
            _fuzzTransfer(seed, i);
        } else {
            _fuzzSwap(seed, i);
        }
    }

    // Verify invariants still hold
    assertEq(myContract.totalSupply(), _calculateExpectedSupply());
}
```

## 🔒 Invariant Testing {#invariant-testing}

### Setting Up Invariants

```solidity
contract InvariantTest is Test {
    MyProtocol public protocol;
    Handler public handler;

    function setUp() public {
        protocol = new MyProtocol();
        handler = new Handler(protocol);

        // Target the handler for invariant testing
        targetContract(address(handler));

        // Optional: Limit functions to test
        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = Handler.deposit.selector;
        selectors[1] = Handler.withdraw.selector;
        selectors[2] = Handler.swap.selector;

        targetSelector(FuzzSelector({
            addr: address(handler),
            selectors: selectors
        }));
    }

    function invariant_TotalSupplyMatchesBalances() public {
        uint256 totalUserBalances = handler.ghost_totalUserBalances();
        assertEq(protocol.totalSupply(), totalUserBalances);
    }

    function invariant_ProtocolSolvency() public {
        uint256 protocolBalance = address(protocol).balance;
        uint256 totalOwed = handler.ghost_totalOwed();
        assertGe(protocolBalance, totalOwed);
    }
}
```

### Handler Pattern for Invariants

```solidity
contract Handler is Test {
    MyProtocol public protocol;

    // Ghost variables track state
    uint256 public ghost_totalUserBalances;
    uint256 public ghost_totalOwed;

    mapping(address => uint256) public ghost_userBalances;

    constructor(MyProtocol _protocol) {
        protocol = _protocol;
    }

    function deposit(uint256 amount) public {
        amount = bound(amount, 0, 10 ether);

        address user = msg.sender;
        vm.deal(user, amount);

        vm.prank(user);
        protocol.deposit{value: amount}();

        // Update ghost variables
        ghost_userBalances[user] += amount;
        ghost_totalUserBalances += amount;
        ghost_totalOwed += amount;
    }

    function withdraw(uint256 userSeed, uint256 amount) public {
        address user = _getUser(userSeed);
        uint256 maxWithdraw = ghost_userBalances[user];

        if (maxWithdraw == 0) return;

        amount = bound(amount, 0, maxWithdraw);

        vm.prank(user);
        protocol.withdraw(amount);

        // Update ghost variables
        ghost_userBalances[user] -= amount;
        ghost_totalUserBalances -= amount;
        ghost_totalOwed -= amount;
    }
}
```

## 🍴 Fork Testing {#fork-testing}

### Mainnet Fork Setup

```solidity
contract ForkTest is Test {
    uint256 mainnetFork;

    string MAINNET_RPC_URL = vm.envString("MAINNET_RPC_URL");

    function setUp() public {
        mainnetFork = vm.createFork(MAINNET_RPC_URL);
        vm.selectFork(mainnetFork);

        // Optional: Pin to specific block
        vm.rollFork(17_000_000);
    }

    function test_InteractWithUniswap() public {
        address WETH = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;
        address USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
        address UNISWAP_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;

        // Test against real Uniswap
        deal(WETH, alice, 10 ether);

        vm.startPrank(alice);
        IERC20(WETH).approve(UNISWAP_ROUTER, 10 ether);

        // Perform swap
        IUniswapV2Router(UNISWAP_ROUTER).swapExactTokensForTokens(
            1 ether,
            0,
            _getPath(WETH, USDC),
            alice,
            block.timestamp
        );
        vm.stopPrank();

        assertGt(IERC20(USDC).balanceOf(alice), 0);
    }
}
```

### Multi-Fork Testing

```solidity
function test_CrossChainScenario() public {
    uint256 ethereumFork = vm.createFork(ETHEREUM_RPC_URL);
    uint256 polygonFork = vm.createFork(POLYGON_RPC_URL);

    // Test on Ethereum
    vm.selectFork(ethereumFork);
    // ... Ethereum specific tests

    // Test on Polygon
    vm.selectFork(polygonFork);
    // ... Polygon specific tests
}
```

## ⛽ Gas Optimization Testing {#gas-testing}

### Gas Snapshots

```solidity
function test_GasOptimization() public {
    // Take snapshot before optimization
    uint256 gasBefore = gasleft();
    myContract.unoptimizedFunction();
    uint256 gasUsedBefore = gasBefore - gasleft();

    // Take snapshot after optimization
    uint256 gasAfter = gasleft();
    myContract.optimizedFunction();
    uint256 gasUsedAfter = gasAfter - gasleft();

    // Assert optimization worked
    assertLt(gasUsedAfter, gasUsedBefore);

    // Log the improvement
    console.log("Gas saved:", gasUsedBefore - gasUsedAfter);
}
```

### Gas Reports

```bash
# Generate gas report
forge test --gas-report

# Generate detailed gas snapshot
forge snapshot

# Compare gas changes
forge snapshot --diff
```

## 🛡️ Security Testing {#security-testing}

### Reentrancy Testing

```solidity
contract ReentrancyAttacker {
    MyContract target;
    uint256 attackCount;

    constructor(MyContract _target) {
        target = _target;
    }

    receive() external payable {
        if (attackCount < 3) {
            attackCount++;
            target.withdraw();
        }
    }
}

function test_ReentrancyProtection() public {
    ReentrancyAttacker attacker = new ReentrancyAttacker(myContract);

    // Fund the contract
    deal(address(myContract), 10 ether);

    // Attempt reentrancy attack
    vm.expectRevert("ReentrancyGuard: reentrant call");
    attacker.attack();
}
```

### Access Control Testing

```solidity
function test_AccessControlMatrix() public {
    address[3] memory users = [alice, bob, charlie];
    bytes4[3] memory restrictedFunctions = [
        myContract.pause.selector,
        myContract.unpause.selector,
        myContract.setFee.selector
    ];

    for (uint i = 0; i < users.length; i++) {
        for (uint j = 0; j < restrictedFunctions.length; j++) {
            vm.prank(users[i]);

            (bool success,) = address(myContract).call(
                abi.encodeWithSelector(restrictedFunctions[j])
            );

            if (users[i] == owner) {
                assertTrue(success, "Owner should have access");
            } else {
                assertFalse(success, "Non-owner should not have access");
            }
        }
    }
}
```

## 📊 Coverage Requirements {#coverage}

### Minimum Standards

- **Line Coverage**: 95%+
- **Branch Coverage**: 90%+
- **Function Coverage**: 100%
- **Statement Coverage**: 95%+

### Coverage Commands

```bash
# Generate coverage report
forge coverage

# Detailed coverage report
forge coverage --report lcov

# Generate HTML report
genhtml lcov.info -o coverage
```

### Coverage Example

```solidity
// Ensure all branches are tested
function test_AllBranches() public {
    // Test if condition true
    myContract.setValue(150);
    assertEq(myContract.getState(), State.HIGH);

    // Test if condition false
    myContract.setValue(50);
    assertEq(myContract.getState(), State.LOW);

    // Test else branch
    myContract.setValue(100);
    assertEq(myContract.getState(), State.MEDIUM);
}
```

## 🚀 CI/CD Integration {#cicd}

### GitHub Actions Workflow

```yaml
name: Smart Contract Tests

on:
  push:
    branches: [main, develop]
  pull_request:

env:
  FOUNDRY_PROFILE: ci

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
        with:
          submodules: recursive

      - name: Install Foundry
        uses: foundry-rs/foundry-toolchain@v1

      - name: Run tests
        run: forge test -vvv

      - name: Run fuzzing
        run: forge test --match-test testFuzz -vvv

      - name: Run invariants
        run: forge test --match-test invariant -vvv

      - name: Check coverage
        run: |
          forge coverage --report summary
          coverage=$(forge coverage --report summary | grep -E "Total" | awk '{print $10}' | sed 's/%//')
          if [ "$coverage" -lt 95 ]; then
            echo "Coverage is below 95%"
            exit 1
          fi

      - name: Run Slither
        uses: crytic/slither-action@v0.3.0
        with:
          fail-on: medium
```

### Pre-commit Hooks

```bash
#!/bin/bash
# .git/hooks/pre-commit

# Run tests
forge test

# Check coverage
coverage=$(forge coverage --report summary | grep -E "Total" | awk '{print $10}' | sed 's/%//')
if [ "$coverage" -lt 95 ]; then
    echo "❌ Coverage is below 95%"
    exit 1
fi

# Run static analysis
slither . --filter-paths "node_modules|lib" --fail-on medium

echo "✅ All checks passed!"
```

## 📚 Testing Resources

### Tools

- [Foundry Book](https://book.getfoundry.sh/)
- [Echidna Fuzzer](https://github.com/crytic/echidna)
- [Slither Static Analyzer](https://github.com/crytic/slither)
- [Halmos Symbolic Execution](https://github.com/a16z/halmos)

### Best Practices

- [Trail of Bits Testing Guide](https://blog.trailofbits.com/2023/08/14/can-you-pass-the-rekt-test/)
- [Nascent Testing Guide](https://github.com/nascentxyz/simple-security-toolkit)
- [Code4rena Reports](https://code4rena.com/reports)

Remember: **If it's not tested, it's broken!**
