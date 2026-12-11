// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title SimpleAMM
 * @dev Lesson 5: Automated Market Maker using constant product formula (x*y=k)
 * 
 * Learning objectives:
 * - AMM mathematics and pricing
 * - Liquidity provision mechanics
 * - LP token minting/burning
 * - Slippage and price impact
 * - Flash swap implementation
 */
contract SimpleAMM is ERC20, ReentrancyGuard, Ownable {
    // Token pair
    IERC20 public immutable token0;
    IERC20 public immutable token1;
    
    // Reserves
    uint112 private reserve0;
    uint112 private reserve1;
    uint32 private blockTimestampLast;
    
    // Fee configuration (0.3% like Uniswap V2)
    uint256 public constant FEE_NUMERATOR = 997;
    uint256 public constant FEE_DENOMINATOR = 1000;
    
    // Minimum liquidity locked forever (prevents division by zero)
    uint256 public constant MINIMUM_LIQUIDITY = 10**3;
    
    // Price accumulator for TWAP (Time-Weighted Average Price)
    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;
    
    // Events
    event Mint(address indexed sender, uint256 amount0, uint256 amount1);
    event Burn(address indexed sender, uint256 amount0, uint256 amount1, address indexed to);
    event Swap(
        address indexed sender,
        uint256 amount0In,
        uint256 amount1In,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );
    event Sync(uint112 reserve0, uint112 reserve1);
    
    // Modifiers
    modifier ensure(uint256 deadline) {
        require(deadline >= block.timestamp, "EXPIRED");
        _;
    }
    
    constructor(
        address _token0,
        address _token1,
        string memory lpTokenName,
        string memory lpTokenSymbol
    ) ERC20(lpTokenName, lpTokenSymbol) Ownable(msg.sender) {
        require(_token0 != _token1, "IDENTICAL_ADDRESSES");
        token0 = IERC20(_token0);
        token1 = IERC20(_token1);
    }
    
    // ========== View Functions ==========
    
    /**
     * @dev Get reserves
     */
    function getReserves() public view returns (
        uint112 _reserve0,
        uint112 _reserve1,
        uint32 _blockTimestampLast
    ) {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }
    
    /**
     * @dev Quote output amount given input
     * Uses x*y=k formula
     */
    function getAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut
    ) public pure returns (uint256 amountOut) {
        require(amountIn > 0, "INSUFFICIENT_INPUT_AMOUNT");
        require(reserveIn > 0 && reserveOut > 0, "INSUFFICIENT_LIQUIDITY");
        
        uint256 amountInWithFee = amountIn * FEE_NUMERATOR;
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = (reserveIn * FEE_DENOMINATOR) + amountInWithFee;
        amountOut = numerator / denominator;
    }
    
    /**
     * @dev Calculate required input for desired output
     */
    function getAmountIn(
        uint256 amountOut,
        uint256 reserveIn,
        uint256 reserveOut
    ) public pure returns (uint256 amountIn) {
        require(amountOut > 0, "INSUFFICIENT_OUTPUT_AMOUNT");
        require(reserveIn > 0 && reserveOut > 0, "INSUFFICIENT_LIQUIDITY");
        
        uint256 numerator = reserveIn * amountOut * FEE_DENOMINATOR;
        uint256 denominator = (reserveOut - amountOut) * FEE_NUMERATOR;
        amountIn = (numerator / denominator) + 1;
    }
    
    // ========== Liquidity Functions ==========
    
    /**
     * @dev Add liquidity to pool
     * First liquidity provider sets the price ratio
     */
    function addLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min,
        address to,
        uint256 deadline
    ) external nonReentrant ensure(deadline) returns (
        uint256 amount0,
        uint256 amount1,
        uint256 liquidity
    ) {
        (amount0, amount1) = _calculateOptimalAmounts(
            amount0Desired,
            amount1Desired,
            amount0Min,
            amount1Min
        );
        
        // Transfer tokens to pool
        token0.transferFrom(msg.sender, address(this), amount0);
        token1.transferFrom(msg.sender, address(this), amount1);
        
        liquidity = _mintLiquidity(to);
        
        emit Mint(to, amount0, amount1);
    }
    
    /**
     * @dev Remove liquidity from pool
     */
    function removeLiquidity(
        uint256 liquidity,
        uint256 amount0Min,
        uint256 amount1Min,
        address to,
        uint256 deadline
    ) external nonReentrant ensure(deadline) returns (
        uint256 amount0,
        uint256 amount1
    ) {
        // Transfer LP tokens to pool
        transfer(address(this), liquidity);
        
        (amount0, amount1) = _burnLiquidity(to);
        
        require(amount0 >= amount0Min, "INSUFFICIENT_A_AMOUNT");
        require(amount1 >= amount1Min, "INSUFFICIENT_B_AMOUNT");
        
        emit Burn(msg.sender, amount0, amount1, to);
    }
    
    /**
     * @dev Calculate optimal token amounts for liquidity
     */
    function _calculateOptimalAmounts(
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min
    ) internal view returns (uint256 amount0, uint256 amount1) {
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        
        if (_reserve0 == 0 && _reserve1 == 0) {
            // First liquidity provider sets ratio
            (amount0, amount1) = (amount0Desired, amount1Desired);
        } else {
            // Subsequent providers must match ratio
            uint256 amount1Optimal = (amount0Desired * _reserve1) / _reserve0;
            if (amount1Optimal <= amount1Desired) {
                require(amount1Optimal >= amount1Min, "INSUFFICIENT_B_AMOUNT");
                (amount0, amount1) = (amount0Desired, amount1Optimal);
            } else {
                uint256 amount0Optimal = (amount1Desired * _reserve0) / _reserve1;
                assert(amount0Optimal <= amount0Desired);
                require(amount0Optimal >= amount0Min, "INSUFFICIENT_A_AMOUNT");
                (amount0, amount1) = (amount0Optimal, amount1Desired);
            }
        }
    }
    
    /**
     * @dev Mint LP tokens
     */
    function _mintLiquidity(address to) internal returns (uint256 liquidity) {
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        uint256 balance0 = token0.balanceOf(address(this));
        uint256 balance1 = token1.balanceOf(address(this));
        uint256 amount0 = balance0 - _reserve0;
        uint256 amount1 = balance1 - _reserve1;
        
        uint256 _totalSupply = totalSupply();
        if (_totalSupply == 0) {
            // First mint
            liquidity = _sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY;
            _mint(address(0xdead), MINIMUM_LIQUIDITY); // Lock minimum
        } else {
            // Subsequent mints
            liquidity = _min(
                (amount0 * _totalSupply) / _reserve0,
                (amount1 * _totalSupply) / _reserve1
            );
        }
        
        require(liquidity > 0, "INSUFFICIENT_LIQUIDITY_MINTED");
        _mint(to, liquidity);
        
        _update(balance0, balance1, _reserve0, _reserve1);
    }
    
    /**
     * @dev Burn LP tokens and return underlying
     */
    function _burnLiquidity(address to) internal returns (
        uint256 amount0,
        uint256 amount1
    ) {
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        uint256 balance0 = token0.balanceOf(address(this));
        uint256 balance1 = token1.balanceOf(address(this));
        uint256 liquidity = balanceOf(address(this));
        
        uint256 _totalSupply = totalSupply();
        amount0 = (liquidity * balance0) / _totalSupply;
        amount1 = (liquidity * balance1) / _totalSupply;
        
        require(amount0 > 0 && amount1 > 0, "INSUFFICIENT_LIQUIDITY_BURNED");
        
        _burn(address(this), liquidity);
        token0.transfer(to, amount0);
        token1.transfer(to, amount1);
        
        balance0 = token0.balanceOf(address(this));
        balance1 = token1.balanceOf(address(this));
        
        _update(balance0, balance1, _reserve0, _reserve1);
    }
    
    // ========== Swap Functions ==========
    
    /**
     * @dev Swap tokens
     */
    function swap(
        uint256 amount0Out,
        uint256 amount1Out,
        address to,
        bytes memory data
    ) public nonReentrant {
        require(amount0Out > 0 || amount1Out > 0, "INSUFFICIENT_OUTPUT_AMOUNT");
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        require(amount0Out < _reserve0 && amount1Out < _reserve1, "INSUFFICIENT_LIQUIDITY");
        
        // Optimistically transfer tokens
        if (amount0Out > 0) token0.transfer(to, amount0Out);
        if (amount1Out > 0) token1.transfer(to, amount1Out);
        
        // Callback for flash swaps
        if (data.length > 0) {
            // Caller must implement IFlashSwapCallee
            (bool success,) = to.call(
                abi.encodeWithSignature(
                    "onFlashSwap(address,uint256,uint256,bytes)",
                    msg.sender,
                    amount0Out,
                    amount1Out,
                    data
                )
            );
            require(success, "FLASH_SWAP_FAILED");
        }
        
        // Get balances after swap
        uint256 balance0 = token0.balanceOf(address(this));
        uint256 balance1 = token1.balanceOf(address(this));
        
        // Calculate amounts in
        uint256 amount0In = balance0 > _reserve0 - amount0Out ? 
            balance0 - (_reserve0 - amount0Out) : 0;
        uint256 amount1In = balance1 > _reserve1 - amount1Out ? 
            balance1 - (_reserve1 - amount1Out) : 0;
        require(amount0In > 0 || amount1In > 0, "INSUFFICIENT_INPUT_AMOUNT");
        
        // Verify K invariant (with fees)
        {
            uint256 balance0Adjusted =
                (balance0 * FEE_DENOMINATOR) - (amount0In * (FEE_DENOMINATOR - FEE_NUMERATOR));
            uint256 balance1Adjusted =
                (balance1 * FEE_DENOMINATOR) - (amount1In * (FEE_DENOMINATOR - FEE_NUMERATOR));
            require(
                balance0Adjusted * balance1Adjusted >=
                    uint256(_reserve0) * uint256(_reserve1) * (FEE_DENOMINATOR ** 2),
                "K_INVARIANT_VIOLATED"
            );
        }
        
        _update(balance0, balance1, _reserve0, _reserve1);
        
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }
    
    /**
     * @dev Convenience swap function
     */
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external ensure(deadline) returns (uint256 amountOut) {
        require(path.length == 2, "INVALID_PATH");
        require(
            (address(token0) == path[0] && address(token1) == path[1]) ||
            (address(token0) == path[1] && address(token1) == path[0]),
            "INVALID_PAIR"
        );
        
        bool zeroForOne = address(token0) == path[0];
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        
        if (zeroForOne) {
            amountOut = getAmountOut(amountIn, _reserve0, _reserve1);
            require(amountOut >= amountOutMin, "INSUFFICIENT_OUTPUT_AMOUNT");
            token0.transferFrom(msg.sender, address(this), amountIn);
            swap(0, amountOut, to, "");
        } else {
            amountOut = getAmountOut(amountIn, _reserve1, _reserve0);
            require(amountOut >= amountOutMin, "INSUFFICIENT_OUTPUT_AMOUNT");
            token1.transferFrom(msg.sender, address(this), amountIn);
            swap(amountOut, 0, to, "");
        }
    }
    
    // ========== Internal Functions ==========
    
    /**
     * @dev Update reserves and price accumulators
     */
    function _update(
        uint256 balance0,
        uint256 balance1,
        uint112 _reserve0,
        uint112 _reserve1
    ) private {
        require(balance0 <= type(uint112).max && balance1 <= type(uint112).max, "OVERFLOW");
        
        uint32 blockTimestamp = uint32(block.timestamp % 2**32);
        uint32 timeElapsed = blockTimestamp - blockTimestampLast;
        
        if (timeElapsed > 0 && _reserve0 != 0 && _reserve1 != 0) {
            // Update price accumulators for TWAP
            price0CumulativeLast += uint256(_reserve1) * timeElapsed / _reserve0;
            price1CumulativeLast += uint256(_reserve0) * timeElapsed / _reserve1;
        }
        
        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = blockTimestamp;
        
        emit Sync(reserve0, reserve1);
    }
    
    /**
     * @dev Math helpers
     */
    function _sqrt(uint256 y) private pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
    
    function _min(uint256 x, uint256 y) private pure returns (uint256) {
        return x < y ? x : y;
    }
}

/**
 * AMM Concepts Explained:
 * 1. Constant Product Formula: x*y=k ensures price discovery
 * 2. LP Tokens: Represent share of pool ownership
 * 3. Price Impact: Larger trades move price more
 * 4. Impermanent Loss: Risk for liquidity providers
 * 5. Flash Swaps: Borrow tokens within single transaction
 * 
 * Key Formulas:
 * - Price = reserve1 / reserve0
 * - Output = (input * 997 * reserveOut) / (reserveIn * 1000 + input * 997)
 * - LP Tokens = sqrt(amount0 * amount1) for first mint
 * 
 * Advanced Features to Add:
 * - Multi-hop swaps
 * - Price oracles (TWAP)
 * - Concentrated liquidity (V3 style)
 * - Dynamic fees based on volatility
 */