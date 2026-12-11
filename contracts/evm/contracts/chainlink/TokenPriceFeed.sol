// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title TokenPriceFeed
 * @dev Chainlink price feed integration following Patrick Collins patterns
 */
contract TokenPriceFeed is Ownable {
    AggregatorV3Interface public priceFeed;
    
    mapping(string => address) public priceFeeds;
    
    event PriceFeedUpdated(string pair, address feed);
    
    constructor() Ownable(msg.sender) {
        // Initialize with ETH/USD on Sepolia
        setPriceFeed("ETH/USD", 0x694AA1769357215DE4FAC081bf1f309aDC325306);
    }
    
    /**
     * @dev Set price feed for a trading pair
     */
    function setPriceFeed(string memory pair, address feed) public onlyOwner {
        priceFeeds[pair] = feed;
        emit PriceFeedUpdated(pair, feed);
    }
    
    /**
     * @dev Get latest price for a trading pair
     * @return price The latest price with 8 decimal places
     */
    function getLatestPrice(string memory pair) public view returns (int256) {
        require(priceFeeds[pair] != address(0), "Price feed not set");
        
        AggregatorV3Interface feed = AggregatorV3Interface(priceFeeds[pair]);
        (
            uint80 roundId,
            int256 price,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        ) = feed.latestRoundData();
        
        require(updatedAt > 0, "Round not complete");
        require(price > 0, "Invalid price");
        
        return price;
    }
    
    /**
     * @dev Get price with staleness check
     * @param pair Trading pair
     * @param maxAge Maximum age of price in seconds
     */
    function getPriceWithStalenessCheck(string memory pair, uint256 maxAge) 
        public 
        view 
        returns (int256 price, uint256 updatedAt) 
    {
        require(priceFeeds[pair] != address(0), "Price feed not set");
        
        AggregatorV3Interface feed = AggregatorV3Interface(priceFeeds[pair]);
        (
            ,
            int256 _price,
            ,
            uint256 _updatedAt,
            
        ) = feed.latestRoundData();
        
        require(_updatedAt > 0, "Round not complete");
        require(block.timestamp - _updatedAt <= maxAge, "Price too stale");
        
        return (_price, _updatedAt);
    }
    
    /**
     * @dev Convert token amount to USD value
     * @param amount Token amount (with token decimals)
     * @param tokenDecimals Number of decimals for the token
     * @param pair Price feed pair to use
     */
    function getUSDValue(
        uint256 amount, 
        uint8 tokenDecimals,
        string memory pair
    ) public view returns (uint256) {
        int256 price = getLatestPrice(pair);
        require(price > 0, "Invalid price");
        
        // Price feeds have 8 decimals
        // Convert to USD value with 18 decimals for precision
        uint256 usdValue = (amount * uint256(price) * 10**10) / 10**tokenDecimals;
        
        return usdValue;
    }
}