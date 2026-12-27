// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";

// teste P1-01 pe init si stub uri, clonez manual pana e gata factory ul
contract PredictionMarketTest is Test {
    PredictionMarket internal impl;
    PredictionMarket internal market;
    MockPriceFeed internal feed;

    address internal token = makeAddr("token");
    address internal creator = makeAddr("creator");
    uint64 internal expiry;

    function setUp() public {
        feed = new MockPriceFeed(8, 3000e8);
        impl = new PredictionMarket();
        expiry = uint64(block.timestamp + 1 days);
        market = _newMarket(10 ether);
    }

    function _newMarket(uint256 value) internal returns (PredictionMarket m) {
        m = PredictionMarket(payable(Clones.clone(address(impl))));
        m.initialize{value: value}(0, token, address(feed), 3500e8, expiry, 200, creator);
    }

    function test_Initialize_SavesParams() public view {
        assertEq(address(market.feed()), address(feed));
        assertEq(market.expiry(), expiry);
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Open));
        assertEq(market.feeBps(), 200);
        assertEq(market.strike(), 3500e8);
        assertEq(address(market.outcomeToken()), token);
    }

    // creatorul primeste amount - 1000, restul e blocat pe address(0)
    function test_Initialize_LocksShares() public view {
        assertEq(market.totalShares(), 10 ether);
        assertEq(market.shares(address(0)), 1000);
        assertEq(market.shares(creator), 10 ether - 1000);
        assertEq(market.reserveYes(), 10 ether);
        assertEq(market.reserveNo(), 10 ether);
        assertEq(market.collateral(), 10 ether);
        assertEq(address(market).balance, 10 ether);
    }

    function test_Initialize_EmitsLiquidityAdded() public {
        PredictionMarket m = PredictionMarket(payable(Clones.clone(address(impl))));
        vm.expectEmit(true, false, false, true, address(m));
        emit IPredictionMarket.LiquidityAdded(creator, 1 ether, 1 ether - 1000);
        m.initialize{value: 1 ether}(1, token, address(feed), 3500e8, expiry, 200, creator);
    }

    function test_Initialize_RevertWhen_ZeroValue() public {
        PredictionMarket m = PredictionMarket(payable(Clones.clone(address(impl))));
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        m.initialize(0, token, address(feed), 3500e8, expiry, 200, creator);
    }

    function test_Initialize_RevertWhen_ValueAtMostLocked() public {
        PredictionMarket m = PredictionMarket(payable(Clones.clone(address(impl))));
        vm.expectRevert(IPredictionMarket.InsufficientShares.selector);
        m.initialize{value: 1000}(0, token, address(feed), 3500e8, expiry, 200, creator);
    }

    function test_Initialize_RevertWhen_Twice() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        market.initialize{value: 1 ether}(0, token, address(feed), 3500e8, expiry, 200, creator);
    }

    function test_Implementation_IsLocked() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        impl.initialize{value: 1 ether}(0, token, address(feed), 3500e8, expiry, 200, creator);
    }

    // stub urile dau NotImplemented pana la P1-03, P1-04, P2-04, P3-07
    function test_Stubs_RevertNotImplemented() public {
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.buy{value: 1 ether}(0, 0);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.sell(0, 1, 0);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.split{value: 1 ether}();
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.merge(1);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.addLiquidity{value: 1 ether}(0);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.removeLiquidity(1, 0);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.claimFees();
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.resolve(1);
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.cancel();
        vm.expectRevert(IPredictionMarket.NotImplemented.selector);
        market.redeem();
    }

    function test_StubViews() public view {
        assertEq(market.priceYes(), 5e17);
        assertEq(market.pendingFees(creator), 0);
        (uint256 out, uint256 fee) = market.quoteBuy(0, 1 ether);
        assertEq(out, 2 ether);
        assertEq(fee, 0.02 ether);
    }
}
