// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {FunctionsClient} from "@chainlink/contracts/src/v0.8/functions/v1_0_0/FunctionsClient.sol";
import {ConfirmedOwner} from "@chainlink/contracts/src/v0.8/shared/access/ConfirmedOwner.sol";
import {FunctionsRequest} from "@chainlink/contracts/src/v0.8/functions/v1_0_0/libraries/FunctionsRequest.sol";

/**
 * @title FunctionsConsumer
 * @dev Chainlink Functions consumer for off-chain computation
 * Perfect for DePIN data processing, AI inference, complex calculations
 */
contract FunctionsConsumer is FunctionsClient, ConfirmedOwner {
    using FunctionsRequest for FunctionsRequest.Request;
    
    bytes32 public s_lastRequestId;
    bytes public s_lastResponse;
    bytes public s_lastError;
    
    mapping(bytes32 => address) public s_requestIdToAddress;
    mapping(address => bytes) public s_addressToResponse;
    
    event RequestSent(bytes32 indexed requestId, address indexed requester);
    event RequestFulfilled(bytes32 indexed requestId, bytes response, bytes err);
    
    // Sepolia router address
    address constant router = 0xb83E47C2bC239B3bf370bc41e1459A34b41238D0;
    
    // JavaScript source code for Chainlink Functions
    string public source = 
        "const deviceId = args[0];"
        "const apiResponse = await Functions.makeHttpRequest({"
        "  url: `https://api.example.com/device/${deviceId}/status`"
        "});"
        "if (apiResponse.error) {"
        "  throw Error('Request failed');"
        "}"
        "const { temperature, humidity, active } = apiResponse.data;"
        "return Functions.encodeUint256(temperature);";
    
    uint32 gasLimit = 300000;
    bytes32 donID = 0x66756e2d657468657265756d2d7365706f6c69612d3100000000000000000000;
    
    constructor() FunctionsClient(router) ConfirmedOwner(msg.sender) {}
    
    /**
     * @dev Send request to Chainlink Functions
     * @param encryptedSecretsUrls Encrypted secrets if needed
     * @param args Arguments for the JavaScript function
     * @param subscriptionId Chainlink Functions subscription ID
     */
    function sendRequest(
        bytes memory encryptedSecretsUrls,
        string[] memory args,
        uint64 subscriptionId
    ) external returns (bytes32 requestId) {
        FunctionsRequest.Request memory req;
        req.initializeRequestForInlineJavaScript(source);
        
        if (encryptedSecretsUrls.length > 0) {
            req.addSecretsReference(encryptedSecretsUrls);
        }
        
        if (args.length > 0) {
            req.setArgs(args);
        }
        
        requestId = _sendRequest(
            req.encodeCBOR(),
            subscriptionId,
            gasLimit,
            donID
        );
        
        s_lastRequestId = requestId;
        s_requestIdToAddress[requestId] = msg.sender;
        
        emit RequestSent(requestId, msg.sender);
        return requestId;
    }
    
    /**
     * @dev Fulfill request callback
     */
    function fulfillRequest(
        bytes32 requestId,
        bytes memory response,
        bytes memory err
    ) internal override {
        s_lastResponse = response;
        s_lastError = err;
        
        address requester = s_requestIdToAddress[requestId];
        if (requester != address(0)) {
            s_addressToResponse[requester] = response;
        }
        
        emit RequestFulfilled(requestId, response, err);
    }
    
    /**
     * @dev Update JavaScript source code
     */
    function updateSource(string memory _source) external onlyOwner {
        source = _source;
    }
    
    /**
     * @dev Get response for an address
     */
    function getResponse(address user) external view returns (bytes memory) {
        return s_addressToResponse[user];
    }
    
    /**
     * @dev Decode uint256 response
     */
    function getDecodedResponse(address user) external view returns (uint256) {
        bytes memory response = s_addressToResponse[user];
        require(response.length > 0, "No response");
        return abi.decode(response, (uint256));
    }
}