// SPDX-License-Identifier: MIT

// Layout of Contract:
// version
// imports
// errors
// interfaces, libraries, contracts
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// internal & private view & pure functions
// external & public view & pure functions

pragma solidity ^0.8.25;

/**
 * @title ContractName
 * @author Your Name
 * @notice This contract does X, Y, and Z
 * @dev Implements the XYZ pattern for ABC functionality
 * @custom:security-contact <your-security-contact>
 */
contract ContractName {
    ////////////////////
    // Errors         //
    ////////////////////
    error ContractName__NotOwner();
    error ContractName__InvalidAmount();
    error ContractName__TransferFailed();

    ////////////////////
    // Interfaces     //
    ////////////////////
    // interface IExternalContract { ... }

    ////////////////////
    // Libraries      //
    ////////////////////
    // using SafeMath for uint256;

    ////////////////////
    // Type Declarations
    ////////////////////
    enum Status {
        PENDING,
        ACTIVE,
        COMPLETED
    }

    struct UserData {
        uint256 balance;
        uint256 lastUpdated;
        Status status;
    }

    ////////////////////
    // State Variables //
    ////////////////////
    // Constants
    uint256 private constant FEE_PERCENTAGE = 3;
    uint256 private constant PRECISION = 1e18;
    
    // Immutables
    address private immutable i_owner;
    
    // Storage variables
    uint256 private s_totalSupply;
    mapping(address => UserData) private s_userData;
    
    ////////////////////
    // Events         //
    ////////////////////
    event DataUpdated(address indexed user, uint256 newBalance, uint256 timestamp);
    event StatusChanged(address indexed user, Status oldStatus, Status newStatus);

    ////////////////////
    // Modifiers      //
    ////////////////////
    modifier onlyOwner() {
        if (msg.sender != i_owner) revert ContractName__NotOwner();
        _;
    }

    modifier validAmount(uint256 amount) {
        if (amount == 0) revert ContractName__InvalidAmount();
        _;
    }

    ////////////////////
    // Functions      //
    ////////////////////
    
    /**
     * @notice Initializes the contract with owner
     * @param owner The address that will own this contract
     * @dev Sets the immutable owner variable
     */
    constructor(address owner) {
        i_owner = owner;
    }

    /**
     * @notice Receives ETH sent to the contract
     * @dev Required to receive ETH
     */
    receive() external payable {
        // Logic for receiving ETH
    }

    /**
     * @notice Fallback function for undefined function calls
     * @dev Handles calls with data that don't match any function
     */
    fallback() external payable {
        // Fallback logic
    }

    ////////////////////
    // External Functions
    ////////////////////
    
    /**
     * @notice Main function to update user data
     * @param amount The amount to update
     * @dev Emits DataUpdated event
     * @custom:security non-reentrant
     */
    function updateUserData(uint256 amount) external validAmount(amount) {
        UserData storage userData = s_userData[msg.sender];
        userData.balance += amount;
        userData.lastUpdated = block.timestamp;
        
        emit DataUpdated(msg.sender, userData.balance, block.timestamp);
    }

    /**
     * @notice Withdraws funds from the contract
     * @param amount Amount to withdraw
     * @dev Only owner can withdraw
     */
    function withdraw(uint256 amount) external onlyOwner {
        (bool success, ) = payable(i_owner).call{value: amount}("");
        if (!success) revert ContractName__TransferFailed();
    }

    ////////////////////
    // Public Functions
    ////////////////////
    
    /**
     * @notice Changes user status
     * @param newStatus The new status to set
     */
    function changeStatus(Status newStatus) public {
        UserData storage userData = s_userData[msg.sender];
        Status oldStatus = userData.status;
        userData.status = newStatus;
        
        emit StatusChanged(msg.sender, oldStatus, newStatus);
    }

    ////////////////////
    // Internal Functions
    ////////////////////
    
    /**
     * @dev Internal function to calculate fee
     * @param amount The amount to calculate fee on
     * @return fee The calculated fee
     */
    function _calculateFee(uint256 amount) internal pure returns (uint256 fee) {
        fee = (amount * FEE_PERCENTAGE) / 100;
    }

    ////////////////////
    // Private Functions
    ////////////////////
    
    /**
     * @dev Private helper function
     */
    function _privateHelper() private {
        // Private logic
    }

    ////////////////////
    // View & Pure Functions
    ////////////////////
    
    /**
     * @notice Gets user data
     * @param user The user address
     * @return The user's data
     */
    function getUserData(address user) external view returns (UserData memory) {
        return s_userData[user];
    }

    /**
     * @notice Gets the owner address
     * @return The owner's address
     */
    function getOwner() external view returns (address) {
        return i_owner;
    }

    /**
     * @notice Calculates output amount
     * @param input The input amount
     * @return output The calculated output
     */
    function calculateOutput(uint256 input) external pure returns (uint256 output) {
        output = input * PRECISION / 100;
    }
}

/**
 * Patrick Collins Best Practices Applied:
 * 
 * 1. CEI (Checks-Effects-Interactions) Pattern
 *    - Check conditions first
 *    - Update state variables
 *    - External interactions last
 * 
 * 2. Naming Conventions:
 *    - Contract errors: ContractName__ErrorDescription
 *    - Storage variables: s_variableName
 *    - Immutables: i_variableName
 *    - Constants: CONSTANT_NAME
 *    - Function parameters: parameterName (not _parameterName)
 * 
 * 3. NatSpec Comments:
 *    - @title, @author, @notice for contract
 *    - @notice, @dev, @param, @return for functions
 *    - @custom tags for additional info
 * 
 * 4. Gas Optimizations:
 *    - Pack struct variables
 *    - Use immutable and constant when possible
 *    - Cache storage variables in memory
 *    - Use custom errors instead of require strings
 * 
 * 5. Security:
 *    - Use custom errors (gas efficient + better UX)
 *    - Explicit function visibility
 *    - CEI pattern to prevent reentrancy
 *    - Input validation modifiers
 */