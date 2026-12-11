// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/**
 * @title Stablecoin
 * @dev Lesson 6: Overcollateralized stablecoin with liquidation mechanism
 * 
 * Learning objectives:
 * - Collateralized Debt Positions (CDPs)
 * - Oracle price feeds integration
 * - Liquidation mechanisms
 * - Stability fees and governance
 * - Emergency shutdown procedures
 */
contract Stablecoin is ERC20, ReentrancyGuard, Ownable {
    // Constants
    uint256 public constant LIQUIDATION_THRESHOLD = 150; // 150% collateralization
    uint256 public constant LIQUIDATION_PENALTY = 10; // 10% penalty
    uint256 public constant MIN_COLLATERAL_RATIO = 110; // 110% minimum
    uint256 public constant STABILITY_FEE_RATE = 2; // 2% annual
    uint256 public constant PRECISION = 1e18;
    
    // CDP (Collateralized Debt Position) structure
    struct CDP {
        uint256 collateralAmount;
        uint256 debtAmount;
        uint256 lastUpdateTime;
    }
    
    // State variables
    mapping(address => CDP) public cdps;
    AggregatorV3Interface public immutable priceFeed;
    
    uint256 public totalCollateral;
    uint256 public totalDebt;
    uint256 public stabilityFeePool;
    
    bool public emergencyShutdown;
    uint256 public shutdownTime;
    uint256 public shutdownPrice;
    
    // Events
    event CDPOpened(address indexed owner, uint256 collateral, uint256 debt);
    event CDPClosed(address indexed owner);
    event CollateralAdded(address indexed owner, uint256 amount);
    event CollateralWithdrawn(address indexed owner, uint256 amount);
    event DebtMinted(address indexed owner, uint256 amount);
    event DebtBurned(address indexed owner, uint256 amount);
    event Liquidation(
        address indexed owner,
        address indexed liquidator,
        uint256 collateralSeized,
        uint256 debtRepaid
    );
    event EmergencyShutdownTriggered(uint256 price);
    
    constructor(
        string memory name,
        string memory symbol,
        address _priceFeed
    ) ERC20(name, symbol) Ownable(msg.sender) {
        priceFeed = AggregatorV3Interface(_priceFeed);
    }
    
    // ========== CDP Management ==========
    
    /**
     * @dev Open a new CDP by depositing ETH collateral
     */
    function openCDP(uint256 debtAmount) external payable nonReentrant {
        require(!emergencyShutdown, "System is shutdown");
        require(msg.value > 0, "No collateral provided");
        require(debtAmount > 0, "No debt requested");
        require(cdps[msg.sender].collateralAmount == 0, "CDP already exists");
        
        uint256 collateralValueUSD = getCollateralValue(msg.value);
        uint256 requiredCollateral = (debtAmount * LIQUIDATION_THRESHOLD) / 100;
        require(collateralValueUSD >= requiredCollateral, "Insufficient collateral");
        
        cdps[msg.sender] = CDP({
            collateralAmount: msg.value,
            debtAmount: debtAmount,
            lastUpdateTime: block.timestamp
        });
        
        totalCollateral += msg.value;
        totalDebt += debtAmount;
        
        _mint(msg.sender, debtAmount);
        
        emit CDPOpened(msg.sender, msg.value, debtAmount);
    }
    
    /**
     * @dev Add collateral to existing CDP
     */
    function addCollateral() external payable nonReentrant {
        require(!emergencyShutdown, "System is shutdown");
        require(msg.value > 0, "No collateral provided");
        CDP storage cdp = cdps[msg.sender];
        require(cdp.collateralAmount > 0, "No CDP exists");
        
        _updateStabilityFee(msg.sender);
        
        cdp.collateralAmount += msg.value;
        totalCollateral += msg.value;
        
        emit CollateralAdded(msg.sender, msg.value);
    }
    
    /**
     * @dev Withdraw excess collateral
     */
    function withdrawCollateral(uint256 amount) external nonReentrant {
        require(!emergencyShutdown, "System is shutdown");
        CDP storage cdp = cdps[msg.sender];
        require(cdp.collateralAmount >= amount, "Insufficient collateral");
        
        _updateStabilityFee(msg.sender);
        
        uint256 newCollateral = cdp.collateralAmount - amount;
        uint256 collateralValueUSD = getCollateralValue(newCollateral);
        uint256 requiredCollateral = (cdp.debtAmount * LIQUIDATION_THRESHOLD) / 100;
        require(collateralValueUSD >= requiredCollateral, "Would be undercollateralized");
        
        cdp.collateralAmount = newCollateral;
        totalCollateral -= amount;
        
        payable(msg.sender).transfer(amount);
        
        emit CollateralWithdrawn(msg.sender, amount);
    }
    
    /**
     * @dev Mint additional stablecoins
     */
    function mintDebt(uint256 amount) external nonReentrant {
        require(!emergencyShutdown, "System is shutdown");
        CDP storage cdp = cdps[msg.sender];
        require(cdp.collateralAmount > 0, "No CDP exists");
        
        _updateStabilityFee(msg.sender);
        
        uint256 newDebt = cdp.debtAmount + amount;
        uint256 collateralValueUSD = getCollateralValue(cdp.collateralAmount);
        uint256 requiredCollateral = (newDebt * LIQUIDATION_THRESHOLD) / 100;
        require(collateralValueUSD >= requiredCollateral, "Insufficient collateral");
        
        cdp.debtAmount = newDebt;
        totalDebt += amount;
        
        _mint(msg.sender, amount);
        
        emit DebtMinted(msg.sender, amount);
    }
    
    /**
     * @dev Repay debt and burn stablecoins
     */
    function repayDebt(uint256 amount) external nonReentrant {
        CDP storage cdp = cdps[msg.sender];
        require(cdp.debtAmount >= amount, "Exceeds debt amount");
        
        _updateStabilityFee(msg.sender);
        
        _burn(msg.sender, amount);
        
        cdp.debtAmount -= amount;
        totalDebt -= amount;
        
        emit DebtBurned(msg.sender, amount);
    }
    
    /**
     * @dev Close CDP by repaying all debt
     */
    function closeCDP() external nonReentrant {
        CDP storage cdp = cdps[msg.sender];
        require(cdp.collateralAmount > 0, "No CDP exists");
        
        _updateStabilityFee(msg.sender);
        
        uint256 debtToRepay = cdp.debtAmount;
        require(balanceOf(msg.sender) >= debtToRepay, "Insufficient balance to repay");
        
        _burn(msg.sender, debtToRepay);
        
        uint256 collateralToReturn = cdp.collateralAmount;
        
        totalCollateral -= collateralToReturn;
        totalDebt -= debtToRepay;
        
        delete cdps[msg.sender];
        
        payable(msg.sender).transfer(collateralToReturn);
        
        emit CDPClosed(msg.sender);
    }
    
    // ========== Liquidation ==========
    
    /**
     * @dev Liquidate undercollateralized CDP
     */
    function liquidate(address cdpOwner) external nonReentrant {
        require(!emergencyShutdown, "System is shutdown");
        CDP storage cdp = cdps[cdpOwner];
        require(cdp.collateralAmount > 0, "No CDP exists");
        
        _updateStabilityFee(cdpOwner);
        
        uint256 collateralValueUSD = getCollateralValue(cdp.collateralAmount);
        uint256 collateralizationRatio = (collateralValueUSD * 100) / cdp.debtAmount;
        
        require(collateralizationRatio < LIQUIDATION_THRESHOLD, "CDP is not liquidatable");
        
        uint256 debtToRepay = cdp.debtAmount;
        require(balanceOf(msg.sender) >= debtToRepay, "Insufficient balance");
        
        // Calculate collateral to seize (with penalty)
        uint256 collateralToSeize = (cdp.collateralAmount * (100 + LIQUIDATION_PENALTY)) / 100;
        if (collateralToSeize > cdp.collateralAmount) {
            collateralToSeize = cdp.collateralAmount;
        }
        
        // Burn debt from liquidator
        _burn(msg.sender, debtToRepay);
        
        // Update global state
        totalCollateral -= collateralToSeize;
        totalDebt -= debtToRepay;
        
        // Clear CDP
        delete cdps[cdpOwner];
        
        // Transfer collateral to liquidator
        payable(msg.sender).transfer(collateralToSeize);
        
        emit Liquidation(cdpOwner, msg.sender, collateralToSeize, debtToRepay);
    }
    
    // ========== Stability Fee ==========
    
    /**
     * @dev Update stability fee for a CDP
     */
    function _updateStabilityFee(address owner) internal {
        CDP storage cdp = cdps[owner];
        if (cdp.debtAmount == 0) return;
        
        uint256 timeElapsed = block.timestamp - cdp.lastUpdateTime;
        if (timeElapsed == 0) return;
        
        // Simple interest calculation (could be compound for production)
        uint256 fee = (cdp.debtAmount * STABILITY_FEE_RATE * timeElapsed) / (365 days * 100);
        
        cdp.debtAmount += fee;
        totalDebt += fee;
        stabilityFeePool += fee;
        
        // Mint fee to protocol
        _mint(address(this), fee);
        
        cdp.lastUpdateTime = block.timestamp;
    }
    
    // ========== Emergency Shutdown ==========
    
    /**
     * @dev Trigger emergency shutdown
     */
    function triggerEmergencyShutdown() external onlyOwner {
        require(!emergencyShutdown, "Already shutdown");
        
        emergencyShutdown = true;
        shutdownTime = block.timestamp;
        shutdownPrice = getETHPrice();
        
        emit EmergencyShutdownTriggered(shutdownPrice);
    }
    
    /**
     * @dev Claim collateral after emergency shutdown
     */
    function claimCollateralAfterShutdown() external nonReentrant {
        require(emergencyShutdown, "Not in shutdown");
        CDP storage cdp = cdps[msg.sender];
        require(cdp.collateralAmount > 0, "No CDP exists");
        
        // Calculate collateral to return based on shutdown price
        uint256 debtInETH = (cdp.debtAmount * PRECISION) / shutdownPrice;
        uint256 collateralToReturn = cdp.collateralAmount;
        
        if (debtInETH < collateralToReturn) {
            collateralToReturn -= debtInETH;
        } else {
            collateralToReturn = 0;
        }
        
        delete cdps[msg.sender];
        
        if (collateralToReturn > 0) {
            payable(msg.sender).transfer(collateralToReturn);
        }
    }
    
    // ========== View Functions ==========
    
    /**
     * @dev Get current ETH price from oracle
     */
    function getETHPrice() public view returns (uint256) {
        (, int256 price,,,) = priceFeed.latestRoundData();
        require(price > 0, "Invalid price");
        return uint256(price) * 1e10; // Chainlink returns 8 decimals, we need 18
    }
    
    /**
     * @dev Get USD value of collateral
     */
    function getCollateralValue(uint256 ethAmount) public view returns (uint256) {
        return (ethAmount * getETHPrice()) / PRECISION;
    }
    
    /**
     * @dev Get CDP health factor
     */
    function getCDPInfo(address owner) external view returns (
        uint256 collateral,
        uint256 debt,
        uint256 collateralizationRatio,
        bool isHealthy
    ) {
        CDP memory cdp = cdps[owner];
        collateral = cdp.collateralAmount;
        debt = cdp.debtAmount;
        
        if (debt > 0) {
            uint256 collateralValueUSD = getCollateralValue(collateral);
            collateralizationRatio = (collateralValueUSD * 100) / debt;
            isHealthy = collateralizationRatio >= LIQUIDATION_THRESHOLD;
        } else {
            collateralizationRatio = type(uint256).max;
            isHealthy = true;
        }
    }
    
    /**
     * @dev Get protocol statistics
     */
    function getProtocolStats() external view returns (
        uint256 totalCollateralLocked,
        uint256 totalStablecoinSupply,
        uint256 totalFeesCollected,
        uint256 globalCollateralizationRatio
    ) {
        totalCollateralLocked = totalCollateral;
        totalStablecoinSupply = totalSupply();
        totalFeesCollected = stabilityFeePool;
        
        if (totalDebt > 0) {
            uint256 totalCollateralValueUSD = getCollateralValue(totalCollateral);
            globalCollateralizationRatio = (totalCollateralValueUSD * 100) / totalDebt;
        }
    }
}

/**
 * Stablecoin Concepts Demonstrated:
 * 1. Overcollateralization for stability
 * 2. Liquidation mechanism for bad debt
 * 3. Oracle integration for price feeds
 * 4. Stability fees for protocol revenue
 * 5. Emergency shutdown for black swan events
 * 
 * Risk Parameters:
 * - 150% collateralization ratio
 * - 10% liquidation penalty
 * - 2% annual stability fee
 * 
 * Advanced Features to Add:
 * - Multi-collateral support
 * - Governance token and voting
 * - Flash loan protection
 * - Keeper incentives
 * - PSM (Peg Stability Module)
 */