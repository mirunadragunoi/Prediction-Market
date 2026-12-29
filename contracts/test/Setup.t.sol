// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";
import {BaseTest} from "./utils/BaseTest.sol";

// verific mock ul si setup ul comun din BaseTest
contract SetupTest is BaseTest {
    function test_MockFeed_FirstRound() public {
        MockPriceFeed fresh = new MockPriceFeed(8, 3000e8);
        (uint80 id, int256 answer,, uint256 updatedAt, uint80 answeredIn) = fresh.latestRoundData();
        assertEq(fresh.decimals(), 8);
        assertEq(id, 1);
        assertEq(answer, 3000e8);
        assertEq(updatedAt, block.timestamp);
        assertEq(answeredIn, 1);
    }

    function test_MockFeed_ConsecutiveRounds() public {
        vm.warp(1000);
        feed.updateAnswer(3500e8);
        vm.warp(2000);
        feed.updateAnswer(3600e8);

        assertEq(feed.latestRound(), 3);
        (, int256 answer,, uint256 updatedAt,) = feed.getRoundData(2);
        assertEq(answer, 3500e8);
        assertEq(updatedAt, 1000);
        (uint80 id, int256 latest,, uint256 latestAt,) = feed.latestRoundData();
        assertEq(id, 3);
        assertEq(latest, 3600e8);
        assertEq(latestAt, 2000);
    }

    function test_MockFeed_RevertWhen_RoundMissing() public {
        vm.expectRevert("no data");
        feed.getRoundData(0);
        vm.expectRevert("no data");
        feed.getRoundData(2);
    }

    function test_MockFeed_SetRound() public {
        feed.setRound(10, 4000e8, 5000);
        assertEq(feed.latestRound(), 10);

        // un round mai vechi nu schimba latestRound
        feed.setRound(5, 3900e8, 4000);
        assertEq(feed.latestRound(), 10);
        (, int256 answer,, uint256 updatedAt,) = feed.getRoundData(5);
        assertEq(answer, 3900e8);
        assertEq(updatedAt, 4000);
    }

    function test_BaseTest_MarketIsReady() public view {
        assertEq(factory.getMarkets(0, 1)[0], address(market));
        assertEq(token.marketOf(yesId / 2), address(market));
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Open));
        assertEq(market.strike(), STRIKE);
        assertEq(market.expiry(), expiry);
        assertEq(market.collateral(), 10 ether);
        assertEq(market.shares(carla), 10 ether - 1000);
        assertEq(yesId, token.tokenId(market.marketId(), YES));
        assertEq(noId, token.tokenId(market.marketId(), NO));
    }

    function test_BaseTest_ResolveWith() public {
        _resolveWith(4000e8);
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Resolved));
    }
}
