// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../contracts/depin/DeviceRegistry.sol";

contract DeployDeviceRegistry is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        vm.startBroadcast(deployerPrivateKey);
        
        DeviceRegistry registry = new DeviceRegistry();
        
        console.log("DeviceRegistry deployed at:", address(registry));
        console.log("Deploy timestamp:", block.timestamp);
        console.log("Deployer address:", msg.sender);
        
        vm.stopBroadcast();
    }
    
    // Helper function to deploy and setup for testing
    function deployForTesting() external returns (address) {
        vm.startBroadcast();
        
        DeviceRegistry registry = new DeviceRegistry();
        
        // Register a test device
        registry.grantRole(registry.DEVICE_ADMIN_ROLE(), msg.sender);
        
        uint256 deviceId = registry.registerDevice(
            msg.sender,
            "temperature_sensor",
            "QmTestIPFSHash123"
        );
        
        console.log("Test device registered with ID:", deviceId);
        
        vm.stopBroadcast();
        
        return address(registry);
    }
}