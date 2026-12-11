// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

/**
 * @title AIAgentWallet
 * @dev Lesson 4: Autonomous AI agent wallet with intent-based execution
 * 
 * Learning objectives:
 * - Multi-signature control for AI + human
 * - Intent-based transaction execution
 * - Rate limiting for safety
 * - Asset management (ETH, ERC20, NFTs)
 * - Reputation and trust scoring
 */
contract AIAgentWallet is AccessControl, ReentrancyGuard, IERC721Receiver {
    bytes32 public constant AI_AGENT_ROLE = keccak256("AI_AGENT_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    
    // Intent execution
    struct Intent {
        address target;
        uint256 value;
        bytes data;
        string description;
        uint256 deadline;
        bool executed;
        uint256 confirmations;
        mapping(address => bool) confirmed;
    }
    
    // Agent configuration
    struct AgentConfig {
        uint256 dailySpendLimit;
        uint256 transactionLimit;
        uint256 cooldownPeriod;
        uint8 requiredConfirmations;
        bool isActive;
    }
    
    // State variables
    mapping(uint256 => Intent) public intents;
    uint256 public intentCounter;
    
    AgentConfig public agentConfig;
    mapping(address => uint256) public lastActionTimestamp;
    mapping(uint256 => uint256) public dailySpent; // day => amount
    
    // Reputation system
    uint256 public successfulExecutions;
    uint256 public failedExecutions;
    uint256 public trustScore = 100; // Start with baseline trust
    
    // Events
    event IntentCreated(uint256 indexed intentId, address target, uint256 value, string description);
    event IntentConfirmed(uint256 indexed intentId, address indexed confirmer);
    event IntentExecuted(uint256 indexed intentId, bool success);
    event TrustScoreUpdated(uint256 newScore, string reason);
    event EmergencyStop(address indexed guardian);
    
    constructor(
        address aiAgent,
        address[] memory guardians,
        uint256 _dailyLimit,
        uint256 _txLimit
    ) {
        // Setup roles
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(AI_AGENT_ROLE, aiAgent);
        _grantRole(EXECUTOR_ROLE, aiAgent);
        
        for (uint i = 0; i < guardians.length; i++) {
            _grantRole(GUARDIAN_ROLE, guardians[i]);
            _grantRole(EXECUTOR_ROLE, guardians[i]);
        }
        
        // Configure agent limits
        agentConfig = AgentConfig({
            dailySpendLimit: _dailyLimit,
            transactionLimit: _txLimit,
            cooldownPeriod: 5 minutes,
            requiredConfirmations: guardians.length > 0 ? 1 : 0,
            isActive: true
        });
    }
    
    // ========== Intent Management ==========
    
    /**
     * @dev Create an intent for execution
     * AI agents propose intents, guardians confirm
     */
    function createIntent(
        address target,
        uint256 value,
        bytes calldata data,
        string calldata description,
        uint256 duration
    ) external onlyRole(AI_AGENT_ROLE) returns (uint256) {
        require(agentConfig.isActive, "Agent is paused");
        require(value <= agentConfig.transactionLimit, "Exceeds transaction limit");
        
        // Check daily limit
        uint256 today = block.timestamp / 1 days;
        require(dailySpent[today] + value <= agentConfig.dailySpendLimit, "Exceeds daily limit");
        
        // Check cooldown
        require(
            block.timestamp >= lastActionTimestamp[msg.sender] + agentConfig.cooldownPeriod,
            "Cooldown period active"
        );
        
        uint256 intentId = intentCounter++;
        Intent storage newIntent = intents[intentId];
        newIntent.target = target;
        newIntent.value = value;
        newIntent.data = data;
        newIntent.description = description;
        newIntent.deadline = block.timestamp + duration;
        
        // AI agent auto-confirms their own intent
        newIntent.confirmed[msg.sender] = true;
        newIntent.confirmations = 1;
        
        lastActionTimestamp[msg.sender] = block.timestamp;
        
        emit IntentCreated(intentId, target, value, description);
        emit IntentConfirmed(intentId, msg.sender);
        
        // Auto-execute if no guardian confirmation needed
        if (agentConfig.requiredConfirmations == 0) {
            executeIntent(intentId);
        }
        
        return intentId;
    }
    
    /**
     * @dev Confirm an intent
     */
    function confirmIntent(uint256 intentId) external onlyRole(EXECUTOR_ROLE) {
        Intent storage intent = intents[intentId];
        require(!intent.executed, "Already executed");
        require(block.timestamp <= intent.deadline, "Intent expired");
        require(!intent.confirmed[msg.sender], "Already confirmed");
        
        intent.confirmed[msg.sender] = true;
        intent.confirmations++;
        
        emit IntentConfirmed(intentId, msg.sender);
        
        // Execute if threshold reached
        if (intent.confirmations >= agentConfig.requiredConfirmations) {
            executeIntent(intentId);
        }
    }
    
    /**
     * @dev Execute a confirmed intent
     */
    function executeIntent(uint256 intentId) public nonReentrant {
        Intent storage intent = intents[intentId];
        require(!intent.executed, "Already executed");
        require(block.timestamp <= intent.deadline, "Intent expired");
        require(
            intent.confirmations >= agentConfig.requiredConfirmations,
            "Insufficient confirmations"
        );
        
        intent.executed = true;
        
        // Update daily spending
        uint256 today = block.timestamp / 1 days;
        dailySpent[today] += intent.value;
        
        // Execute the intent
        (bool success, ) = intent.target.call{value: intent.value}(intent.data);
        
        // Update reputation
        if (success) {
            successfulExecutions++;
            _updateTrustScore(5, "Successful execution");
        } else {
            failedExecutions++;
            _updateTrustScore(-10, "Failed execution");
        }
        
        emit IntentExecuted(intentId, success);
    }
    
    // ========== Asset Management ==========
    
    /**
     * @dev Withdraw ERC20 tokens
     */
    function withdrawToken(
        address token,
        address to,
        uint256 amount
    ) external onlyRole(GUARDIAN_ROLE) {
        IERC20(token).transfer(to, amount);
    }
    
    /**
     * @dev Withdraw NFT
     */
    function withdrawNFT(
        address nftContract,
        address to,
        uint256 tokenId
    ) external onlyRole(GUARDIAN_ROLE) {
        IERC721(nftContract).safeTransferFrom(address(this), to, tokenId);
    }
    
    /**
     * @dev Emergency withdraw ETH
     */
    function emergencyWithdraw() external onlyRole(GUARDIAN_ROLE) {
        payable(msg.sender).transfer(address(this).balance);
        emit EmergencyStop(msg.sender);
    }
    
    // ========== Configuration ==========
    
    /**
     * @dev Update agent configuration
     */
    function updateConfig(
        uint256 _dailyLimit,
        uint256 _txLimit,
        uint256 _cooldown,
        uint8 _confirmations
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        agentConfig.dailySpendLimit = _dailyLimit;
        agentConfig.transactionLimit = _txLimit;
        agentConfig.cooldownPeriod = _cooldown;
        agentConfig.requiredConfirmations = _confirmations;
    }
    
    /**
     * @dev Pause/unpause agent
     */
    function setAgentActive(bool active) external onlyRole(GUARDIAN_ROLE) {
        agentConfig.isActive = active;
        if (!active) {
            _updateTrustScore(-20, "Agent paused by guardian");
        }
    }
    
    // ========== Trust & Reputation ==========
    
    /**
     * @dev Update trust score
     */
    function _updateTrustScore(int256 change, string memory reason) internal {
        if (change > 0) {
            trustScore += uint256(change);
            if (trustScore > 1000) trustScore = 1000; // Max score
        } else {
            uint256 decrease = uint256(-change);
            if (decrease >= trustScore) {
                trustScore = 0;
                agentConfig.isActive = false; // Auto-pause at 0 trust
            } else {
                trustScore -= decrease;
            }
        }
        
        emit TrustScoreUpdated(trustScore, reason);
        
        // Adjust limits based on trust
        if (trustScore > 500) {
            agentConfig.requiredConfirmations = 0; // Full autonomy
        } else if (trustScore < 50) {
            agentConfig.requiredConfirmations = 2; // Require multiple confirmations
        }
    }
    
    /**
     * @dev Get agent performance metrics
     */
    function getAgentMetrics() external view returns (
        uint256 successful,
        uint256 failed,
        uint256 trust,
        uint256 successRate
    ) {
        successful = successfulExecutions;
        failed = failedExecutions;
        trust = trustScore;
        
        uint256 total = successful + failed;
        successRate = total > 0 ? (successful * 100) / total : 0;
    }
    
    // ========== Receive Functions ==========
    
    receive() external payable {}
    
    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }
}

/**
 * AI Agent Concepts Demonstrated:
 * 1. Intent-based execution pattern
 * 2. Multi-signature for AI + human collaboration
 * 3. Rate limiting and spend controls
 * 4. Trust-based autonomy levels
 * 5. Performance tracking and reputation
 * 
 * Security Features:
 * 1. Role-based access control
 * 2. Daily and per-transaction limits
 * 3. Cooldown periods
 * 4. Emergency pause by guardians
 * 5. Automatic trust adjustment
 * 
 * Integration Ideas:
 * - Connect to AI models for decision making
 * - Add MEV protection for trades
 * - Implement profit-sharing mechanisms
 * - Create agent collectives/swarms
 */