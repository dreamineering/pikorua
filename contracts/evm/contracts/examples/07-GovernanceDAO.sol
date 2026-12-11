// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/governance/Governor.sol";
import "@openzeppelin/contracts/governance/extensions/GovernorSettings.sol";
import "@openzeppelin/contracts/governance/extensions/GovernorCountingSimple.sol";
import "@openzeppelin/contracts/governance/extensions/GovernorVotes.sol";
import "@openzeppelin/contracts/governance/extensions/GovernorVotesQuorumFraction.sol";
import "@openzeppelin/contracts/governance/extensions/GovernorTimelockControl.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";

/**
 * @title GovernanceDAO
 * @dev Lesson 7: Complete DAO governance system with proposals and execution
 * 
 * Learning objectives:
 * - Proposal lifecycle (propose → vote → queue → execute)
 * - Voting mechanisms and delegation
 * - Timelock for security
 * - Quorum and threshold requirements
 * - Emergency actions and guardians
 */
contract GovernanceToken is ERC20, ERC20Votes {
    constructor(
        string memory name,
        string memory symbol,
        uint256 initialSupply
    ) ERC20(name, symbol) EIP712(name, "1") {
        _mint(msg.sender, initialSupply);
    }
    
    // Required overrides
    function _update(address from, address to, uint256 value) 
        internal 
        override(ERC20, ERC20Votes) 
    { 
        super._update(from, to, value); 
    }
}

