// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {MarketFactory} from "../src/MarketFactory.sol";
import {OutcomeToken} from "../src/OutcomeToken.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";

contract MarketFactoryTest is Test {
    MarketFactory internal factory;
    OutcomeToken internal token;
    PredictionMarket internal implementation;

    // factory ul verifica feed ul doar in whitelist, deci ajunge o adresa oarecare
    address internal feed = makeAddr("feed");
    address internal alice = makeAddr("alice");

    int256 internal constant STRIKE = 3500e8;
    uint64 internal expiry;

    function setUp() public {
        implementation = new PredictionMarket();
        factory = new MarketFactory(address(implementation));
        token = factory.outcomeToken();
        factory.setFeedAllowed(feed, true);
        expiry = uint64(block.timestamp + 7 days);
        vm.deal(alice, 100 ether);
    }

    function _createMarket() internal returns (PredictionMarket) {
        vm.prank(alice);
        (, address market) = factory.createMarket{value: 10 ether}(feed, STRIKE, expiry, "cid");
        return PredictionMarket(market);
    }

    function test_Constructor_CreatesToken() public view {
        assertEq(token.factory(), address(factory));
        assertEq(factory.implementation(), address(implementation));
        assertEq(factory.owner(), address(this));
    }

    function test_CreateMarket_SavesMarket() public {
        PredictionMarket market = _createMarket();
        assertEq(factory.marketCount(), 1);
        assertEq(factory.getMarkets(0, 1)[0], address(market));
        assertTrue(factory.isMarket(address(market)));
    }

    function test_CreateMarket_RegistersInToken() public {
        PredictionMarket market = _createMarket();
        assertEq(token.marketOf(0), address(market));
        assertEq(token.uri(0), "ipfs://cid");
    }

    function test_CreateMarket_InitializesMarket() public {
        PredictionMarket market = _createMarket();
        assertEq(address(market.outcomeToken()), address(token));
        assertEq(address(market.feed()), feed);
        assertEq(market.strike(), STRIKE);
        assertEq(market.expiry(), expiry);
        assertEq(market.feeBps(), 200);
    }

    function test_CreateMarket_AddsLiquidity() public {
        PredictionMarket market = _createMarket();
        assertEq(market.reserveYes(), 10 ether);
        assertEq(market.reserveNo(), 10 ether);
        assertEq(address(market).balance, 10 ether);
    }

    // shares merg la cine a creat piata, fara cei 1000 wei blocati
    function test_CreateMarket_GivesSharesToCreator() public {
        PredictionMarket market = _createMarket();
        assertEq(market.shares(alice), 10 ether - 1000);
        assertEq(market.shares(address(factory)), 0);
    }

    function test_CreateMarket_IncrementsId() public {
        _createMarket();
        PredictionMarket second = _createMarket();
        assertEq(second.marketId(), 1);
        assertEq(token.marketOf(1), address(second));
    }

    function test_CreateMarket_EmitsEvent() public {
        address market = vm.computeCreateAddress(address(factory), vm.getNonce(address(factory)));
        vm.expectEmit(true, true, true, true, address(factory));
        emit MarketFactory.MarketCreated(0, market, alice, feed, STRIKE, expiry, "cid");
        _createMarket();
    }

    function test_CreateMarket_RevertWhen_FeedNotAllowed() public {
        address otherFeed = makeAddr("otherFeed");
        vm.expectRevert(abi.encodeWithSelector(MarketFactory.FeedNotAllowed.selector, otherFeed));
        factory.createMarket{value: 1 ether}(otherFeed, STRIKE, expiry, "cid");
    }

    function test_CreateMarket_RevertWhen_StrikeNotPositive() public {
        vm.expectRevert(MarketFactory.InvalidStrike.selector);
        factory.createMarket{value: 1 ether}(feed, 0, expiry, "cid");

        vm.expectRevert(MarketFactory.InvalidStrike.selector);
        factory.createMarket{value: 1 ether}(feed, -1, expiry, "cid");
    }

    function test_CreateMarket_RevertWhen_ExpiryTooSoon() public {
        uint64 tooSoon = uint64(block.timestamp + 1 hours - 1);
        vm.expectRevert(MarketFactory.InvalidExpiry.selector);
        factory.createMarket{value: 1 ether}(feed, STRIKE, tooSoon, "cid");
    }

    function test_CreateMarket_RevertWhen_ExpiryTooFar() public {
        uint64 tooFar = uint64(block.timestamp + 365 days + 1);
        vm.expectRevert(MarketFactory.InvalidExpiry.selector);
        factory.createMarket{value: 1 ether}(feed, STRIKE, tooFar, "cid");
    }

    function test_CreateMarket_AcceptsExpiryLimits() public {
        factory.createMarket{value: 1 ether}(feed, STRIKE, uint64(block.timestamp + 1 hours), "cid");
        factory.createMarket{value: 1 ether}(feed, STRIKE, uint64(block.timestamp + 365 days), "cid");
        assertEq(factory.marketCount(), 2);
    }

    function test_CreateMarket_RevertWhen_LiquidityTooSmall() public {
        vm.expectRevert(MarketFactory.InsufficientLiquidity.selector);
        factory.createMarket{value: 0.01 ether - 1}(feed, STRIKE, expiry, "cid");
    }

    function test_SetFeedAllowed_EmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(factory));
        emit MarketFactory.FeedAllowed(feed, false);
        factory.setFeedAllowed(feed, false);
        assertFalse(factory.allowedFeeds(feed));
    }

    function test_SetFeedAllowed_RevertWhen_NotOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        factory.setFeedAllowed(feed, true);
    }

    function test_GetMarkets_ReturnsPage() public {
        _createMarket();
        PredictionMarket second = _createMarket();
        PredictionMarket third = _createMarket();

        address[] memory page = factory.getMarkets(1, 2);
        assertEq(page.length, 2);
        assertEq(page[0], address(second));
        assertEq(page[1], address(third));
    }

    // cu limit maxim verific si ca offset + limit nu da overflow
    function test_GetMarkets_LimitOverTotal() public {
        _createMarket();
        _createMarket();
        assertEq(factory.getMarkets(1, type(uint256).max).length, 1);
    }

    function test_GetMarkets_OffsetOverTotal() public {
        _createMarket();
        assertEq(factory.getMarkets(1, 10).length, 0);
    }

    function test_Implementation_RevertWhen_Initialized() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        implementation.initialize{value: 1 ether}(0, address(token), feed, STRIKE, expiry, 200, alice);
    }

    function test_Clone_RevertWhen_InitializedTwice() public {
        PredictionMarket market = _createMarket();
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        market.initialize{value: 1 ether}(0, address(token), feed, STRIKE, expiry, 200, alice);
    }
}
