// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@chainlink/contracts/src/v0.8/vrf/interfaces/VRFCoordinatorV2Interface.sol";
import "@chainlink/contracts/src/v0.8/vrf/VRFConsumerBaseV2.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title RandomNumberConsumer
 * @dev Chainlink VRF v2 consumer following Patrick Collins patterns
 * Used for provably fair randomness in DePIN device selection, NFT traits, etc.
 */
contract RandomNumberConsumer is VRFConsumerBaseV2, Ownable {
    VRFCoordinatorV2Interface public immutable COORDINATOR;
    
    // Your subscription ID
    uint64 public s_subscriptionId;
    
    // Sepolia coordinator
    address constant vrfCoordinator = 0x8103B0A8A00be2DDC778e6e7eaa21791Cd364625;
    
    // The gas lane to use
    bytes32 constant keyHash = 0x474e34a077df58807dbe9c96d3c009b23b3c6d0cce433e59bbf5b34f823bc56c;
    
    // Depends on the number of requested values
    uint32 constant callbackGasLimit = 100000;
    
    // The default is 3, but you can set this higher.
    uint16 constant requestConfirmations = 3;
    
    // For this example, retrieve 2 random values in one request.
    uint32 constant numWords = 2;
    
    mapping(uint256 => address) public s_requestIdToAddress;
    mapping(address => uint256[]) public s_addressToRandomWords;
    
    event RandomnessRequested(uint256 requestId, address requester);
    event RandomnessFulfilled(uint256 requestId, uint256[] randomWords);
    
    constructor(uint64 subscriptionId) 
        VRFConsumerBaseV2(vrfCoordinator)
        Ownable(msg.sender)
    {
        COORDINATOR = VRFCoordinatorV2Interface(vrfCoordinator);
        s_subscriptionId = subscriptionId;
    }
    
    /**
     * @dev Request random numbers
     * @return requestId The ID of the request
     */
    function requestRandomWords() public returns (uint256 requestId) {
        // Will revert if subscription is not set and funded.
        requestId = COORDINATOR.requestRandomWords(
            keyHash,
            s_subscriptionId,
            requestConfirmations,
            callbackGasLimit,
            numWords
        );
        
        s_requestIdToAddress[requestId] = msg.sender;
        emit RandomnessRequested(requestId, msg.sender);
        
        return requestId;
    }
    
    /**
     * @dev Callback function used by VRF Coordinator
     * @param requestId The ID of the request
     * @param randomWords The random values from VRF Coordinator
     */
    function fulfillRandomWords(
        uint256 requestId,
        uint256[] memory randomWords
    ) internal override {
        address requester = s_requestIdToAddress[requestId];
        s_addressToRandomWords[requester] = randomWords;
        
        emit RandomnessFulfilled(requestId, randomWords);
    }
    
    /**
     * @dev Get random words for an address
     * @param user The address to get random words for
     * @return The array of random words
     */
    function getRandomWords(address user) public view returns (uint256[] memory) {
        return s_addressToRandomWords[user];
    }
    
    /**
     * @dev Update subscription ID
     * @param subscriptionId New subscription ID
     */
    function updateSubscriptionId(uint64 subscriptionId) public onlyOwner {
        s_subscriptionId = subscriptionId;
    }
    
    /**
     * @dev Example: Get random number in range
     * @param user Address to check
     * @param max Maximum value (exclusive)
     * @return Random number between 0 and max-1
     */
    function getRandomInRange(address user, uint256 max) public view returns (uint256) {
        uint256[] memory randomWords = s_addressToRandomWords[user];
        require(randomWords.length > 0, "No random words available");
        
        return randomWords[0] % max;
    }
}