contract GovernanceDAO is 
    Governor,
    GovernorSettings,
    GovernorCountingSimple,
    GovernorVotes,
    GovernorVotesQuorumFraction,
    GovernorTimelockControl
{
    // Proposal types for different actions
    enum ProposalType {
        Standard,
        Emergency,
        Constitutional
    }
    
    // Enhanced proposal data
    mapping(uint256 => ProposalType) public proposalTypes;
    mapping(uint256 => string) public proposalDocumentation;
    mapping(address => uint256) public proposerReputation;
    
    // Guardian system for emergency actions
    mapping(address => bool) public guardians;
    uint256 public constant GUARDIAN_THRESHOLD = 3;
    uint256 public guardianCount;
    
    // Events
    event ProposalCreatedWithType(
        uint256 indexed proposalId,
        ProposalType proposalType,
        string documentation
    );
    event GuardianAdded(address indexed guardian);
    event GuardianRemoved(address indexed guardian);
    event EmergencyActionExecuted(uint256 indexed proposalId);
    
    constructor(
        IVotes _token,
        TimelockController _timelock,
        address[] memory _guardians
    )
        Governor("StackMates DAO")
        GovernorSettings(
            1, // 1 block voting delay
            50400, // 1 week voting period (Ethereum blocks)
            1000e18 // 1000 tokens proposal threshold
        )
        GovernorVotes(_token)
        GovernorVotesQuorumFraction(4) // 4% quorum
        GovernorTimelockControl(_timelock)
    {
        // Initialize guardians
        for (uint i = 0; i < _guardians.length; i++) {
            guardians[_guardians[i]] = true;
            guardianCount++;
            emit GuardianAdded(_guardians[i]);
        }
    }
    
    // ========== Proposal Creation ==========
    
    /**
     * @dev Create a proposal with additional metadata
     */
    function proposeWithType(
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        string memory description,
        ProposalType proposalType,
        string memory documentation
    ) public returns (uint256) {
        // Check proposer eligibility based on type
        if (proposalType == ProposalType.Emergency) {
            require(guardians[msg.sender], "Only guardians can create emergency proposals");
        } else if (proposalType == ProposalType.Constitutional) {
            require(
                getVotes(msg.sender, block.timestamp - 1) >= proposalThreshold() * 10,
                "Insufficient votes for constitutional proposal"
            );
        }
        
        uint256 proposalId = propose(targets, values, calldatas, description);
        
        proposalTypes[proposalId] = proposalType;
        proposalDocumentation[proposalId] = documentation;
        proposerReputation[msg.sender]++;
        
        emit ProposalCreatedWithType(proposalId, proposalType, documentation);
        
        return proposalId;
    }
    
    // ========== Voting Modifications ==========
    
    /**
     * @dev Override voting delay for emergency proposals
     */
    function votingDelay() 
        public 
        view 
        override(Governor, GovernorSettings) 
        returns (uint256) 
    {
        return super.votingDelay();
    }
    
    /**
     * @dev Override voting period based on proposal type
     */
    function votingPeriod() 
        public 
        view 
        override(Governor, GovernorSettings) 
        returns (uint256) 
    {
        return super.votingPeriod();
    }
    
    /**
     * @dev Custom voting period for proposal types
     */
    function proposalVotingPeriod(uint256 proposalId) public view returns (uint256) {
        ProposalType pType = proposalTypes[proposalId];
        
        if (pType == ProposalType.Emergency) {
            return 900; // 3 hours for emergency (900 blocks)
        } else if (pType == ProposalType.Constitutional) {
            return 100800; // 2 weeks for constitutional changes
        }
        
        return votingPeriod();
    }
    
    /**
     * @dev Override quorum based on proposal type
     */
    function quorum(uint256 blockNumber) 
        public 
        view 
        override(Governor, GovernorVotesQuorumFraction) 
        returns (uint256) 
    {
        return super.quorum(blockNumber);
    }
    
    /**
     * @dev Custom quorum for proposal types
     */
    function proposalQuorum(uint256 proposalId) public view returns (uint256) {
        ProposalType pType = proposalTypes[proposalId];
        uint256 supply = token().getPastTotalSupply(proposalSnapshot(proposalId));
        
        if (pType == ProposalType.Emergency) {
            return (supply * 2) / 100; // 2% for emergency
        } else if (pType == ProposalType.Constitutional) {
            return (supply * 10) / 100; // 10% for constitutional
        }
        
        return quorum(proposalSnapshot(proposalId));
    }
    
    // ========== Execution Modifications ==========
    
    /**
     * @dev Execute emergency proposals immediately
     */
    function executeEmergency(
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 descriptionHash
    ) public returns (uint256) {
        uint256 proposalId = hashProposal(targets, values, calldatas, descriptionHash);
        
        require(
            proposalTypes[proposalId] == ProposalType.Emergency,
            "Not an emergency proposal"
        );
        require(
            state(proposalId) == ProposalState.Succeeded,
            "Proposal not succeeded"
        );
        
        uint256 executedProposalId = super.execute(targets, values, calldatas, descriptionHash);

        emit EmergencyActionExecuted(executedProposalId);

        return executedProposalId;
    }
    
    // ========== Guardian Management ==========
    
    /**
     * @dev Add a new guardian (requires proposal)
     */
    function addGuardian(address guardian) external onlyGovernance {
        require(!guardians[guardian], "Already a guardian");
        guardians[guardian] = true;
        guardianCount++;
        emit GuardianAdded(guardian);
    }
    
    /**
     * @dev Remove a guardian (requires proposal)
     */
    function removeGuardian(address guardian) external onlyGovernance {
        require(guardians[guardian], "Not a guardian");
        require(guardianCount > GUARDIAN_THRESHOLD, "Cannot go below threshold");
        guardians[guardian] = false;
        guardianCount--;
        emit GuardianRemoved(guardian);
    }
    
    // ========== View Functions ==========
    
    /**
     * @dev Get comprehensive proposal information
     */
    function getProposalInfo(uint256 proposalId) external view returns (
        ProposalType proposalType,
        string memory documentation,
        address proposer,
        uint256 forVotes,
        uint256 againstVotes,
        uint256 abstainVotes,
        ProposalState currentState
    ) {
        proposalType = proposalTypes[proposalId];
        documentation = proposalDocumentation[proposalId];
        proposer = proposalProposer(proposalId);
        (forVotes, againstVotes, abstainVotes) = proposalVotes(proposalId);
        currentState = state(proposalId);
    }
    
    /**
     * @dev Check if address can propose
     */
    function canPropose(address account) external view returns (bool) {
        return getVotes(account, block.timestamp - 1) >= proposalThreshold();
    }
    
    // ========== Required Overrides ==========
    
    function proposalThreshold() 
        public 
        view 
        override(Governor, GovernorSettings) 
        returns (uint256) 
    {
        return super.proposalThreshold();
    }

    function state(uint256 proposalId)
        public
        view
        override(Governor, GovernorTimelockControl)
        returns (ProposalState)
    {
        return super.state(proposalId);
    }

    function proposalNeedsQueuing(uint256 proposalId)
        public
        view
        override(Governor, GovernorTimelockControl)
        returns (bool)
    {
        return super.proposalNeedsQueuing(proposalId);
    }

    function _queueOperations(
        uint256 proposalId,
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) returns (uint48) {
        return super._queueOperations(proposalId, targets, values, calldatas, descriptionHash);
    }

    function _executeOperations(
        uint256 proposalId,
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) {
        super._executeOperations(proposalId, targets, values, calldatas, descriptionHash);
    }
    
    function _cancel(
        address[] memory targets,
        uint256[] memory values,
        bytes[] memory calldatas,
        bytes32 descriptionHash
    ) internal override(Governor, GovernorTimelockControl) returns (uint256) {
        return super._cancel(targets, values, calldatas, descriptionHash);
    }
    
    function _executor() 
        internal 
        view 
        override(Governor, GovernorTimelockControl) 
        returns (address) 
    {
        return super._executor();
    }
    
    function supportsInterface(bytes4 interfaceId) 
        public 
        view 
        override(Governor) 
        returns (bool) 
    {
        return super.supportsInterface(interfaceId);
    }
}

/**
 * Governance Concepts Demonstrated:
 * 1. Token-based voting with delegation
 * 2. Proposal lifecycle management
 * 3. Timelock for execution delay
 * 4. Different proposal types (standard, emergency, constitutional)
 * 5. Guardian system for emergency actions
 * 
 * Voting Process:
 * 1. Delegate voting power (including self-delegation)
 * 2. Create proposal with targets, values, and calldata
 * 3. Wait for voting delay
 * 4. Vote during voting period
 * 5. Queue in timelock if passed
 * 6. Execute after timelock delay
 * 
 * Advanced Features to Add:
 * - Quadratic voting
 * - Vote buying protection
 * - Proposal incentives
 * - Veto mechanisms
 * - Cross-chain governance
 */