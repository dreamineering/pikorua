// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@chainlink/contracts/src/v0.8/automation/AutomationCompatible.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title AutomationConsumer
 * @notice Chainlink Automation (formerly Keepers) for automated contract execution
 * @dev Implements checkUpkeep and performUpkeep for various automated tasks
 * 
 * Use cases demonstrated:
 * - Time-based automation (cron jobs)
 * - Condition-based automation (price triggers)
 * - Batch processing automation
 * - Dynamic interval automation
 */
contract AutomationConsumer is AutomationCompatibleInterface, Ownable {
    ////////////////////
    // Errors         //
    ////////////////////
    error AutomationConsumer__UpkeepNotNeeded();
    error AutomationConsumer__InvalidInterval();
    error AutomationConsumer__TransferFailed();

    ////////////////////
    // Type Declarations
    ////////////////////
    enum TaskType {
        TIME_BASED,
        CONDITION_BASED,
        BATCH_PROCESS
    }

    struct Task {
        TaskType taskType;
        uint256 lastExecuted;
        uint256 interval;
        uint256 executionCount;
        bool isActive;
        bytes data; // Additional task-specific data
    }

    ////////////////////
    // State Variables //
    ////////////////////
    mapping(uint256 => Task) private s_tasks;
    uint256 private s_taskCounter;
    uint256 private s_totalExecutions;
    
    // Price feed for condition-based automation
    address public s_priceFeed;
    uint256 public s_priceThreshold;
    
    // Batch processing
    address[] private s_pendingTransfers;
    mapping(address => uint256) private s_pendingAmounts;
    
    ////////////////////
    // Events         //
    ////////////////////
    event TaskCreated(uint256 indexed taskId, TaskType taskType, uint256 interval);
    event TaskExecuted(uint256 indexed taskId, uint256 timestamp, bytes performData);
    event PriceThresholdMet(uint256 currentPrice, uint256 threshold);
    event BatchProcessed(uint256 itemsProcessed, uint256 timestamp);

    ////////////////////
    // Functions      //
    ////////////////////
    
    constructor(address priceFeed) Ownable(msg.sender) {
        s_priceFeed = priceFeed;
        s_priceThreshold = 2000 * 10**8; // $2000 example threshold
    }

    /**
     * @notice Check if upkeep is needed
     * @dev Called by Chainlink Automation network
     * @return upkeepNeeded Boolean indicating if work needs to be done
     * @return performData Bytes encoding what work to do
     */
    function checkUpkeep(
        bytes calldata checkData
    ) external view override returns (bool upkeepNeeded, bytes memory performData) {
        // Decode check data to determine which tasks to check
        uint256[] memory taskIds = abi.decode(checkData, (uint256[]));
        
        for (uint256 i = 0; i < taskIds.length; i++) {
            Task memory task = s_tasks[taskIds[i]];
            
            if (!task.isActive) continue;
            
            if (task.taskType == TaskType.TIME_BASED) {
                // Check if enough time has passed
                if (block.timestamp >= task.lastExecuted + task.interval) {
                    upkeepNeeded = true;
                    performData = abi.encode(taskIds[i], task.taskType);
                    return (upkeepNeeded, performData);
                }
            } else if (task.taskType == TaskType.CONDITION_BASED) {
                // Check price condition
                uint256 currentPrice = _getCurrentPrice();
                if (currentPrice >= s_priceThreshold) {
                    upkeepNeeded = true;
                    performData = abi.encode(taskIds[i], task.taskType, currentPrice);
                    return (upkeepNeeded, performData);
                }
            } else if (task.taskType == TaskType.BATCH_PROCESS) {
                // Check if there are pending items
                if (s_pendingTransfers.length > 0) {
                    upkeepNeeded = true;
                    performData = abi.encode(taskIds[i], task.taskType, s_pendingTransfers.length);
                    return (upkeepNeeded, performData);
                }
            }
        }
        
        return (false, "");
    }

    /**
     * @notice Perform the upkeep
     * @dev Called by Chainlink Automation when checkUpkeep returns true
     * @param performData The encoded data specifying what work to do
     */
    function performUpkeep(bytes calldata performData) external override {
        // Decode perform data
        (uint256 taskId, TaskType taskType) = abi.decode(performData, (uint256, TaskType));
        
        // Re-validate the upkeep is needed (security measure)
        Task storage task = s_tasks[taskId];
        if (!task.isActive) revert AutomationConsumer__UpkeepNotNeeded();
        
        if (taskType == TaskType.TIME_BASED) {
            _performTimeBasedTask(taskId);
        } else if (taskType == TaskType.CONDITION_BASED) {
            _performConditionBasedTask(taskId);
        } else if (taskType == TaskType.BATCH_PROCESS) {
            _performBatchProcessTask(taskId);
        }
        
        // Update task metadata
        task.lastExecuted = block.timestamp;
        task.executionCount++;
        s_totalExecutions++;
        
        emit TaskExecuted(taskId, block.timestamp, performData);
    }

    ////////////////////
    // Task Management //
    ////////////////////
    
    /**
     * @notice Create a new automated task
     * @param taskType Type of automation task
     * @param interval Time interval for execution (if applicable)
     * @param data Additional task-specific data
     */
    function createTask(
        TaskType taskType,
        uint256 interval,
        bytes calldata data
    ) external onlyOwner returns (uint256 taskId) {
        if (taskType == TaskType.TIME_BASED && interval == 0) {
            revert AutomationConsumer__InvalidInterval();
        }
        
        taskId = s_taskCounter++;
        s_tasks[taskId] = Task({
            taskType: taskType,
            lastExecuted: block.timestamp,
            interval: interval,
            executionCount: 0,
            isActive: true,
            data: data
        });
        
        emit TaskCreated(taskId, taskType, interval);
    }

    /**
     * @notice Toggle task active status
     */
    function toggleTask(uint256 taskId, bool active) external onlyOwner {
        s_tasks[taskId].isActive = active;
    }

    /**
     * @notice Update price threshold for condition-based tasks
     */
    function updatePriceThreshold(uint256 newThreshold) external onlyOwner {
        s_priceThreshold = newThreshold;
    }

    ////////////////////
    // Task Execution //
    ////////////////////
    
    /**
     * @dev Execute time-based task (e.g., daily treasury rebalance)
     */
    function _performTimeBasedTask(uint256 taskId) private {
        // Example: Distribute rewards every 24 hours
        uint256 balance = address(this).balance;
        if (balance > 0) {
            // Distribute to stakeholders
            (bool success,) = owner().call{value: balance}("");
            if (!success) revert AutomationConsumer__TransferFailed();
        }
    }

    /**
     * @dev Execute condition-based task (e.g., stop-loss trigger)
     */
    function _performConditionBasedTask(uint256 taskId) private {
        uint256 currentPrice = _getCurrentPrice();
        emit PriceThresholdMet(currentPrice, s_priceThreshold);
        
        // Example: Execute emergency pause if price drops
        // IPausable(targetContract).pause();
    }

    /**
     * @dev Execute batch processing task
     */
    function _performBatchProcessTask(uint256 taskId) private {
        uint256 processed = 0;
        uint256 gasLeft = gasleft();
        
        // Process transfers while enough gas remains
        while (s_pendingTransfers.length > 0 && gasLeft > 50000) {
            address recipient = s_pendingTransfers[s_pendingTransfers.length - 1];
            uint256 amount = s_pendingAmounts[recipient];
            
            s_pendingTransfers.pop();
            delete s_pendingAmounts[recipient];
            
            (bool success,) = recipient.call{value: amount}("");
            if (success) processed++;
            
            gasLeft = gasleft();
        }
        
        emit BatchProcessed(processed, block.timestamp);
    }

    ////////////////////
    // Helper Functions //
    ////////////////////
    
    /**
     * @dev Get current price from oracle
     */
    function _getCurrentPrice() private view returns (uint256) {
        // Simplified - use actual Chainlink price feed
        // AggregatorV3Interface priceFeed = AggregatorV3Interface(s_priceFeed);
        // (, int256 price,,,) = priceFeed.latestRoundData();
        // return uint256(price);
        return 1900 * 10**8; // Mock price
    }

    /**
     * @notice Add pending transfer for batch processing
     */
    function addPendingTransfer(address recipient, uint256 amount) external onlyOwner {
        s_pendingTransfers.push(recipient);
        s_pendingAmounts[recipient] = amount;
    }

    ////////////////////
    // View Functions //
    ////////////////////
    
    /**
     * @notice Get task details
     */
    function getTask(uint256 taskId) external view returns (Task memory) {
        return s_tasks[taskId];
    }

    /**
     * @notice Get automation statistics
     */
    function getAutomationStats() external view returns (
        uint256 totalTasks,
        uint256 totalExecutions,
        uint256 pendingBatchItems
    ) {
        return (s_taskCounter, s_totalExecutions, s_pendingTransfers.length);
    }

    /**
     * @notice Calculate time until next execution
     */
    function getTimeUntilNextExecution(uint256 taskId) external view returns (uint256) {
        Task memory task = s_tasks[taskId];
        if (task.taskType != TaskType.TIME_BASED || !task.isActive) return 0;
        
        uint256 nextExecution = task.lastExecuted + task.interval;
        return nextExecution > block.timestamp ? nextExecution - block.timestamp : 0;
    }

    receive() external payable {}
}

/**
 * Chainlink Automation Setup:
 * 
 * 1. Deploy this contract
 * 2. Fund with LINK tokens
 * 3. Register at automation.chain.link
 * 4. Configure check data with task IDs
 * 5. Set gas limit based on task complexity
 * 
 * Best Practices:
 * - Keep checkUpkeep gas efficient (view only)
 * - Validate conditions in performUpkeep
 * - Handle partial execution for batch tasks
 * - Monitor execution costs
 * - Set appropriate intervals
 * 
 * Common Use Cases:
 * - Yield harvesting
 * - Price-based triggers
 * - Time-based rewards
 * - Batch transaction processing
 * - Dynamic NFT updates
 */