// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title BasicToken
 * @dev Lesson 1: Foundational ERC20 token with essential features
 * 
 * Learning objectives:
 * - ERC20 standard implementation
 * - Supply management (mint/burn)
 * - Access control patterns
 * - Emergency pause mechanism
 * - Gas optimization basics
 */
contract BasicToken is ERC20, ERC20Burnable, Pausable, Ownable {
    // State variables (packed for gas optimization)
    uint256 public constant MAX_SUPPLY = 1_000_000_000 * 10**18; // 1 billion tokens
    uint256 public constant INITIAL_SUPPLY = 100_000_000 * 10**18; // 100 million tokens
    
    // Events for important state changes
    event TokensMinted(address indexed to, uint256 amount);
    event MaxSupplyReached(uint256 totalSupply);
    
    /**
     * @dev Constructor - deploys token with initial supply
     * @param name Token name (e.g., "StackMates Token")
     * @param symbol Token symbol (e.g., "STACK")
     */
    constructor(
        string memory name,
        string memory symbol
    ) ERC20(name, symbol) Ownable(msg.sender) {
        // Mint initial supply to deployer
        _mint(msg.sender, INITIAL_SUPPLY);
        emit TokensMinted(msg.sender, INITIAL_SUPPLY);
    }
    
    /**
     * @dev Mint new tokens (only owner)
     * Demonstrates supply control and inflation mechanics
     */
    function mint(address to, uint256 amount) public onlyOwner {
        require(totalSupply() + amount <= MAX_SUPPLY, "Would exceed max supply");
        
        _mint(to, amount);
        emit TokensMinted(to, amount);
        
        // Check if max supply reached
        if (totalSupply() == MAX_SUPPLY) {
            emit MaxSupplyReached(MAX_SUPPLY);
        }
    }
    
    /**
     * @dev Pause all token transfers (emergency stop)
     * Demonstrates circuit breaker pattern
     */
    function pause() public onlyOwner {
        _pause();
    }
    
    function unpause() public onlyOwner {
        _unpause();
    }
    
    /**
     * @dev Hook that is called before any transfer
     * Implements pausable functionality
     */
    function _update(
        address from,
        address to,
        uint256 value
    ) internal override whenNotPaused {
        super._update(from, to, value);
    }
    
    /**
     * @dev Returns the number of decimals (standard is 18)
     * Important for price calculations and UI display
     */
    function decimals() public pure override returns (uint8) {
        return 18;
    }
    
    // ========== View Functions ==========
    
    /**
     * @dev Check remaining mintable supply
     */
    function remainingMintableSupply() public view returns (uint256) {
        return MAX_SUPPLY - totalSupply();
    }
    
    /**
     * @dev Check if max supply has been reached
     */
    function isMaxSupplyReached() public view returns (bool) {
        return totalSupply() >= MAX_SUPPLY;
    }
}

/**
 * Gas Optimization Notes:
 * 1. State variables packed when possible
 * 2. Constants use less storage than regular variables
 * 3. Events help with off-chain tracking without storage cost
 * 
 * Security Considerations:
 * 1. OnlyOwner modifier prevents unauthorized minting
 * 2. Pausable allows emergency response
 * 3. Max supply cap prevents infinite inflation
 * 
 * Next Steps:
 * - Add vesting schedules
 * - Implement tax/fee mechanisms
 * - Add liquidity pool integration
 * - Create governance features
 */