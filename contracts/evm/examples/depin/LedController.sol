// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "../../contracts/depin/DeviceRegistry.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title LedController
 * @dev DePIN LED control contract for cross-chain comparison
 * Matches functionality with Solana and Sui implementations
 */
contract LedController is Pausable {
    DeviceRegistry public immutable deviceRegistry;
    
    struct LedState {
        bool isOn;
        uint8 brightness; // 0-255
        uint8 red;       // RGB values
        uint8 green;
        uint8 blue;
        uint256 lastUpdated;
    }
    
    mapping(uint256 => LedState) public ledStates;
    
    event LedToggled(uint256 indexed deviceId, bool isOn);
    event LedBrightnessChanged(uint256 indexed deviceId, uint8 brightness);
    event LedColorChanged(uint256 indexed deviceId, uint8 red, uint8 green, uint8 blue);
    
    error DeviceNotActive();
    error NotDeviceOwner();
    error InvalidBrightness();
    
    modifier onlyActiveDevice(uint256 deviceId) {
        (,, bool isActive,,) = deviceRegistry.devices(deviceId);
        if (!isActive) revert DeviceNotActive();
        _;
    }
    
    modifier onlyDeviceOwner(uint256 deviceId) {
        (, address owner,,,) = deviceRegistry.devices(deviceId);
        if (owner != msg.sender) revert NotDeviceOwner();
        _;
    }
    
    constructor(address _deviceRegistry) {
        deviceRegistry = DeviceRegistry(_deviceRegistry);
    }
    
    /**
     * @dev Toggle LED on/off
     * Gas cost: ~50,000 gas
     */
    function toggleLed(uint256 deviceId) 
        external 
        whenNotPaused
        onlyActiveDevice(deviceId)
        onlyDeviceOwner(deviceId)
    {
        ledStates[deviceId].isOn = !ledStates[deviceId].isOn;
        ledStates[deviceId].lastUpdated = block.timestamp;
        
        emit LedToggled(deviceId, ledStates[deviceId].isOn);
    }
    
    /**
     * @dev Set LED brightness
     * Gas cost: ~45,000 gas
     */
    function setBrightness(uint256 deviceId, uint8 brightness)
        external
        whenNotPaused
        onlyActiveDevice(deviceId)
        onlyDeviceOwner(deviceId)
    {
        ledStates[deviceId].brightness = brightness;
        ledStates[deviceId].lastUpdated = block.timestamp;
        
        emit LedBrightnessChanged(deviceId, brightness);
    }
    
    /**
     * @dev Set LED RGB color
     * Gas cost: ~55,000 gas
     */
    function setColor(uint256 deviceId, uint8 red, uint8 green, uint8 blue)
        external
        whenNotPaused
        onlyActiveDevice(deviceId)
        onlyDeviceOwner(deviceId)
    {
        LedState storage led = ledStates[deviceId];
        led.red = red;
        led.green = green;
        led.blue = blue;
        led.lastUpdated = block.timestamp;
        
        emit LedColorChanged(deviceId, red, green, blue);
    }
    
    /**
     * @dev Get full LED state
     */
    function getLedState(uint256 deviceId) 
        external 
        view 
        returns (LedState memory) 
    {
        return ledStates[deviceId];
    }
    
    /**
     * @dev Batch update multiple LEDs (gas optimization)
     * Gas cost: ~40,000 + 20,000 per LED
     */
    function batchToggle(uint256[] calldata deviceIds, bool[] calldata states)
        external
        whenNotPaused
    {
        require(deviceIds.length == states.length, "Length mismatch");
        
        for (uint i = 0; i < deviceIds.length; i++) {
            uint256 deviceId = deviceIds[i];
            
            // Check ownership and active status
            (, address owner, bool isActive,,) = deviceRegistry.devices(deviceId);
            require(owner == msg.sender && isActive, "Invalid device");
            
            ledStates[deviceId].isOn = states[i];
            ledStates[deviceId].lastUpdated = block.timestamp;
            
            emit LedToggled(deviceId, states[i]);
        }
    }
    
    /**
     * @dev Emergency pause (admin only)
     */
    function pause() external {
        require(deviceRegistry.hasRole(deviceRegistry.DEVICE_ADMIN_ROLE(), msg.sender), "Not admin");
        _pause();
    }
    
    function unpause() external {
        require(deviceRegistry.hasRole(deviceRegistry.DEVICE_ADMIN_ROLE(), msg.sender), "Not admin");
        _unpause();
    }
}