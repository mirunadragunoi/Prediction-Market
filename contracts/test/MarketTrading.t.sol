// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {stdStorage, StdStorage} from "forge-std/StdStorage.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {IERC1155Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC1155Holder} from "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";
import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {OutcomeToken} from "../src/OutcomeToken.sol";
import {AMMMath} from "../src/libraries/AMMMath.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";

// la mint citesc rezervele din piata, ca sa verific ca starea e deja actualizata (CEI)
contract ReserveSnooper is ERC1155Holder {
    PredictionMarket internal market;
    uint256 public seenReserveYes;
    uint256 public seenCollateral;

    constructor(PredictionMarket _market) {
        market = _market;
    }

    function buyYes() external payable {
        market.buy{value: msg.value}(0, 0);
    }

    function onERC1155Received(address, address, uint256, uint256, bytes memory)
        public
        override
        returns (bytes4)
    {
        seenReserveYes = market.reserveYes();
        seenCollateral = market.collateral();
        return this.onERC1155Received.selector;
    }
}

// la merge reintra in merge din receive, ca sa verific nonReentrant
contract MergeReentrant is ERC1155Holder {
    PredictionMarket internal market;
    bool internal attacking;

    constructor(PredictionMarket _market) {
        market = _market;
    }

    function attack() external payable {
        market.split{value: msg.value}();
        attacking = true;
        market.merge(msg.value / 2);
    }

    receive() external payable {
        if (attacking) {
            attacking = false;
            market.merge(msg.value);
        }
    }
}

