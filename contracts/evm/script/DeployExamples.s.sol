// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Script.sol";
import "../contracts/examples/01-BasicToken.sol";
import "../contracts/examples/02-NFTCollection.sol";
import "../contracts/examples/04-AIAgentWallet.sol";
import "../contracts/examples/05-SimpleAMM.sol";
import "../contracts/examples/06-Stablecoin.sol";
import "../contracts/examples/07-GovernanceDAO.sol";
import "@openzeppelin/contracts/governance/TimelockController.sol";

/**
 * @title DeployExamples
 * @dev Deployment script for all learning examples
 * 
 * Usage:
 * forge script script/DeployExamples.s.sol:DeployExamples \
 *   --rpc-url $RPC_URL \
 *   --private-key $PRIVATE_KEY \
 *   --broadcast \
 *   --verify
 */
contract DeployExamples is Script {
    // Deployment addresses
    address public deployer;
    
    // Deployed contracts
    BasicToken public basicToken;
    NFTCollection public nftCollection;
    AIAgentWallet public aiWallet;
    SimpleAMM public amm;
    Stablecoin public stablecoin;
    GovernanceToken public govToken;
    TimelockController public timelock;
    GovernanceDAO public dao;
    
    // Configuration
    string constant BASE_URI = "https://ipfs.io/ipfs/";
    address constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419; // Mainnet
    
    function run() public {
        // Get deployer
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        deployer = vm.addr(deployerPrivateKey);
        
        console.log("Deploying from:", deployer);
        console.log("Chain ID:", block.chainid);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy examples in learning order
        deployBasicToken();
        deployNFTCollection();
        deployAIWallet();
        deployAMM();
        deployStablecoin();
        deployGovernance();
        
        vm.stopBroadcast();
        
        // Log all deployed addresses
        logDeployments();
    }
    
    function deployBasicToken() internal {
        console.log("\n=== Deploying BasicToken ===");
        
        basicToken = new BasicToken(
            "StackMates Token",
            "STACK"
        );
        
        console.log("BasicToken deployed:", address(basicToken));
    }
    
    function deployNFTCollection() internal {
        console.log("\n=== Deploying NFTCollection ===");
        
        nftCollection = new NFTCollection(
            "StackMates NFT",
            "SMNFT",
            BASE_URI,
            deployer // revenue recipient
        );
        
        console.log("NFTCollection deployed:", address(nftCollection));
    }
    
    function deployAIWallet() internal {
        console.log("\n=== Deploying AIAgentWallet ===");
        
        address[] memory guardians = new address[](2);
        guardians[0] = deployer;
        guardians[1] = address(0x1234); // Example guardian
        
        aiWallet = new AIAgentWallet(
            address(0xA11CE), // AI agent address placeholder
            guardians,
            1 ether,       // daily limit
            0.1 ether      // tx limit
        );
        
        console.log("AIAgentWallet deployed:", address(aiWallet));
    }
    
    function deployAMM() internal {
        console.log("\n=== Deploying SimpleAMM ===");
        
        // Create two tokens for the AMM
        BasicToken tokenA = new BasicToken("Token A", "TKA");
        BasicToken tokenB = new BasicToken("Token B", "TKB");
        
        amm = new SimpleAMM(
            address(tokenA),
            address(tokenB),
            "StackMates LP",
            "SMLP"
        );
        
        console.log("SimpleAMM deployed:", address(amm));
        console.log("Token A:", address(tokenA));
        console.log("Token B:", address(tokenB));
        
        // Add initial liquidity
        uint256 amountA = 1000 * 10**18;
        uint256 amountB = 1000 * 10**18;
        
        tokenA.approve(address(amm), amountA);
        tokenB.approve(address(amm), amountB);
        
        amm.addLiquidity(
            amountA,
            amountB,
            amountA,
            amountB,
            deployer,
            block.timestamp + 3600
        );
        
        console.log("Initial liquidity added");
    }
    
    function deployStablecoin() internal {
        console.log("\n=== Deploying Stablecoin ===");
        
        // Use appropriate price feed based on network
        address priceFeed = block.chainid == 1 ? 
            ETH_USD_FEED : // Mainnet
            address(0x694AA1769357215DE4FAC081bf1f309aDC325306); // Sepolia
        
        stablecoin = new Stablecoin(
            "StackMates USD",
            "smUSD",
            priceFeed
        );
        
        console.log("Stablecoin deployed:", address(stablecoin));
    }
    
    function deployGovernance() internal {
        console.log("\n=== Deploying Governance ===");
        
        // Deploy governance token
        govToken = new GovernanceToken(
            "StackMates Governance",
            "SMGOV",
            1_000_000 * 10**18 // 1M tokens
        );
        
        // Deploy timelock
        address[] memory proposers = new address[](1);
        address[] memory executors = new address[](1);
        proposers[0] = address(0); // Anyone can propose through governor
        executors[0] = address(0); // Anyone can execute
        
        timelock = new TimelockController(
            2 days,     // min delay
            proposers,
            executors,
            deployer    // admin
        );
        
        // Deploy DAO
        address[] memory guardians = new address[](3);
        guardians[0] = deployer;
        guardians[1] = address(0x1111);
        guardians[2] = address(0x2222);
        
        dao = new GovernanceDAO(
            govToken,
            timelock,
            guardians
        );
        
        // Setup roles
        bytes32 proposerRole = timelock.PROPOSER_ROLE();
        bytes32 executorRole = timelock.EXECUTOR_ROLE();
        bytes32 adminRole = timelock.DEFAULT_ADMIN_ROLE();
        
        timelock.grantRole(proposerRole, address(dao));
        timelock.grantRole(executorRole, address(dao));
        timelock.revokeRole(adminRole, deployer);
        
        console.log("Governance deployed:");
        console.log("- Token:", address(govToken));
        console.log("- Timelock:", address(timelock));
        console.log("- DAO:", address(dao));
    }
    
    function logDeployments() internal view {
        console.log("\n=== Deployment Summary ===");
        console.log("BasicToken:", address(basicToken));
        console.log("NFTCollection:", address(nftCollection));
        console.log("AIAgentWallet:", address(aiWallet));
        console.log("SimpleAMM:", address(amm));
        console.log("Stablecoin:", address(stablecoin));
        console.log("GovernanceDAO:", address(dao));
        
        // Calculate total gas used
        console.log("\nDeployment complete!");
    }
}

/**
 * Deployment Notes:
 * 1. Ensure .env has PRIVATE_KEY and RPC_URL
 * 2. Fund deployer with enough ETH for gas
 * 3. Verify contracts after deployment
 * 4. Save deployment addresses
 * 
 * Network-specific configurations:
 * - Mainnet: Use mainnet oracle addresses
 * - Testnet: Use testnet faucets and oracles
 * - Local: Deploy mock oracles
 */