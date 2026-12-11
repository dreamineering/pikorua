// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Royalty.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title NFTCollection
 * @dev Lesson 2: Production-ready NFT collection with advanced features
 * 
 * Learning objectives:
 * - ERC721 standard with extensions
 * - Metadata management (IPFS integration)
 * - Royalty standards (ERC2981)
 * - Minting phases (whitelist, public)
 * - Gas-efficient enumeration
 */
contract NFTCollection is 
    ERC721,
    ERC721Enumerable,
    ERC721URIStorage,
    ERC721Royalty,
    ReentrancyGuard,
    Ownable
{
    // Minting configuration
    uint256 public constant MAX_SUPPLY = 10000;
    uint256 public constant MAX_PER_WALLET = 5;
    uint256 public constant WHITELIST_PRICE = 0.05 ether;
    uint256 public constant PUBLIC_PRICE = 0.08 ether;
    
    // State management
    uint256 private _tokenIdCounter;
    string private _baseTokenURI;
    bool public isWhitelistActive = false;
    bool public isPublicSaleActive = false;
    
    // Whitelist tracking
    mapping(address => bool) public whitelist;
    mapping(address => uint256) public mintedPerWallet;
    
    // Revenue sharing
    address public revenueRecipient;
    uint96 public royaltyBasisPoints = 500; // 5%
    
    // Events
    event WhitelistUpdated(address[] accounts, bool status);
    event PhaseActivated(string phase, bool status);
    event Withdrawal(address to, uint256 amount);
    
    constructor(
        string memory name,
        string memory symbol,
        string memory baseURI,
        address _revenueRecipient
    ) ERC721(name, symbol) Ownable(msg.sender) {
        _baseTokenURI = baseURI;
        revenueRecipient = _revenueRecipient;
        
        // Set default royalty for all tokens
        _setDefaultRoyalty(_revenueRecipient, royaltyBasisPoints);
    }
    
    // ========== Minting Functions ==========
    
    /**
     * @dev Whitelist mint with reduced price
     */
    function whitelistMint(uint256 quantity) 
        external 
        payable 
        nonReentrant 
    {
        require(isWhitelistActive, "Whitelist sale not active");
        require(whitelist[msg.sender], "Not whitelisted");
        require(quantity > 0, "Quantity must be greater than 0");
        require(mintedPerWallet[msg.sender] + quantity <= MAX_PER_WALLET, "Exceeds wallet limit");
        require(_tokenIdCounter + quantity <= MAX_SUPPLY, "Exceeds max supply");
        require(msg.value >= WHITELIST_PRICE * quantity, "Insufficient payment");
        
        _mintBatch(msg.sender, quantity);
    }
    
    /**
     * @dev Public mint at full price
     */
    function publicMint(uint256 quantity) 
        external 
        payable 
        nonReentrant 
    {
        require(isPublicSaleActive, "Public sale not active");
        require(quantity > 0, "Quantity must be greater than 0");
        require(mintedPerWallet[msg.sender] + quantity <= MAX_PER_WALLET, "Exceeds wallet limit");
        require(_tokenIdCounter + quantity <= MAX_SUPPLY, "Exceeds max supply");
        require(msg.value >= PUBLIC_PRICE * quantity, "Insufficient payment");
        
        _mintBatch(msg.sender, quantity);
    }
    
    /**
     * @dev Owner mint for giveaways/team
     */
    function ownerMint(address to, uint256 quantity) 
        external 
        onlyOwner 
    {
        require(_tokenIdCounter + quantity <= MAX_SUPPLY, "Exceeds max supply");
        _mintBatch(to, quantity);
    }
    
    /**
     * @dev Internal batch minting
     */
    function _mintBatch(address to, uint256 quantity) private {
        for (uint256 i = 0; i < quantity; i++) {
            uint256 tokenId = _tokenIdCounter;
            _tokenIdCounter += 1;
            _safeMint(to, tokenId);
        }
        mintedPerWallet[to] += quantity;
    }
    
    // ========== Admin Functions ==========
    
    /**
     * @dev Update whitelist status for multiple addresses
     */
    function updateWhitelist(address[] calldata accounts, bool status) 
        external 
        onlyOwner 
    {
        for (uint256 i = 0; i < accounts.length; i++) {
            whitelist[accounts[i]] = status;
        }
        emit WhitelistUpdated(accounts, status);
    }
    
    /**
     * @dev Toggle sale phases
     */
    function setWhitelistActive(bool status) external onlyOwner {
        isWhitelistActive = status;
        emit PhaseActivated("whitelist", status);
    }
    
    function setPublicSaleActive(bool status) external onlyOwner {
        isPublicSaleActive = status;
        emit PhaseActivated("public", status);
    }
    
    /**
     * @dev Update metadata base URI
     */
    function setBaseURI(string memory baseURI) external onlyOwner {
        _baseTokenURI = baseURI;
    }
    
    /**
     * @dev Update royalty settings
     */
    function setRoyaltyInfo(address recipient, uint96 basisPoints) 
        external 
        onlyOwner 
    {
        require(basisPoints <= 1000, "Royalty too high"); // Max 10%
        revenueRecipient = recipient;
        royaltyBasisPoints = basisPoints;
        _setDefaultRoyalty(recipient, basisPoints);
    }
    
    /**
     * @dev Withdraw contract balance
     */
    function withdraw() external onlyOwner {
        uint256 balance = address(this).balance;
        require(balance > 0, "No funds to withdraw");
        
        (bool success, ) = revenueRecipient.call{value: balance}("");
        require(success, "Withdrawal failed");
        
        emit Withdrawal(revenueRecipient, balance);
    }
    
    // ========== View Functions ==========
    
    function _baseURI() internal view override returns (string memory) {
        return _baseTokenURI;
    }
    
    function tokensOfOwner(address owner) 
        external 
        view 
        returns (uint256[] memory) 
    {
        uint256 tokenCount = balanceOf(owner);
        uint256[] memory tokens = new uint256[](tokenCount);
        
        for (uint256 i = 0; i < tokenCount; i++) {
            tokens[i] = tokenOfOwnerByIndex(owner, i);
        }
        
        return tokens;
    }
    
    function remainingSupply() external view returns (uint256) {
        return MAX_SUPPLY - _tokenIdCounter;
    }
    
    // ========== Override Functions ==========
    
    function _update(address to, uint256 tokenId, address auth)
        internal
        override(ERC721, ERC721Enumerable)
        returns (address)
    {
        return super._update(to, tokenId, auth);
    }

    function _increaseBalance(address account, uint128 value)
        internal
        override(ERC721, ERC721Enumerable)
    {
        super._increaseBalance(account, value);
    }

    function tokenURI(uint256 tokenId)
        public
        view
        override(ERC721, ERC721URIStorage)
        returns (string memory)
    {
        return super.tokenURI(tokenId);
    }
    
    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721, ERC721Enumerable, ERC721URIStorage, ERC721Royalty)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}

/**
 * Advanced Concepts Demonstrated:
 * 1. Phased minting (whitelist → public)
 * 2. Per-wallet limits prevent hoarding
 * 3. ERC2981 royalty standard for marketplaces
 * 4. Gas-efficient batch minting
 * 5. Enumerable for discovery/display
 * 
 * Security Features:
 * 1. ReentrancyGuard on payable functions
 * 2. Ownership controls for admin functions
 * 3. Payment validation
 * 4. Supply cap enforcement
 * 
 * Next Learning Steps:
 * - Add reveal mechanism
 * - Implement staking for NFTs
 * - Create breeding/evolution mechanics
 * - Add on-chain metadata generation
 */