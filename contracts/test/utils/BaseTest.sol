// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MarketFactory} from "../../src/MarketFactory.sol";
import {OutcomeToken} from "../../src/OutcomeToken.sol";
import {PredictionMarket} from "../../src/PredictionMarket.sol";
import {MockPriceFeed} from "../mocks/MockPriceFeed.sol";

// setup comun factory + feed mock + o piata cu 10 eth lichiditate
// carla e creatoarea pietei, deci si primul lp
abstract contract BaseTest is Test {
    MarketFactory internal factory;
    OutcomeToken internal token;
    MockPriceFeed internal feed;
    PredictionMarket internal market;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carla = makeAddr("carla");

    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;
    int256 internal constant STRIKE = 3500e8;
    uint64 internal expiry;
    uint256 internal yesId;
    uint256 internal noId;

    function setUp() public virtual {
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(carla, 100 ether);

        feed = new MockPriceFeed(8, 3000e8);
        factory = new MarketFactory(address(new PredictionMarket()));
        token = factory.outcomeToken();
        factory.setFeedAllowed(address(feed), true);

        expiry = uint64(block.timestamp + 7 days);
        vm.prank(carla);
        (uint256 id, address created) = factory.createMarket{value: 10 ether}(address(feed), STRIKE, expiry, "cid");
        market = PredictionMarket(created);
        yesId = id * 2;
        noId = id * 2 + 1;
    }

    function _buy(address user, uint8 outcome, uint256 value) internal returns (uint256) {
        vm.prank(user);
        return market.buy{value: value}(outcome, 0);
    }

    // dupa expiry public un pret nou si rezolv cu el
    function _resolveWith(int256 price) internal {
        vm.warp(expiry + 1);
        feed.updateAnswer(price);
        market.resolve(feed.latestRound());
    }

    // nimeni nu a rezolvat la timp
    function _cancel() internal {
        vm.warp(expiry + market.RESOLVE_WINDOW());
        market.cancel();
    }
}