// teste P1-03 si P1-04, piata creata manual pana apar factory ul (P2) si BaseTest (P3)
// contractul de test e factory ul pt OutcomeToken
contract MarketTradingTest is Test {
    using stdStorage for StdStorage;

    PredictionMarket internal impl;
    PredictionMarket internal market;
    OutcomeToken internal token;
    MockPriceFeed internal feed;

    address internal creator = makeAddr("creator");
    address internal alice = makeAddr("alice");
    uint64 internal expiry;

    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;

    function setUp() public {
        feed = new MockPriceFeed(8, 3000e8);
        token = new OutcomeToken(address(this));
        impl = new PredictionMarket();
        expiry = uint64(block.timestamp + 1 days);

        market = PredictionMarket(payable(Clones.clone(address(impl))));
        token.registerMarket(0, address(market), "cid");
        market.initialize{value: 10 ether}(0, address(token), address(feed), 3500e8, expiry, 200, creator);

        vm.deal(alice, 100 ether);
    }

    function _buy(address who, uint8 outcome, uint256 value) internal returns (uint256) {
        vm.prank(who);
        return market.buy{value: value}(outcome, 0);
    }

    // exemplul din 01 sectiunea 4

    function test_Buy_Example() public {
        uint256 out = _buy(alice, YES, 1 ether);
        assertApproxEqAbs(out, 1.8725 ether, 0.0001 ether);
        assertEq(token.balanceOf(alice, 0), out);
        assertEq(market.reserveYes(), 10.98 ether - out);
        assertEq(market.reserveNo(), 10.98 ether);
        assertEq(market.collateral(), 10.98 ether);
        assertApproxEqAbs(market.priceYes(), 0.547e18, 0.001e18);
    }

    function test_BuyNo_MovesPriceDown() public {
        uint256 out = _buy(alice, NO, 1 ether);
        assertEq(token.balanceOf(alice, 1), out);
        assertEq(market.reserveNo(), 10.98 ether - out);
        assertEq(market.reserveYes(), 10.98 ether);
        assertApproxEqAbs(market.priceYes(), 0.453e18, 0.001e18);
    }

    function test_Sell_AfterBuy_ReturnsNet() public {
        uint256 out = _buy(alice, YES, 1 ether);
        uint256 before = alice.balance;
        vm.prank(alice);
        uint256 ethOut = market.sell(YES, out, 0);
        assertApproxEqAbs(ethOut, 0.9604 ether, 0.0001 ether);
        assertLe(ethOut, 0.9604 ether);
        assertEq(alice.balance - before, ethOut);
        assertEq(token.balanceOf(alice, 0), 0);
        // pretul revine aproape de 50%
        assertApproxEqAbs(market.priceYes(), 0.5e18, 1e6);
    }

    function test_Quotes_MatchTrades() public {
        (uint256 qOut, uint256 qFee) = market.quoteBuy(YES, 1 ether);
        assertEq(qFee, 0.02 ether);
        uint256 out = _buy(alice, YES, 1 ether);
        assertEq(out, qOut);

        (uint256 qEth, uint256 qFeeSell) = market.quoteSell(YES, out);
        assertGt(qFeeSell, 0);
        vm.prank(alice);
        assertEq(market.sell(YES, out, 0), qEth);
    }

    function test_PriceYes_Initial() public view {
        assertEq(market.priceYes(), 0.5e18);
    }

    // events

    function test_Buy_EmitsBought() public {
        (uint256 out, uint256 f) = market.quoteBuy(YES, 1 ether);
        uint256 x = 1 ether - f;
        uint256 newPrice = AMMMath.priceYes(10 ether + x - out, 10 ether + x);
        vm.expectEmit(true, true, false, true, address(market));
        emit IPredictionMarket.Bought(alice, YES, 1 ether, f, out, newPrice);
        _buy(alice, YES, 1 ether);
    }

    function test_Sell_EmitsSold() public {
        uint256 out = _buy(alice, YES, 1 ether);
        uint256 rYes = market.reserveYes();
        uint256 rNo = market.reserveNo();
        uint256 r = AMMMath.calcSell(out, rYes, rNo);
        uint256 f = AMMMath.fee(r, 200);
        uint256 newPrice = AMMMath.priceYes(rYes + out - r, rNo - r);
        vm.expectEmit(true, true, false, true, address(market));
        emit IPredictionMarket.Sold(alice, YES, out, r - f, f, newPrice);
        vm.prank(alice);
        market.sell(YES, out, 0);
    }

    // erori

    function test_Buy_RevertWhen_Slippage() public {
        (uint256 out,) = market.quoteBuy(YES, 1 ether);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.SlippageExceeded.selector, out, out + 1));
        market.buy{value: 1 ether}(YES, out + 1);
    }

    function test_Sell_RevertWhen_Slippage() public {
        uint256 out = _buy(alice, YES, 1 ether);
        (uint256 ethOut,) = market.quoteSell(YES, out);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.SlippageExceeded.selector, ethOut, 1 ether));
        market.sell(YES, out, 1 ether);
    }

    function test_Buy_RevertWhen_AfterExpiry() public {
        vm.warp(expiry);
        vm.prank(alice);
        vm.expectRevert(IPredictionMarket.TradingClosed.selector);
        market.buy{value: 1 ether}(YES, 0);
    }

    function test_Sell_RevertWhen_AfterExpiry() public {
        uint256 out = _buy(alice, YES, 1 ether);
        vm.warp(expiry);
        vm.prank(alice);
        vm.expectRevert(IPredictionMarket.TradingClosed.selector);
        market.sell(YES, out, 0);
    }

    function test_RevertWhen_InvalidOutcome() public {
        vm.startPrank(alice);
        vm.expectRevert(IPredictionMarket.InvalidOutcome.selector);
        market.buy{value: 1 ether}(2, 0);
        vm.expectRevert(IPredictionMarket.InvalidOutcome.selector);
        market.sell(2, 1, 0);
        vm.stopPrank();
        vm.expectRevert(IPredictionMarket.InvalidOutcome.selector);
        market.quoteBuy(2, 1 ether);
        vm.expectRevert(IPredictionMarket.InvalidOutcome.selector);
        market.quoteSell(2, 1 ether);
    }

    function test_RevertWhen_ZeroAmount() public {
        vm.startPrank(alice);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        market.buy(YES, 0);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        market.sell(YES, 0, 0);
        vm.stopPrank();
    }

    // simulez retragerea totala, removeLiquidity e inca stub (P2-04)
    function test_RevertWhen_NoLiquidity() public {
        stdstore.target(address(market)).sig("totalShares()").checked_write(uint256(1000));
        vm.startPrank(alice);
        vm.expectRevert(IPredictionMarket.NoLiquidity.selector);
        market.buy{value: 1 ether}(YES, 0);
        vm.expectRevert(IPredictionMarket.NoLiquidity.selector);
        market.sell(YES, 1, 0);
        vm.stopPrank();
        vm.expectRevert(IPredictionMarket.NoLiquidity.selector);
        market.quoteBuy(YES, 1 ether);
        vm.expectRevert(IPredictionMarket.NoLiquidity.selector);
        market.quoteSell(YES, 1 ether);
    }

    function test_Sell_RevertWhen_NoTokens() public {
        vm.prank(alice);
        vm.expectPartialRevert(IERC1155Errors.ERC1155InsufficientBalance.selector);
        market.sell(YES, 1 ether, 0);
    }

    // solvabilitate si CEI

    function test_Balance_AtLeastCollateral() public {
        _buy(alice, YES, 1 ether);
        assertGe(address(market).balance, market.collateral());
        uint256 out = _buy(alice, NO, 3 ether);
        assertGe(address(market).balance, market.collateral());
        vm.prank(alice);
        market.sell(NO, out / 2, 0);
        assertGe(address(market).balance, market.collateral());
        // comisioanele raman in contract cat _distributeFee e stub
        assertGt(address(market).balance, market.collateral());
    }

    function test_Buy_UpdatesStateBeforeMint() public {
        ReserveSnooper snooper = new ReserveSnooper(market);
        snooper.buyYes{value: 1 ether}();
        assertEq(snooper.seenReserveYes(), market.reserveYes());
        assertEq(snooper.seenCollateral(), market.collateral());
        assertLt(snooper.seenReserveYes(), 10 ether);
    }

    // split si merge, P1-04

    // pun state ul direct in slot 0, offset 28, pana exista resolve (P3-07)
    function _setState(IPredictionMarket.State st) internal {
        bytes32 slot0 = vm.load(address(market), bytes32(0));
        uint256 cleared = uint256(slot0) & ~(uint256(0xff) << 224);
        vm.store(address(market), bytes32(0), bytes32(cleared | (uint256(uint8(st)) << 224)));
        assertEq(uint8(market.state()), uint8(st));
    }

    function test_Split_MintsBoth() public {
        vm.prank(alice);
        market.split{value: 2 ether}();
        assertEq(token.balanceOf(alice, 0), 2 ether);
        assertEq(token.balanceOf(alice, 1), 2 ether);
        assertEq(market.collateral(), 12 ether);
        // rezervele si pretul nu se schimba
        assertEq(market.reserveYes(), 10 ether);
        assertEq(market.reserveNo(), 10 ether);
        assertEq(market.priceYes(), 0.5e18);
    }

    function test_SplitThenMerge_ReturnsExact() public {
        uint256 before = alice.balance;
        vm.startPrank(alice);
        market.split{value: 3 ether}();
        market.merge(3 ether);
        vm.stopPrank();
        assertEq(alice.balance, before);
        assertEq(token.balanceOf(alice, 0), 0);
        assertEq(token.balanceOf(alice, 1), 0);
        assertEq(market.collateral(), 10 ether);
        assertEq(address(market).balance, 10 ether);
    }

    // DA cumparat + NU din split se pot uni inapoi in eth
    function test_Merge_AfterBuyAndSplit() public {
        vm.startPrank(alice);
        uint256 out = market.buy{value: 1 ether}(YES, 0);
        market.split{value: 1 ether}();
        uint256 before = alice.balance;
        market.merge(1 ether);
        vm.stopPrank();
        assertEq(alice.balance - before, 1 ether);
        assertEq(token.balanceOf(alice, 0), out);
        assertGe(address(market).balance, market.collateral());
    }

    function test_Split_EmitsSplit() public {
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.Split(alice, 1 ether);
        vm.prank(alice);
        market.split{value: 1 ether}();
    }

    function test_Merge_EmitsMerged() public {
        vm.startPrank(alice);
        market.split{value: 1 ether}();
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.Merged(alice, 0.4 ether);
        market.merge(0.4 ether);
        vm.stopPrank();
    }

    function test_Merge_RevertWhen_NoTokens() public {
        vm.prank(alice);
        vm.expectPartialRevert(IERC1155Errors.ERC1155InsufficientBalance.selector);
        market.merge(1 ether);
    }

    // am doar DA din buy, imi lipseste NU
    function test_Merge_RevertWhen_OnlyOneSide() public {
        vm.startPrank(alice);
        uint256 out = market.buy{value: 1 ether}(YES, 0);
        vm.expectPartialRevert(IERC1155Errors.ERC1155InsufficientBalance.selector);
        market.merge(out);
        vm.stopPrank();
    }

    function test_Split_RevertWhen_AfterExpiry() public {
        vm.warp(expiry);
        vm.prank(alice);
        vm.expectRevert(IPredictionMarket.TradingClosed.selector);
        market.split{value: 1 ether}();
    }

    function test_Merge_WorksAfterExpiry() public {
        vm.prank(alice);
        market.split{value: 1 ether}();
        vm.warp(expiry);
        vm.prank(alice);
        market.merge(1 ether);
        assertEq(token.balanceOf(alice, 0), 0);
    }

    function test_SplitMerge_RevertWhen_Zero() public {
        vm.startPrank(alice);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        market.split();
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        market.merge(0);
        vm.stopPrank();
    }

    function test_SplitMerge_RevertWhen_NotOpen() public {
        vm.prank(alice);
        market.split{value: 1 ether}();
        _setState(IPredictionMarket.State.Resolved);
        vm.startPrank(alice);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.WrongState.selector, IPredictionMarket.State.Resolved));
        market.split{value: 1 ether}();
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.WrongState.selector, IPredictionMarket.State.Resolved));
        market.merge(1 ether);
        vm.stopPrank();
    }

    // receive reintra in merge, nonReentrant da revert, deci _sendEth da TransferFailed
    function test_Merge_RevertWhen_Reentrant() public {
        MergeReentrant attacker = new MergeReentrant(market);
        vm.expectRevert(IPredictionMarket.TransferFailed.selector);
        attacker.attack{value: 2 ether}();
        assertEq(market.collateral(), 10 ether);
        assertEq(address(market).balance, 10 ether);
    }

    function testFuzz_SplitMerge_Exact(uint256 v, uint256 m) public {
        v = bound(v, 1, 50 ether);
        m = bound(m, 1, v);
        uint256 before = alice.balance;
        vm.startPrank(alice);
        market.split{value: v}();
        market.merge(m);
        vm.stopPrank();
        assertEq(before - alice.balance, v - m);
        assertEq(token.balanceOf(alice, 0), v - m);
        assertEq(token.balanceOf(alice, 1), v - m);
        assertEq(market.collateral(), 10 ether + v - m);
        assertEq(address(market).balance, market.collateral());
    }

    // fuzz: dus intors nu aduce profit si piata ramane solvabila
    function testFuzz_BuySell_NoProfitAndSolvent(uint256 value, bool yes) public {
        value = bound(value, 1e12, 50 ether);
        uint8 outcome = yes ? YES : NO;
        uint256 out = _buy(alice, outcome, value);
        vm.prank(alice);
        uint256 ethOut = market.sell(outcome, out, 0);
        assertLe(ethOut, value);
        assertGe(address(market).balance, market.collateral());
        uint256 p = market.priceYes();
        assertGt(p, 0);
        assertLt(p, 1e18);
    }
}
