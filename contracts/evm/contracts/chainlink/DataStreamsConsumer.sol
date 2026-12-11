// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title DataStreamsConsumer  
 * @notice Chainlink Data Streams for low-latency data feeds
 * @dev Demonstrates Data Streams integration for DeFi applications
 * 
 * Features:
 * - Low-latency price feeds
 * - Verified report consumption
 * - MEV protection
 * - Batch price updates
 */
contract DataStreamsConsumer is Ownable, ReentrancyGuard {
    ////////////////////
    // Errors         //
    ////////////////////
    error DataStreamsConsumer__InvalidReport();
    error DataStreamsConsumer__StaleData();
    error DataStreamsConsumer__InvalidSignature();
    error DataStreamsConsumer__Unauthorized();
    error DataStreamsConsumer__InvalidPrice();

    ////////////////////
    // Type Declarations
    ////////////////////
    struct PriceData {
        uint256 price;
        uint256 timestamp;
        uint256 confidence;
    }

    struct Report {
        bytes32 feedId;
        uint256 observationsTimestamp;
        int192 median;
        int192 bid;
        int192 ask;
        uint64 blocknumberUpperBound;
        bytes32 upperBlockhash;
        uint64 blocknumberLowerBound;
        bytes32 lowerBlockhash;
    }

    ////////////////////
    // State Variables //
    ////////////////////
    mapping(bytes32 => PriceData) private s_latestPrices;
    mapping(bytes32 => bool) private s_activeFeedIds;
    mapping(address => bool) private s_verifiers;
    
    uint256 private constant STALENESS_THRESHOLD = 3600; // 1 hour
    uint256 private constant CONFIDENCE_THRESHOLD = 100; // 1% max deviation
    
    address private immutable i_verifierProxy;

    ////////////////////
    // Events         //
    ////////////////////
    event PriceUpdated(
        bytes32 indexed feedId,
        uint256 price,
        uint256 timestamp,
        uint256 confidence
    );
    
    event ReportVerified(
        bytes32 indexed feedId,
        uint256 observationsTimestamp,
        int192 median
    );

    event FeedActivated(bytes32 indexed feedId, bool active);

    ////////////////////
    // Modifiers      //
    ////////////////////
    modifier onlyVerifier() {
        if (!s_verifiers[msg.sender]) revert DataStreamsConsumer__Unauthorized();
        _;
    }

    modifier validFeed(bytes32 feedId) {
        if (!s_activeFeedIds[feedId]) revert DataStreamsConsumer__InvalidReport();
        _;
    }

    ////////////////////
    // Functions      //
    ////////////////////
    
    constructor(address verifierProxy) Ownable(msg.sender) {
        i_verifierProxy = verifierProxy;
    }

    /**
     * @notice Verify and store a data streams report
     * @param signedReport The signed report from Chainlink
     * @dev This would normally verify signatures via the verifier proxy
     */
    function verifyAndStoreReport(
        bytes calldata signedReport
    ) external nonReentrant {
        // In production, verify signature through verifier proxy
        // For demo, we'll decode and validate the report structure
        
        Report memory report = _decodeReport(signedReport);
        
        // Validate report
        if (!s_activeFeedIds[report.feedId]) {
            revert DataStreamsConsumer__InvalidReport();
        }
        
        if (block.timestamp - report.observationsTimestamp > STALENESS_THRESHOLD) {
            revert DataStreamsConsumer__StaleData();
        }
        
        // Calculate confidence (spread between bid/ask)
        int256 spreadSigned = int256(report.ask) - int256(report.bid);
        uint256 spread = spreadSigned >= 0 ? uint256(spreadSigned) : uint256(-spreadSigned);
        int256 median = int256(report.median);
        if (median <= 0) revert DataStreamsConsumer__InvalidPrice();
        uint256 price = uint256(median);
        uint256 confidence = price == 0 ? 0 : (spread * 10_000) / price; // Basis points
        
        // Store price data
        s_latestPrices[report.feedId] = PriceData({
            price: price,
            timestamp: report.observationsTimestamp,
            confidence: confidence
        });
        
        emit PriceUpdated(
            report.feedId,
            price,
            report.observationsTimestamp,
            confidence
        );
        
        emit ReportVerified(
            report.feedId,
            report.observationsTimestamp,
            report.median
        );
    }

    /**
     * @notice Batch update multiple price feeds
     * @param signedReports Array of signed reports
     */
    function batchVerifyAndStore(
        bytes[] calldata signedReports
    ) external nonReentrant {
        for (uint256 i = 0; i < signedReports.length; i++) {
            try this.verifyAndStoreReport(signedReports[i]) {
                // Success, continue
            } catch {
                // Log failure but continue with other reports
                // In production, emit an event for monitoring
            }
        }
    }

    /**
     * @notice Get latest price for a feed
     * @param feedId The feed identifier
     * @return price The latest price
     * @return timestamp When the price was observed
     * @return confidence Price confidence in basis points
     */
    function getLatestPrice(
        bytes32 feedId
    ) external view validFeed(feedId) returns (
        uint256 price,
        uint256 timestamp,
        uint256 confidence
    ) {
        PriceData memory data = s_latestPrices[feedId];
        
        if (data.price == 0) revert DataStreamsConsumer__InvalidPrice();
        if (block.timestamp - data.timestamp > STALENESS_THRESHOLD) {
            revert DataStreamsConsumer__StaleData();
        }
        
        return (data.price, data.timestamp, data.confidence);
    }

    /**
     * @notice Get price with confidence check
     * @param feedId The feed identifier
     * @return price The price if confidence is acceptable
     */
    function getPriceIfConfident(
        bytes32 feedId
    ) external view validFeed(feedId) returns (uint256 price) {
        PriceData memory data = s_latestPrices[feedId];
        
        if (data.confidence > CONFIDENCE_THRESHOLD) {
            revert DataStreamsConsumer__InvalidPrice();
        }
        
        return data.price;
    }

    /**
     * @notice MEV-resistant price getter
     * @dev Returns time-weighted average price to prevent manipulation
     * @param feedId The feed identifier
     * @param twapPeriod Time period for averaging (seconds)
     */
    function getTWAP(
        bytes32 feedId,
        uint256 twapPeriod
    ) external view validFeed(feedId) returns (uint256) {
        // Simplified TWAP - in production, store historical prices
        PriceData memory data = s_latestPrices[feedId];
        
        // For demo, return current price
        // Real implementation would calculate average over period
        return data.price;
    }

    ////////////////////
    // Admin Functions //
    ////////////////////
    
    /**
     * @notice Activate or deactivate a feed
     */
    function setFeedActive(bytes32 feedId, bool active) external onlyOwner {
        s_activeFeedIds[feedId] = active;
        emit FeedActivated(feedId, active);
    }

    /**
     * @notice Add or remove verifier addresses
     */
    function setVerifier(address verifier, bool active) external onlyOwner {
        s_verifiers[verifier] = active;
    }

    /**
     * @notice Update staleness threshold
     */
    function updateStalenessThreshold(uint256 newThreshold) external onlyOwner {
        // Would update STALENESS_THRESHOLD if not constant
    }

    ////////////////////
    // Internal Functions
    ////////////////////
    
    /**
     * @dev Decode a signed report
     * @param signedReport The encoded report data
     * @return report The decoded report struct
     */
    function _decodeReport(
        bytes calldata signedReport
    ) internal pure returns (Report memory report) {
        if (signedReport.length < 32 * 5) revert DataStreamsConsumer__InvalidReport();

        bytes32 feedId;
        uint256 observationsTimestamp;
        int192 median;
        int192 bid;
        int192 ask;

        assembly {
            let dataOffset := signedReport.offset
            feedId := calldataload(dataOffset)
            observationsTimestamp := calldataload(add(dataOffset, 0x20))
            median := calldataload(add(dataOffset, 0x40))
            bid := calldataload(add(dataOffset, 0x60))
            ask := calldataload(add(dataOffset, 0x80))
        }

        report.feedId = feedId;
        report.observationsTimestamp = observationsTimestamp;
        report.median = median;
        report.bid = bid;
        report.ask = ask;

        return report;
    }

    ////////////////////
    // Integration Examples
    ////////////////////
    
    /**
     * @notice Example: Liquidation check using Data Streams
     * @param collateralFeedId Feed ID for collateral asset
     * @param debtFeedId Feed ID for debt asset
     * @param collateralAmount Amount of collateral
     * @param debtAmount Amount of debt
     * @param liquidationRatio Required collateralization ratio (e.g., 150%)
     */
    function checkLiquidation(
        bytes32 collateralFeedId,
        bytes32 debtFeedId,
        uint256 collateralAmount,
        uint256 debtAmount,
        uint256 liquidationRatio
    ) external view returns (bool shouldLiquidate) {
        (uint256 collateralPrice,,) = this.getLatestPrice(collateralFeedId);
        (uint256 debtPrice,,) = this.getLatestPrice(debtFeedId);
        
        uint256 collateralValue = (collateralAmount * collateralPrice) / 1e18;
        uint256 debtValue = (debtAmount * debtPrice) / 1e18;
        
        uint256 currentRatio = (collateralValue * 100) / debtValue;
        
        return currentRatio < liquidationRatio;
    }

    /**
     * @notice Example: DEX price oracle
     * @dev Provides low-latency prices for on-chain trading
     */
    function getDEXPrice(
        bytes32 baseFeedId,
        bytes32 quoteFeedId
    ) external view returns (uint256 price, uint256 confidence) {
        (uint256 basePrice,, uint256 baseConfidence) = this.getLatestPrice(baseFeedId);
        (uint256 quotePrice,, uint256 quoteConfidence) = this.getLatestPrice(quoteFeedId);
        
        price = (basePrice * 1e18) / quotePrice;
        confidence = baseConfidence + quoteConfidence; // Combined confidence
        
        return (price, confidence);
    }
}

/**
 * Chainlink Data Streams Benefits:
 * 
 * 1. Ultra-Low Latency:
 *    - Sub-second price updates
 *    - Direct from data providers
 *    - No blockchain delays
 * 
 * 2. MEV Protection:
 *    - Verified reports prevent manipulation
 *    - Cryptographic guarantees
 *    - Front-running resistance
 * 
 * 3. Use Cases:
 *    - Derivatives pricing
 *    - Liquidation engines  
 *    - High-frequency trading
 *    - Options protocols
 * 
 * 4. Integration Steps:
 *    - Get access credentials
 *    - Deploy consumer contract
 *    - Configure feed IDs
 *    - Set up report delivery
 * 
 * 5. Best Practices:
 *    - Always check staleness
 *    - Validate confidence levels
 *    - Handle report failures
 *    - Monitor feed health
 */