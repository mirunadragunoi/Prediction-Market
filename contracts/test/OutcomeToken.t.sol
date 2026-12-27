// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC1155Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IOutcomeToken} from "../src/interfaces/IOutcomeToken.sol";
import {OutcomeToken} from "../src/OutcomeToken.sol";

// contractul de test e factory ul, pietele sunt adrese simple
contract OutcomeTokenTest is Test {
    OutcomeToken internal token;

    address internal market0 = makeAddr("market0");
    address internal market1 = makeAddr("market1");
    address internal alice = makeAddr("alice");

    function setUp() public {
        token = new OutcomeToken(address(this));
        token.registerMarket(0, market0, "cid0");
        token.registerMarket(1, market1, "cid1");
    }

    function test_RegisterMarket_SavesData() public view {
        assertEq(token.marketOf(1), market1);
        assertEq(token.metadataCid(1), "cid1");
    }

    function test_RegisterMarket_EmitsEvent() public {
        address market2 = makeAddr("market2");
        vm.expectEmit(true, true, false, true, address(token));
        emit IOutcomeToken.MarketRegistered(2, market2, "cid2");
        token.registerMarket(2, market2, "cid2");
    }

    function test_RegisterMarket_RevertWhen_NotFactory() public {
        vm.prank(alice);
        vm.expectRevert(IOutcomeToken.NotFactory.selector);
        token.registerMarket(2, alice, "cid2");
    }

    function test_RegisterMarket_RevertWhen_AlreadyRegistered() public {
        vm.expectRevert(IOutcomeToken.AlreadyRegistered.selector);
        token.registerMarket(0, market1, "cid1");
    }

    function test_Mint_UpdatesBalanceAndSupply() public {
        vm.prank(market0);
        token.mint(alice, 0, 5 ether);
        assertEq(token.balanceOf(alice, 0), 5 ether);
        assertEq(token.totalSupply(0), 5 ether);
    }

    // DA si NU au supply separat, altfel nu s ar putea verifica colateralul pe fiecare
    function test_Mint_DoesNotChangeOtherOutcome() public {
        vm.prank(market0);
        token.mint(alice, 0, 5 ether);
        assertEq(token.totalSupply(1), 0);
    }

    // id 2 e DA de la piata 1
    function test_Mint_RevertWhen_OtherMarket() public {
        vm.prank(market0);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.mint(alice, 2, 1 ether);
    }

    function test_Mint_RevertWhen_MarketNotRegistered() public {
        vm.prank(market0);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.mint(alice, 4, 1 ether);
    }

    function test_Burn_UpdatesBalanceAndSupply() public {
        vm.startPrank(market0);
        token.mint(alice, 0, 5 ether);
        token.burn(alice, 0, 2 ether);
        vm.stopPrank();
        assertEq(token.balanceOf(alice, 0), 3 ether);
        assertEq(token.totalSupply(0), 3 ether);
    }

    function test_Burn_RevertWhen_OtherMarket() public {
        vm.prank(market0);
        token.mint(alice, 0, 5 ether);

        vm.prank(market1);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.burn(alice, 0, 1 ether);
    }

    function test_Burn_RevertWhen_MoreThanBalance() public {
        vm.prank(market0);
        vm.expectRevert(
            abi.encodeWithSelector(IERC1155Errors.ERC1155InsufficientBalance.selector, alice, 0, 1 ether, 0)
        );
        token.burn(alice, 0, 1 ether);
    }

    function test_TokenId() public view {
        assertEq(token.tokenId(0, 0), 0);
        assertEq(token.tokenId(0, 1), 1);
        assertEq(token.tokenId(3, 1), 7);
    }

    function test_Uri_SameForBothOutcomes() public view {
        assertEq(token.uri(0), "ipfs://cid0");
        assertEq(token.uri(1), "ipfs://cid0");
    }

    function test_Uri_DifferentPerMarket() public view {
        assertEq(token.uri(2), "ipfs://cid1");
    }
}
