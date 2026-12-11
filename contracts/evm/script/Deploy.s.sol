// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Script.sol";
import "../contracts/StackmatesToken.sol";
import "../contracts/chainlink/TokenPriceFeed.sol";
import "../contracts/depin/DeviceRegistry.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        
        // Deploy StackmatesToken
        StackmatesToken token = new StackmatesToken();
        console.log("StackmatesToken deployed at:", address(token));
        
        // Deploy TokenPriceFeed
        TokenPriceFeed priceFeed = new TokenPriceFeed();
        console.log("TokenPriceFeed deployed at:", address(priceFeed));
        
        // Deploy DeviceRegistry
        DeviceRegistry deviceRegistry = new DeviceRegistry();
        console.log("DeviceRegistry deployed at:", address(deviceRegistry));
        
        vm.stopBroadcast();
    }
}