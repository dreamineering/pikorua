// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import {IRouterClient} from "@chainlink/contracts-ccip/contracts/interfaces/IRouterClient.sol";
import {Client} from "@chainlink/contracts-ccip/contracts/libraries/Client.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title CCIPTokenSender
 * @notice Cross-Chain Interoperability Protocol (CCIP) for token transfers
 * @dev Sends tokens across chains using Chainlink CCIP
 * 
 * Features demonstrated:
 * - Cross-chain token transfers
 * - Message + token transfers
 * - Fee calculation and payment
 * - Multi-chain address management
 */
contract CCIPTokenSender is Ownable {
    using SafeERC20 for IERC20;

    ////////////////////
    // Errors         //
    ////////////////////
    error CCIPTokenSender__NotEnoughBalance(uint256 currentBalance, uint256 calculatedFees);
    error CCIPTokenSender__DestinationChainNotAllowed(uint64 destinationChainSelector);
    error CCIPTokenSender__InvalidReceiverAddress();
    error CCIPTokenSender__NoTokensToTransfer();
    error CCIPTokenSender__TransferFailed();

    ////////////////////
    // State Variables //
    ////////////////////
    IRouterClient private immutable i_router;
    IERC20 private immutable i_linkToken;

    mapping(uint64 => bool) public s_allowlistedDestinationChains;
    mapping(uint64 => mapping(address => uint256)) public s_transferredAmounts;

    ////////////////////
    // Events         //
    ////////////////////
    event TokensTransferred(
        bytes32 indexed messageId,
        uint64 indexed destinationChainSelector,
        address receiver,
        address token,
        uint256 tokenAmount,
        address feeToken,
        uint256 fees
    );

    event MessageSent(
        bytes32 indexed messageId,
        uint64 indexed destinationChainSelector,
        address receiver,
        string message,
        address feeToken,
        uint256 fees
    );

    ////////////////////
    // Modifiers      //
    ////////////////////
    modifier onlyAllowlistedChain(uint64 _destinationChainSelector) {
        if (!s_allowlistedDestinationChains[_destinationChainSelector]) {
            revert CCIPTokenSender__DestinationChainNotAllowed(_destinationChainSelector);
        }
        _;
    }

    modifier validateReceiver(address _receiver) {
        if (_receiver == address(0)) revert CCIPTokenSender__InvalidReceiverAddress();
        _;
    }

    ////////////////////
    // Functions      //
    ////////////////////
    
    /**
     * @notice Initialize the contract
     * @param _router The CCIP router address
     * @param _link The LINK token address
     */
    constructor(address _router, address _link) Ownable(msg.sender) {
        i_router = IRouterClient(_router);
        i_linkToken = IERC20(_link);
    }

    /**
     * @notice Allow a destination chain for transfers
     * @param _destinationChainSelector The chain selector
     * @param allowed Whether the chain is allowed
     */
    function allowlistDestinationChain(
        uint64 _destinationChainSelector,
        bool allowed
    ) external onlyOwner {
        s_allowlistedDestinationChains[_destinationChainSelector] = allowed;
    }

    /**
     * @notice Transfer tokens to another chain
     * @param _destinationChainSelector Target chain selector
     * @param _receiver Receiver address on destination chain
     * @param _token Token to transfer
     * @param _amount Amount to transfer
     * @return messageId The CCIP message ID
     */
    function transferTokensPayLINK(
        uint64 _destinationChainSelector,
        address _receiver,
        address _token,
        uint256 _amount
    )
        external
        onlyAllowlistedChain(_destinationChainSelector)
        validateReceiver(_receiver)
        returns (bytes32 messageId)
    {
        if (_amount == 0) revert CCIPTokenSender__NoTokensToTransfer();

        // Create token amounts array
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({
            token: _token,
            amount: _amount
        });

        // Build CCIP message
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiver),
            data: "",
            tokenAmounts: tokenAmounts,
            extraArgs: Client._argsToBytes(
                Client.EVMExtraArgsV1({gasLimit: 200_000}) // Extra gas for receiver
            ),
            feeToken: address(i_linkToken)
        });

        // Calculate fees
        uint256 fees = i_router.getFee(_destinationChainSelector, message);

        // Check LINK balance
        uint256 linkBalance = i_linkToken.balanceOf(address(this));
        if (fees > linkBalance) {
            revert CCIPTokenSender__NotEnoughBalance(linkBalance, fees);
        }

        // Approve router to spend LINK
        i_linkToken.approve(address(i_router), fees);

        // Transfer tokens from sender to this contract
        IERC20(_token).safeTransferFrom(msg.sender, address(this), _amount);

        // Approve router to spend tokens
        IERC20(_token).approve(address(i_router), _amount);

        // Send message through CCIP
        messageId = i_router.ccipSend(_destinationChainSelector, message);

        // Update tracking
        s_transferredAmounts[_destinationChainSelector][_token] += _amount;

        emit TokensTransferred(
            messageId,
            _destinationChainSelector,
            _receiver,
            _token,
            _amount,
            address(i_linkToken),
            fees
        );

        return messageId;
    }

    /**
     * @notice Transfer tokens paying native gas
     * @dev Alternative to LINK payment
     */
    function transferTokensPayNative(
        uint64 _destinationChainSelector,
        address _receiver,
        address _token,
        uint256 _amount
    )
        external
        payable
        onlyAllowlistedChain(_destinationChainSelector)
        validateReceiver(_receiver)
        returns (bytes32 messageId)
    {
        if (_amount == 0) revert CCIPTokenSender__NoTokensToTransfer();

        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({
            token: _token,
            amount: _amount
        });

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiver),
            data: "",
            tokenAmounts: tokenAmounts,
            extraArgs: Client._argsToBytes(
                Client.EVMExtraArgsV1({gasLimit: 200_000})
            ),
            feeToken: address(0) // Pay in native
        });

        uint256 fees = i_router.getFee(_destinationChainSelector, message);
        if (msg.value < fees) {
            revert CCIPTokenSender__NotEnoughBalance(msg.value, fees);
        }

        IERC20(_token).safeTransferFrom(msg.sender, address(this), _amount);
        IERC20(_token).approve(address(i_router), _amount);

        messageId = i_router.ccipSend{value: fees}(_destinationChainSelector, message);

        // Refund excess native tokens
        uint256 excess = msg.value - fees;
        if (excess > 0) {
            (bool success,) = msg.sender.call{value: excess}("");
            if (!success) revert CCIPTokenSender__TransferFailed();
        }

        emit TokensTransferred(
            messageId,
            _destinationChainSelector,
            _receiver,
            _token,
            _amount,
            address(0),
            fees
        );

        return messageId;
    }

    /**
     * @notice Send message with tokens
     * @param _destinationChainSelector Target chain
     * @param _receiver Receiver address
     * @param _message Message to send
     * @param _token Token address
     * @param _amount Token amount
     */
    function sendMessageAndTokens(
        uint64 _destinationChainSelector,
        address _receiver,
        string calldata _message,
        address _token,
        uint256 _amount
    )
        external
        onlyAllowlistedChain(_destinationChainSelector)
        validateReceiver(_receiver)
        returns (bytes32 messageId)
    {
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({
            token: _token,
            amount: _amount
        });

        Client.EVM2AnyMessage memory ccipMessage = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiver),
            data: abi.encode(_message),
            tokenAmounts: tokenAmounts,
            extraArgs: Client._argsToBytes(
                Client.EVMExtraArgsV1({gasLimit: 300_000})
            ),
            feeToken: address(i_linkToken)
        });

        uint256 fees = i_router.getFee(_destinationChainSelector, ccipMessage);
        
        if (fees > i_linkToken.balanceOf(address(this))) {
            revert CCIPTokenSender__NotEnoughBalance(i_linkToken.balanceOf(address(this)), fees);
        }

        i_linkToken.approve(address(i_router), fees);
        IERC20(_token).safeTransferFrom(msg.sender, address(this), _amount);
        IERC20(_token).approve(address(i_router), _amount);

        messageId = i_router.ccipSend(_destinationChainSelector, ccipMessage);

        emit MessageSent(
            messageId,
            _destinationChainSelector,
            _receiver,
            _message,
            address(i_linkToken),
            fees
        );

        return messageId;
    }

    ////////////////////
    // View Functions //
    ////////////////////

    /**
     * @notice Calculate message fees
     * @param _destinationChainSelector Target chain
     * @param _receiver Receiver address
     * @param _token Token to transfer
     * @param _amount Amount to transfer
     * @param _payInLink Whether paying in LINK or native
     */
    function calculateFee(
        uint64 _destinationChainSelector,
        address _receiver,
        address _token,
        uint256 _amount,
        bool _payInLink
    ) external view returns (uint256) {
        Client.EVMTokenAmount[] memory tokenAmounts = new Client.EVMTokenAmount[](1);
        tokenAmounts[0] = Client.EVMTokenAmount({
            token: _token,
            amount: _amount
        });

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(_receiver),
            data: "",
            tokenAmounts: tokenAmounts,
            extraArgs: Client._argsToBytes(
                Client.EVMExtraArgsV1({gasLimit: 200_000})
            ),
            feeToken: _payInLink ? address(i_linkToken) : address(0)
        });

        return i_router.getFee(_destinationChainSelector, message);
    }

    /**
     * @notice Get total transferred amount for a token on a chain
     */
    function getTransferredAmount(
        uint64 _chainSelector,
        address _token
    ) external view returns (uint256) {
        return s_transferredAmounts[_chainSelector][_token];
    }

    /**
     * @notice Withdraw stuck tokens
     * @dev Emergency function
     */
    function withdrawToken(
        address _token,
        address _to,
        uint256 _amount
    ) external onlyOwner {
        IERC20(_token).safeTransfer(_to, _amount);
    }

    receive() external payable {}
}

/**
 * CCIP Setup & Best Practices:
 * 
 * 1. Deployment:
 *    - Deploy on source chain
 *    - Allowlist destination chains
 *    - Fund with LINK for fees
 * 
 * 2. Supported Networks:
 *    - Ethereum ↔ Polygon
 *    - Ethereum ↔ Avalanche
 *    - Ethereum ↔ Arbitrum
 *    - And more...
 * 
 * 3. Fee Management:
 *    - Always calculate fees before sending
 *    - Consider fee fluctuations
 *    - Implement fee limits
 * 
 * 4. Security:
 *    - Validate destination chains
 *    - Check token allowances
 *    - Handle failed messages
 * 
 * 5. Lane Support:
 *    - Check supported tokens per lane
 *    - Verify lane availability
 *    - Monitor lane status
 */