// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../../contracts/examples/05-SimpleAMM.sol";
import "../../contracts/examples/01-BasicToken.sol";

/**
 * @title AMMInvariantTest
 * @notice Comprehensive invariant testing for AMM
 * @dev Tests that critical properties always hold true
 * 
 * Invariants tested:
 * 1. Product K should only increase (with fees)
 * 2. LP token supply should match liquidity
 * 3. No tokens can be stolen
 * 4. Price manipulation is bounded
 */
contract AMMInvariantTest is Test {
    SimpleAMM public amm;
    BasicToken public tokenA;
    BasicToken public tokenB;
    
    Handler public handler;
    
    uint256 constant INITIAL_LIQUIDITY = 1000e18;
    
    function setUp() public {
        // Deploy tokens
        tokenA = new BasicToken("Token A", "TKA");
        tokenB = new BasicToken("Token B", "TKB");
        
        // Deploy AMM
        amm = new SimpleAMM(
            address(tokenA),
            address(tokenB),
            "LP Token",
            "LP"
        );
        
        // Deploy handler (constrains fuzz inputs)
        tokenA.mint(address(this), 10000e18);
        tokenB.mint(address(this), 10000e18);
        handler = new Handler(amm, tokenA, tokenB);
        tokenA.transfer(address(handler), 10000e18);
        tokenB.transfer(address(handler), 10000e18);
        
        // Setup initial liquidity
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
        
        amm.addLiquidity(
            INITIAL_LIQUIDITY,
            INITIAL_LIQUIDITY,
            0,
            0,
            address(this),
            block.timestamp + 1
        );
        
        // Set handler as target for invariant testing
        targetContract(address(handler));
        
        // Optional: Limit specific selectors
        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = Handler.addLiquidity.selector;
        selectors[1] = Handler.removeLiquidity.selector;
        selectors[2] = Handler.swap.selector;
        targetSelector(FuzzSelector({
            addr: address(handler),
            selectors: selectors
        }));
    }
    
    /**
     * @notice Invariant: a swap never lowers K
     * @dev K falls when liquidity is removed, so only swaps are checked; fees make K grow
     */
    function invariant_swapNeverLowersK() public view {
        assertFalse(handler.swapLoweredK(), "A swap lowered K");
    }

    /**
     * @notice Invariant: Total token conservation
     * @dev Sum of all balances should equal initial minted amount
     */
    function invariant_tokenConservation() public view {
        uint256 totalA = tokenA.balanceOf(address(amm)) + 
                        tokenA.balanceOf(address(handler)) +
                        tokenA.balanceOf(address(this));
                        
        uint256 totalB = tokenB.balanceOf(address(amm)) + 
                        tokenB.balanceOf(address(handler)) +
                        tokenB.balanceOf(address(this));
        
        assertEq(totalA, tokenA.totalSupply(), "Token A not conserved");
        assertEq(totalB, tokenB.totalSupply(), "Token B not conserved");
    }
    
    /**
     * @notice Invariant: LP supply never exceeds sqrt(K)
     * @dev Starts equal (MINIMUM_LIQUIDITY is minted to 0xdead and counted); fees and rounding
     *      only raise sqrt(K) per LP share, so the supply can never overtake it (1 wei of sqrt rounding)
     */
    function invariant_lpSupplyNeverExceedsSqrtK() public view {
        (uint112 reserve0, uint112 reserve1,) = amm.getReserves();
        uint256 sqrtK = sqrt(uint256(reserve0) * uint256(reserve1));
        assertLe(amm.totalSupply(), sqrtK + 1, "LP supply exceeds sqrt(K)");
    }

    /**
     * @notice Invariant: reserves equal the pool's token balances after every call
     */
    function invariant_reservesMatchBalances() public view {
        (uint112 reserve0, uint112 reserve1,) = amm.getReserves();
        assertEq(uint256(reserve0), amm.token0().balanceOf(address(amm)), "reserve0 out of sync");
        assertEq(uint256(reserve1), amm.token1().balanceOf(address(amm)), "reserve1 out of sync");
    }

    /**
     * @notice Helper: Calculate square root
     */
    function sqrt(uint256 x) internal pure returns (uint256 y) {
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }
}

