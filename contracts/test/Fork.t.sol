// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {IPriceFeed} from "../src/interfaces/IPriceFeed.sol";
import {MarketFactory} from "../src/MarketFactory.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";

// rezolvare pe feed ul real eth/usd de pe sepolia, cu round uri deja publicate
// fara SEPOLIA_RPC_URL in .env testele se sar, ca restul sa mearga si fara internet
contract ForkTest is Test {
    IPriceFeed internal constant FEED = IPriceFeed(0x694AA1769357215DE4FAC081bf1f309aDC325306);

    PredictionMarket internal market;
    // pe sepolia makeAddr("alice") are deja cod (eip 7702) si refuza tokenurile, deci iau o adresa nefolosita
    address internal alice = makeAddr("prediction market fork alice");
    uint80 internal round;
    int256 internal price;
    uint256 internal realTime;

    function setUp() public {
        if (bytes(vm.envOr("SEPOLIA_RPC_URL", string(""))).length == 0) {
            vm.skip(true, "SEPOLIA_RPC_URL lipseste");
        }
        vm.createSelectFork("sepolia");
        realTime = block.timestamp;

        // expiry chiar dupa penultimul round, deci ultimul e primul de dupa expiry
        (round, price,,,) = FEED.latestRoundData();
        (,,, uint256 previousAt,) = FEED.getRoundData(round - 1);
        uint64 expiry = uint64(previousAt + 1);

        MarketFactory factory = new MarketFactory(address(new PredictionMarket()));
        factory.setFeedAllowed(address(FEED), true);

        // merg inapoi in timp ca sa pot crea piata, apoi revin la prezent
        vm.warp(expiry - 2 hours);
        vm.deal(address(this), 1 ether);
        (, address created) = factory.createMarket{value: 1 ether}(address(FEED), price, expiry, "cid");
        market = PredictionMarket(created);
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        market.buy{value: 1 ether}(0, 0);
        vm.warp(realTime);
    }

    function test_Fork_FeedHasExpectedFormat() public view {
        assertEq(FEED.decimals(), 8);
        assertGt(price, 0);
    }

    // strike = pretul exact, deci castiga DA
    function test_Fork_ResolveAndRedeem() public {
        market.resolve(round);
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Resolved));
        assertEq(market.winningOutcome(), 0);

        vm.prank(alice);
        uint256 payout = market.redeem();
        assertGt(payout, 1 ether);
        assertEq(alice.balance, payout);
    }

    function test_Fork_RevertWhen_RoundBeforeExpiry() public {
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(round - 1);
    }

    function test_Fork_RevertWhen_RoundMissing() public {
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(round + 1);
    }

    // round ul dinaintea primului din faza curenta nu exista pe feed ul real
    function test_Fork_RevertWhen_FirstRoundOfPhase() public {
        uint80 firstOfPhase = ((round >> 64) << 64) | 1;
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(firstOfPhase);
    }
}
