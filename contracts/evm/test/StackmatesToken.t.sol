// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

import "forge-std/Test.sol";
import "../contracts/StackmatesToken.sol";

contract StackmatesTokenTest is Test {
    StackmatesToken public token;
    address public owner;
    address public user1;
    address public user2;
    
    function setUp() public {
        owner = address(this);
        user1 = address(0x1);
        user2 = address(0x2);
        
        token = new StackmatesToken();
    }
    
    function testInitialSupply() public {
        assertEq(token.totalSupply(), 100_000_000 * 10**18);
        assertEq(token.balanceOf(owner), 100_000_000 * 10**18);
    }
    
    function testTokenMetadata() public {
        assertEq(token.name(), "Stackmates");
        assertEq(token.symbol(), "STACK");
        assertEq(token.decimals(), 18);
    }
    
    function testMint() public {
        uint256 mintAmount = 1000 * 10**18;
        token.mint(user1, mintAmount);
        
        assertEq(token.balanceOf(user1), mintAmount);
        assertEq(token.totalSupply(), 100_000_000 * 10**18 + mintAmount);
    }
    
    function testMintRespectsMaxSupply() public {
        uint256 excessAmount = 901_000_000 * 10**18; // Would exceed max supply
        
        vm.expectRevert(StackmatesToken.MaxSupplyExceeded.selector);
        token.mint(user1, excessAmount);
    }
    
    function testBurn() public {
        uint256 burnAmount = 1000 * 10**18;
        token.burn(burnAmount);
        
        assertEq(token.balanceOf(owner), 100_000_000 * 10**18 - burnAmount);
        assertEq(token.totalSupply(), 100_000_000 * 10**18 - burnAmount);
    }
    
    function testPauseUnpause() public {
        token.pause();
        
        // Transfer should fail when paused
        vm.expectRevert();
        token.transfer(user1, 100);
        
        token.unpause();
        
        // Transfer should succeed after unpause
        token.transfer(user1, 100);
        assertEq(token.balanceOf(user1), 100);
    }
    
    function testOnlyOwnerCanMint() public {
        vm.prank(user1);
        vm.expectRevert();
        token.mint(user2, 1000);
    }
    
    function testFuzzTransfer(uint256 amount) public {
        // Bound the amount to realistic values
        amount = bound(amount, 0, token.balanceOf(owner));
        
        uint256 ownerBalanceBefore = token.balanceOf(owner);
        uint256 user1BalanceBefore = token.balanceOf(user1);
        
        token.transfer(user1, amount);
        
        assertEq(token.balanceOf(owner), ownerBalanceBefore - amount);
        assertEq(token.balanceOf(user1), user1BalanceBefore + amount);
    }
}