/**
 * @title Handler
 * @notice Constrains fuzz inputs to valid ranges
 * @dev Prevents impossible scenarios and tracks state
 */
contract Handler is Test {
    SimpleAMM public amm;
    BasicToken public tokenA;
    BasicToken public tokenB;
    
    uint256 public lastK;
    bool public swapLoweredK;
    
    constructor(SimpleAMM _amm, BasicToken _tokenA, BasicToken _tokenB) {
        amm = _amm;
        tokenA = _tokenA;
        tokenB = _tokenB;
        
        tokenA.approve(address(amm), type(uint256).max);
        tokenB.approve(address(amm), type(uint256).max);
    }
    
    /**
     * @notice Fuzz: Add liquidity with constrained inputs
     */
    function addLiquidity(uint256 amountA, uint256 amountB) public {
        // Constrain inputs
        amountA = bound(amountA, 1000, tokenA.balanceOf(address(this)));
        amountB = bound(amountB, 1000, tokenB.balanceOf(address(this)));
        
        // Store K before
        (uint112 r0, uint112 r1,) = amm.getReserves();
        lastK = uint256(r0) * uint256(r1);
        
        // Add liquidity
        amm.addLiquidity(
            amountA,
            amountB,
            0,
            0,
            address(this),
            block.timestamp + 1
        );
    }
    
    /**
     * @notice Fuzz: Remove liquidity with constrained inputs
     */
    function removeLiquidity(uint256 lpAmount) public {
        uint256 lpBalance = amm.balanceOf(address(this));
        if (lpBalance == 0) return;
        
        lpAmount = bound(lpAmount, 1, lpBalance);
        
        // Store K before
        (uint112 r0, uint112 r1,) = amm.getReserves();
        lastK = uint256(r0) * uint256(r1);
        
        // Remove liquidity
        amm.removeLiquidity(
            lpAmount,
            0,
            0,
            address(this),
            block.timestamp + 1
        );
    }
    
    /**
     * @notice Fuzz: Perform swaps with constrained inputs
     */
    function swap(bool zeroForOne, uint256 amountIn) public {
        if (zeroForOne) {
            amountIn = bound(amountIn, 100, tokenA.balanceOf(address(this)));
            
            // Store K before
            (uint112 r0, uint112 r1,) = amm.getReserves();
            lastK = uint256(r0) * uint256(r1);
            
            // Calculate expected output
            uint256 amountOut = amm.getAmountOut(amountIn, r0, r1);
            
            // Transfer tokens and perform swap
            tokenA.transfer(address(amm), amountIn);
            amm.swap(0, amountOut, address(this), "");
            _recordSwapK();
        } else {
            amountIn = bound(amountIn, 100, tokenB.balanceOf(address(this)));
            
            // Store K before
            (uint112 r0, uint112 r1,) = amm.getReserves();
            lastK = uint256(r0) * uint256(r1);
            
            // Calculate expected output
            uint256 amountOut = amm.getAmountOut(amountIn, r1, r0);
            
            // Transfer tokens and perform swap
            tokenB.transfer(address(amm), amountIn);
            amm.swap(amountOut, 0, address(this), "");
            _recordSwapK();
        }
    }

    function _recordSwapK() internal {
        (uint112 r0, uint112 r1,) = amm.getReserves();
        if (uint256(r0) * uint256(r1) < lastK) swapLoweredK = true;
    }
}

/**
 * Foundry Invariant Testing Guide:
 * 
 * 1. Run with: forge test --match-test invariant -vvv
 * 2. Configure runs: forge test --match-test invariant --fuzz-runs 10000
 * 3. Find failures: forge test --match-test invariant --fuzz-seed 0x123
 * 
 * Best Practices:
 * - Use handlers to constrain inputs
 * - Test one invariant per function
 * - Make invariants as strict as possible
 * - Use bounded inputs to avoid reverts
 * - Track state between calls
 * 
 * Common Invariants:
 * - Token conservation
 * - Monotonic values (only increase/decrease)
 * - Bounds (prices, ratios)
 * - Relationships (K = X * Y)
 * - Access control preservation
 */