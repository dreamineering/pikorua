// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Test.sol";
import "../../contracts/examples/01-BasicToken.sol";

/**
 * @title BasicTokenTest
 * @dev Comprehensive test suite for BasicToken
 * Demonstrates testing patterns for token contracts
 */
contract BasicTokenTest is Test {
    BasicToken public token;
    
    address public owner = address(this);
    address public alice = address(0x1);
    address public bob = address(0x2);
    
    event Transfer(address indexed from, address indexed to, uint256 value);
    event TokensMinted(address indexed to, uint256 amount);
    
    function setUp() public {
        token = new BasicToken("Test Token", "TEST");
        
        // Fund test accounts
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }
    
    // ========== Initial State Tests ==========
    
    function testInitialState() public {
        assertEq(token.name(), "Test Token");
        assertEq(token.symbol(), "TEST");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), token.INITIAL_SUPPLY());
        assertEq(token.balanceOf(owner), token.INITIAL_SUPPLY());
        assertEq(token.owner(), owner);
        assertFalse(token.paused());
    }
    
    // ========== Minting Tests ==========
    
    function testMint() public {
        uint256 mintAmount = 1000 * 10**18;
        
        vm.expectEmit(true, false, false, true);
        emit TokensMinted(alice, mintAmount);
        
        token.mint(alice, mintAmount);
        
        assertEq(token.balanceOf(alice), mintAmount);
        assertEq(token.totalSupply(), token.INITIAL_SUPPLY() + mintAmount);
    }
    
    function testMintRevertsIfNotOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        token.mint(alice, 1000 * 10**18);
    }
    
    function testMintRevertsIfExceedsMaxSupply() public {
        uint256 maxMintable = token.remainingMintableSupply();
        
        vm.expectRevert("Would exceed max supply");
        token.mint(alice, maxMintable + 1);
    }
    
    function testMaxSupplyReachedEvent() public {
        uint256 maxMintable = token.remainingMintableSupply();
        
        vm.expectEmit(false, false, false, true);
        emit BasicToken.MaxSupplyReached(token.MAX_SUPPLY());
        
        token.mint(alice, maxMintable);
        
        assertTrue(token.isMaxSupplyReached());
    }
    
    // ========== Transfer Tests ==========
    
    function testTransfer() public {
        uint256 amount = 100 * 10**18;
        
        vm.expectEmit(true, true, false, true);
        emit Transfer(owner, alice, amount);
        
        token.transfer(alice, amount);
        
        assertEq(token.balanceOf(alice), amount);
        assertEq(token.balanceOf(owner), token.INITIAL_SUPPLY() - amount);
    }
    
    function testTransferFrom() public {
        uint256 amount = 100 * 10**18;
        
        // Owner approves alice
        token.approve(alice, amount);
        
        // Alice transfers from owner to bob
        vm.prank(alice);
        token.transferFrom(owner, bob, amount);
        
        assertEq(token.balanceOf(bob), amount);
        assertEq(token.allowance(owner, alice), 0);
    }
    
    // ========== Burn Tests ==========
    
    function testBurn() public {
        uint256 burnAmount = 100 * 10**18;
        uint256 initialBalance = token.balanceOf(owner);
        
        token.burn(burnAmount);
        
        assertEq(token.balanceOf(owner), initialBalance - burnAmount);
        assertEq(token.totalSupply(), token.INITIAL_SUPPLY() - burnAmount);
    }
    
    function testBurnFrom() public {
        uint256 burnAmount = 100 * 10**18;
        
        // Transfer to alice
        token.transfer(alice, burnAmount);
        
        // Alice approves owner to burn
        vm.prank(alice);
        token.approve(owner, burnAmount);
        
        // Owner burns alice's tokens
        token.burnFrom(alice, burnAmount);
        
        assertEq(token.balanceOf(alice), 0);
    }
    
    // ========== Pause Tests ==========
    
    function testPause() public {
        token.pause();
        assertTrue(token.paused());
        
        token.unpause();
        assertFalse(token.paused());
    }
    
    function testTransferFailsWhenPaused() public {
        token.pause();
        
        vm.expectRevert();
        token.transfer(alice, 100);
    }
    
    function testOnlyOwnerCanPause() public {
        vm.prank(alice);
        vm.expectRevert();
        token.pause();
    }
    
    // ========== Fuzz Tests ==========
    
    function testFuzzMint(address to, uint256 amount) public {
        // Bound inputs
        vm.assume(to != address(0));
        amount = bound(amount, 0, token.remainingMintableSupply());
        
        uint256 totalSupplyBefore = token.totalSupply();
        uint256 balanceBefore = token.balanceOf(to);
        
        token.mint(to, amount);
        
        assertEq(token.totalSupply(), totalSupplyBefore + amount);
        assertEq(token.balanceOf(to), balanceBefore + amount);
    }
    
    function testFuzzTransfer(address to, uint256 amount) public {
        // Setup
        vm.assume(to != address(0) && to != owner);
        amount = bound(amount, 0, token.balanceOf(owner));
        
        uint256 ownerBalanceBefore = token.balanceOf(owner);
        uint256 toBalanceBefore = token.balanceOf(to);
        
        token.transfer(to, amount);
        
        assertEq(token.balanceOf(owner), ownerBalanceBefore - amount);
        assertEq(token.balanceOf(to), toBalanceBefore + amount);
    }
    
    // ========== Invariant Tests ==========
    
    function invariantTotalSupplyNeverExceedsMax() public {
        assertLe(token.totalSupply(), token.MAX_SUPPLY());
    }
    
    function invariantBalancesSumToTotalSupply() public {
        // In a real invariant test, you'd track all holders
        // For simplicity, checking known addresses
        uint256 sum = token.balanceOf(owner) + 
                     token.balanceOf(alice) + 
                     token.balanceOf(bob) +
                     token.balanceOf(address(0xdead)); // Burned tokens
                     
        assertLe(sum, token.totalSupply());
    }
}

/**
 * Testing Best Practices Demonstrated:
 * 1. Comprehensive setup with test accounts
 * 2. Event emission testing
 * 3. Revert condition testing
 * 4. State change verification
 * 5. Fuzz testing for edge cases
 * 6. Invariant testing for protocol properties
 * 
 * Run with:
 * forge test --match-contract BasicTokenTest -vvv
 */