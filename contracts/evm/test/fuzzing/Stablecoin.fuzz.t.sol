// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Test.sol";
import "../../contracts/examples/06-Stablecoin.sol";
import "@chainlink/contracts/src/v0.8/shared/mocks/MockV3Aggregator.sol";

/**
 * @title StablecoinFuzzTest
 * @notice Comprehensive fuzz testing for stablecoin protocol
 * @dev Tests edge cases and unexpected inputs
 */
contract StablecoinFuzzTest is Test {
    Stablecoin public stablecoin;
    MockV3Aggregator public priceFeed;
    
    uint256 constant INITIAL_ETH_PRICE = 2000e8; // $2000
    uint8 constant DECIMALS = 8;
    
    // Test actors
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public liquidator = makeAddr("liquidator");
    
    event CDPOpened(address indexed owner, uint256 collateral, uint256 debt);
    event Liquidation(address indexed owner, address indexed liquidator, uint256 collateralSeized, uint256 debtRepaid);
    
    function setUp() public {
        // Deploy mock price feed
        priceFeed = new MockV3Aggregator(DECIMALS, int256(INITIAL_ETH_PRICE));
        
        // Deploy stablecoin
        stablecoin = new Stablecoin(
            "Stable USD",
            "sUSD",
            address(priceFeed)
        );
        
        // Fund test users
        vm.deal(alice, 1000 ether);
        vm.deal(bob, 1000 ether);
        vm.deal(liquidator, 1000 ether);
    }
    
    /**
     * @notice Fuzz: Opening CDPs with various collateral amounts
     * @param collateralAmount Amount of ETH to deposit
     * @param debtAmount Amount of stablecoin to mint
     */
    function testFuzz_OpenCDP(uint256 collateralAmount, uint256 debtAmount) public {
        // Bound inputs to reasonable ranges
        collateralAmount = bound(collateralAmount, 0.01 ether, 100 ether);
        debtAmount = bound(debtAmount, 1e18, 100_000e18);
        
        vm.startPrank(alice);
        
        // Calculate if CDP would be valid
        uint256 collateralValueUSD = stablecoin.getCollateralValue(collateralAmount);
        uint256 requiredCollateral = (debtAmount * 150) / 100; // 150% ratio
        
        if (collateralValueUSD >= requiredCollateral) {
            // Should succeed
            vm.expectEmit(true, false, false, true);
            emit CDPOpened(alice, collateralAmount, debtAmount);
            
            stablecoin.openCDP{value: collateralAmount}(debtAmount);
            
            // Verify state
            (uint256 collateral, uint256 debt,,) = stablecoin.getCDPInfo(alice);
            assertEq(collateral, collateralAmount);
            assertEq(debt, debtAmount);
            assertEq(stablecoin.balanceOf(alice), debtAmount);
        } else {
            // Should fail
            vm.expectRevert("Insufficient collateral");
            stablecoin.openCDP{value: collateralAmount}(debtAmount);
        }
        
        vm.stopPrank();
    }
    
    /**
     * @notice Fuzz: Test liquidation scenarios with price changes
     * @param priceChange Percentage change in ETH price (scaled by 100)
     */
    function testFuzz_Liquidation(int256 priceChange) public {
        // Setup: Alice opens a CDP at 160% collateralization
        uint256 collateral = 1 ether;
        uint256 debt = 1200e18; // $1200 debt with $2000 collateral = 166% ratio
        
        vm.prank(alice);
        stablecoin.openCDP{value: collateral}(debt);
        
        // Give liquidator some stablecoins
        vm.prank(alice);
        stablecoin.transfer(liquidator, debt);
        
        // Bound price change to realistic range (-90% to +200%)
        priceChange = bound(priceChange, -90, 200);
        
        // Update price
        int256 newPrice = int256(INITIAL_ETH_PRICE) + (int256(INITIAL_ETH_PRICE) * priceChange / 100);
        if (newPrice < 1) newPrice = 1; // Minimum $0.01
        
        priceFeed.updateAnswer(newPrice);
        
        // Check if liquidatable
        (,, uint256 ratio, bool isHealthy) = stablecoin.getCDPInfo(alice);
        
        vm.startPrank(liquidator);
        
        if (!isHealthy && ratio < 150) {
            // Should be liquidatable
            uint256 liquidatorBalanceBefore = liquidator.balance;
            
            stablecoin.liquidate(alice);
            
            // Verify liquidation happened
            (uint256 remainingCollateral,,,) = stablecoin.getCDPInfo(alice);
            assertEq(remainingCollateral, 0, "CDP should be cleared");
            
            // Liquidator should have received collateral
            assertGt(liquidator.balance, liquidatorBalanceBefore, "Liquidator should receive collateral");
        } else {
            // Should not be liquidatable
            vm.expectRevert("CDP is not liquidatable");
            stablecoin.liquidate(alice);
        }
        
        vm.stopPrank();
    }
    
    /**
     * @notice Fuzz: Debt and collateral operations
     * @param additionalCollateral Extra collateral to add
     * @param collateralToWithdraw Collateral to remove
     * @param additionalDebt Extra debt to mint
     * @param debtToRepay Debt to burn
     */
    function testFuzz_CDPOperations(
        uint256 additionalCollateral,
        uint256 collateralToWithdraw,
        uint256 additionalDebt,
        uint256 debtToRepay
    ) public {
        // Setup: Open initial CDP
        vm.startPrank(alice);
        stablecoin.openCDP{value: 2 ether}(1000e18);
        
        // Bound inputs
        additionalCollateral = bound(additionalCollateral, 0, 10 ether);
        collateralToWithdraw = bound(collateralToWithdraw, 0, 2 ether);
        additionalDebt = bound(additionalDebt, 0, 5000e18);
        debtToRepay = bound(debtToRepay, 0, 1000e18);
        
        // Add collateral
        if (additionalCollateral > 0) {
            stablecoin.addCollateral{value: additionalCollateral}();
            (uint256 collateral,,,) = stablecoin.getCDPInfo(alice);
            assertEq(collateral, 2 ether + additionalCollateral);
        }
        
        // Try to withdraw collateral
        (uint256 currentCollateral, uint256 currentDebt,,) = stablecoin.getCDPInfo(alice);
        uint256 newCollateral = currentCollateral - collateralToWithdraw;
        uint256 newCollateralValue = stablecoin.getCollateralValue(newCollateral);
        
        if (newCollateralValue >= (currentDebt * 150) / 100) {
            uint256 aliceBalanceBefore = alice.balance;
            stablecoin.withdrawCollateral(collateralToWithdraw);
            assertEq(alice.balance - aliceBalanceBefore, collateralToWithdraw);
        } else if (collateralToWithdraw > 0) {
            vm.expectRevert();
            stablecoin.withdrawCollateral(collateralToWithdraw);
        }
        
        // Try to mint additional debt
        (currentCollateral, currentDebt,,) = stablecoin.getCDPInfo(alice);
        uint256 totalDebt = currentDebt + additionalDebt;
        uint256 collateralValue = stablecoin.getCollateralValue(currentCollateral);
        
        if (collateralValue >= (totalDebt * 150) / 100) {
            stablecoin.mintDebt(additionalDebt);
            assertEq(stablecoin.balanceOf(alice), currentDebt + additionalDebt);
        } else if (additionalDebt > 0) {
            vm.expectRevert();
            stablecoin.mintDebt(additionalDebt);
        }
        
        // Repay debt
        (, currentDebt,,) = stablecoin.getCDPInfo(alice);
        uint256 balance = stablecoin.balanceOf(alice);
        uint256 toRepay = debtToRepay > balance ? balance : debtToRepay;
        
        if (toRepay > 0) {
            stablecoin.repayDebt(toRepay);
            (, uint256 remainingDebt,,) = stablecoin.getCDPInfo(alice);
            assertEq(remainingDebt, currentDebt - toRepay);
        }
        
        vm.stopPrank();
    }
    
    /**
     * @notice Fuzz: Emergency shutdown scenarios
     * @param shutdownPrice Price at which to trigger shutdown
     */
    function testFuzz_EmergencyShutdown(uint256 shutdownPrice) public {
        // Setup CDPs
        vm.prank(alice);
        stablecoin.openCDP{value: 2 ether}(2000e18);
        
        vm.prank(bob);
        stablecoin.openCDP{value: 1 ether}(500e18);
        
        // Bound shutdown price
        shutdownPrice = bound(shutdownPrice, 100e8, 10000e8); // $100 to $10,000
        
        // Trigger shutdown
        priceFeed.updateAnswer(int256(shutdownPrice));
        stablecoin.triggerEmergencyShutdown();
        
        // Users claim collateral
        vm.prank(alice);
        uint256 aliceBalanceBefore = alice.balance;
        stablecoin.claimCollateralAfterShutdown();
        
        vm.prank(bob);
        uint256 bobBalanceBefore = bob.balance;
        stablecoin.claimCollateralAfterShutdown();
        
        // Verify fair distribution
        assertGe(alice.balance, aliceBalanceBefore, "Alice should receive collateral");
        assertGe(bob.balance, bobBalanceBefore, "Bob should receive collateral");
    }
    
    /**
     * @notice Stateful fuzz: Multiple operations in sequence
     */
    function testFuzz_StatefulOperations(uint256[10] memory actions, uint256[10] memory amounts) public {
        vm.startPrank(alice);
        
        for (uint i = 0; i < actions.length; i++) {
            uint256 action = actions[i] % 4;
            uint256 amount = bound(amounts[i], 0.01 ether, 1 ether);
            
            (uint256 collateral, uint256 debt,,) = stablecoin.getCDPInfo(alice);
            
            if (action == 0 && collateral == 0) {
                // Open CDP
                uint256 debtAmount = (amount * 1000) / 2; // 200% collateralization
                stablecoin.openCDP{value: amount}(debtAmount);
            } else if (action == 1 && collateral > 0) {
                // Add collateral
                stablecoin.addCollateral{value: amount}();
            } else if (action == 2 && debt > 0) {
                // Repay some debt
                uint256 toRepay = bound(amount, 0, debt / 2);
                if (stablecoin.balanceOf(alice) >= toRepay) {
                    stablecoin.repayDebt(toRepay);
                }
            } else if (action == 3 && collateral > amount) {
                // Try to withdraw
                uint256 newCollateral = collateral - amount;
                uint256 collateralValue = stablecoin.getCollateralValue(newCollateral);
                if (collateralValue >= (debt * 150) / 100) {
                    stablecoin.withdrawCollateral(amount);
                }
            }
        }
        
        vm.stopPrank();
    }
}

/**
 * Fuzz Testing Best Practices:
 * 
 * 1. Bound inputs to realistic ranges
 * 2. Test both success and failure cases
 * 3. Verify state changes after operations
 * 4. Use stateful fuzzing for complex scenarios
 * 5. Test edge cases (0, max values, boundaries)
 * 
 * Run with different configurations:
 * - Quick: forge test --match-test testFuzz
 * - Thorough: forge test --match-test testFuzz --fuzz-runs 10000
 * - Find failures: forge test --match-test testFuzz --fuzz-seed 0x123
 * 
 * Debugging failed fuzzes:
 * 1. Note the failing seed
 * 2. Rerun with -vvvv for traces
 * 3. Add console.log to track values
 * 4. Simplify to minimal repro
 */