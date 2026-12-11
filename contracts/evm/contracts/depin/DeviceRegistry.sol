// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title DeviceRegistry
 * @dev DePIN device registry for IoT device management
 * Compatible with scaffold-depin experiments
 */
contract DeviceRegistry is AccessControl {
    
    bytes32 public constant DEVICE_ADMIN_ROLE = keccak256("DEVICE_ADMIN_ROLE");
    bytes32 public constant DEVICE_ROLE = keccak256("DEVICE_ROLE");
    
    struct Device {
        string deviceType;
        address owner;
        bool isActive;
        uint256 lastSeen;
        string metadata; // IPFS hash for device details
    }
    
    uint256 private _deviceIdCounter;
    mapping(uint256 => Device) public devices;
    mapping(address => uint256[]) public ownerDevices;
    
    event DeviceRegistered(uint256 indexed deviceId, address indexed owner, string deviceType);
    event DeviceUpdated(uint256 indexed deviceId, uint256 lastSeen);
    event DeviceDeactivated(uint256 indexed deviceId);
    event DeviceReactivated(uint256 indexed deviceId);
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(DEVICE_ADMIN_ROLE, msg.sender);
    }
    
    /**
     * @dev Register a new device
     */
    function registerDevice(
        address deviceAddress,
        string memory deviceType,
        string memory metadata
    ) public onlyRole(DEVICE_ADMIN_ROLE) returns (uint256) {
        uint256 deviceId = _deviceIdCounter;
        _deviceIdCounter += 1;
        
        devices[deviceId] = Device({
            deviceType: deviceType,
            owner: deviceAddress,
            isActive: true,
            lastSeen: block.timestamp,
            metadata: metadata
        });
        
        ownerDevices[deviceAddress].push(deviceId);
        _grantRole(DEVICE_ROLE, deviceAddress);
        
        emit DeviceRegistered(deviceId, deviceAddress, deviceType);
        return deviceId;
    }
    
    /**
     * @dev Update device heartbeat
     */
    function updateHeartbeat(uint256 deviceId) public {
        require(devices[deviceId].owner == msg.sender, "Not device owner");
        require(devices[deviceId].isActive, "Device not active");
        
        devices[deviceId].lastSeen = block.timestamp;
        emit DeviceUpdated(deviceId, block.timestamp);
    }
    
    /**
     * @dev Deactivate a device
     */
    function deactivateDevice(uint256 deviceId) public onlyRole(DEVICE_ADMIN_ROLE) {
        require(devices[deviceId].isActive, "Device already inactive");
        
        devices[deviceId].isActive = false;
        _revokeRole(DEVICE_ROLE, devices[deviceId].owner);
        
        emit DeviceDeactivated(deviceId);
    }
    
    /**
     * @dev Reactivate a device
     */
    function reactivateDevice(uint256 deviceId) public onlyRole(DEVICE_ADMIN_ROLE) {
        require(!devices[deviceId].isActive, "Device already active");
        
        devices[deviceId].isActive = true;
        _grantRole(DEVICE_ROLE, devices[deviceId].owner);
        
        emit DeviceReactivated(deviceId);
    }
    
    /**
     * @dev Get devices owned by an address
     */
    function getOwnerDevices(address owner) public view returns (uint256[] memory) {
        return ownerDevices[owner];
    }
    
    /**
     * @dev Check if device is online (seen within last hour)
     */
    function isDeviceOnline(uint256 deviceId) public view returns (bool) {
        return devices[deviceId].isActive && 
               (block.timestamp - devices[deviceId].lastSeen) <= 3600;
    }
}