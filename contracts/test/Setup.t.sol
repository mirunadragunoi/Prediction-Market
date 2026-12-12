// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";

contract SetupTest is Test {
    MockPriceFeed feed;

    function setUp() public {
        feed = new MockPriceFeed(8, 3000e8);
    }

    // verific ca mock ul tine round urile corect
    function test_MockFeed() public {
        vm.warp(1000);
        feed.updateAnswer(3500e8);
        (uint80 id, int256 answer,, uint256 updatedAt,) = feed.latestRoundData();
        assertEq(id, 2);
        assertEq(answer, 3500e8);
        assertEq(updatedAt, 1000);
    }
}
