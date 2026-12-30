// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {IPriceFeed} from "../src/interfaces/IPriceFeed.sol";
import {BaseTest} from "./utils/BaseTest.sol";

contract MarketResolutionTest is BaseTest {
    function _expectWrongState(IPredictionMarket.State current) internal {
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.WrongState.selector, current));
    }

    function _redeem(address user) internal returns (uint256) {
        vm.prank(user);
        return market.redeem();
    }

    // scot tot ce are un lp sau un trader dupa rezolvare
    function _exit(address user) internal {
        uint256 owned = market.shares(user);
        vm.startPrank(user);
        if (owned > 0) market.removeLiquidity(owned, 0);
        if (token.balanceOf(user, yesId) + token.balanceOf(user, noId) > 0) market.redeem();
        market.claimFees();
        vm.stopPrank();
    }

    // resolve

    function test_Resolve_YesWins_WhenAboveStrike() public {
        _resolveWith(STRIKE + 1);
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Resolved));
        assertEq(market.winningOutcome(), YES);
    }

    function test_Resolve_NoWins_WhenBelowStrike() public {
        _resolveWith(STRIKE - 1);
        assertEq(market.winningOutcome(), NO);
    }

    function test_Resolve_YesWins_WhenEqualToStrike() public {
        _resolveWith(STRIKE);
        assertEq(market.winningOutcome(), YES);
    }

    function test_Resolve_EmitsEvent_ByAnyone() public {
        vm.warp(expiry + 1);
        feed.updateAnswer(4000e8);
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.MarketResolved(YES, 4000e8, 2);
        vm.prank(bob);
        market.resolve(2);
    }

    // ambele capete ale intervalului sunt acceptate
    function test_Resolve_AcceptsRoundAtExpiry() public {
        vm.warp(expiry);
        feed.updateAnswer(4000e8);
        market.resolve(2);
        assertEq(market.winningOutcome(), YES);
    }

    function test_Resolve_AcceptsRoundAtMaxDelay() public {
        vm.warp(expiry + market.MAX_ORACLE_DELAY());
        feed.updateAnswer(4000e8);
        market.resolve(2);
        assertEq(market.winningOutcome(), YES);
    }

    // primul round ramane valid si daca intre timp au aparut altele
    function test_Resolve_FirstRound_AfterLaterRounds() public {
        vm.warp(expiry + 1);
        feed.updateAnswer(3000e8);
        vm.warp(expiry + 2 hours);
        feed.updateAnswer(4000e8);
        market.resolve(2);
        assertEq(market.winningOutcome(), NO);
    }

    function test_Resolve_RevertWhen_BeforeExpiry() public {
        vm.warp(expiry - 1);
        vm.expectRevert(IPredictionMarket.TooEarly.selector);
        market.resolve(1);
    }

    function test_Resolve_RevertWhen_RoundBeforeExpiry() public {
        vm.warp(expiry - 1);
        feed.updateAnswer(4000e8);
        vm.warp(expiry + 1);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(2);
    }

    // altfel cineva ar putea astepta un pret care ii convine
    function test_Resolve_RevertWhen_NotFirstRound() public {
        vm.warp(expiry);
        feed.updateAnswer(3000e8);
        vm.warp(expiry + 1 hours);
        feed.updateAnswer(4000e8);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(3);
    }

    function test_Resolve_RevertWhen_RoundTooLate() public {
        vm.warp(expiry + market.MAX_ORACLE_DELAY() + 1);
        feed.updateAnswer(4000e8);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(2);
    }

    function test_Resolve_RevertWhen_RoundMissing() public {
        vm.warp(expiry + 1);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(2);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(0);
    }

    function test_Resolve_RevertWhen_PreviousRoundMissing() public {
        vm.warp(expiry + 1);
        feed.setRound(10, 4000e8, block.timestamp);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(10);
    }

    // unele feed uri intorc 0 in loc de revert
    function test_Resolve_RevertWhen_PreviousRoundIsZero() public {
        vm.warp(expiry + 1);
        feed.updateAnswer(4000e8);
        vm.mockCall(
            address(feed),
            abi.encodeCall(IPriceFeed.getRoundData, (1)),
            abi.encode(uint80(1), int256(0), 0, 0, uint80(0))
        );
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(2);
    }

    function test_Resolve_RevertWhen_PriceNotPositive() public {
        vm.warp(expiry + 1);
        feed.updateAnswer(0);
        vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(2);
    }

    function test_Resolve_RevertWhen_Twice() public {
        _resolveWith(4000e8);
        _expectWrongState(IPredictionMarket.State.Resolved);
        market.resolve(2);
    }

    // orice round ar incerca cineva, merge doar primul de dupa expiry
    function testFuzz_Resolve_OnlyFirstRound(uint256[8] memory gaps, uint80 tried) public {
        uint80 first;
        for (uint256 i = 0; i < gaps.length; i++) {
            vm.warp(block.timestamp + bound(gaps[i], 1, 23 hours) + (i == 3 ? 6 days : 0));
            feed.updateAnswer(4000e8);
            if (first == 0 && block.timestamp >= expiry) first = feed.latestRound();
        }
        vm.assume(first != 0);
        (,,, uint256 updatedAt,) = feed.getRoundData(first);
        bool onTime = updatedAt <= expiry + market.MAX_ORACLE_DELAY();

        tried = uint80(bound(tried, 0, feed.latestRound() + 1));
        if (tried != first || !onTime) vm.expectRevert(IPredictionMarket.InvalidRound.selector);
        market.resolve(tried);
    }

    // cancel

    function test_Cancel_AfterWindow() public {
        vm.warp(expiry + market.RESOLVE_WINDOW());
        vm.expectEmit(address(market));
        emit IPredictionMarket.MarketCancelled();
        vm.prank(bob);
        market.cancel();
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Cancelled));
    }

    function test_Cancel_RevertWhen_TooEarly() public {
        vm.warp(expiry + market.RESOLVE_WINDOW() - 1);
        vm.expectRevert(IPredictionMarket.TooEarly.selector);
        market.cancel();
    }

    function test_Cancel_RevertWhen_Resolved() public {
        _resolveWith(4000e8);
        vm.warp(expiry + market.RESOLVE_WINDOW());
        _expectWrongState(IPredictionMarket.State.Resolved);
        market.cancel();
    }

    function test_Resolve_RevertWhen_Cancelled() public {
        vm.warp(expiry + 1);
        feed.updateAnswer(4000e8);
        _cancel();
        _expectWrongState(IPredictionMarket.State.Cancelled);
        market.resolve(2);
    }

    // redeem

    function test_Redeem_WinnerGetsOneEthPerToken() public {
        uint256 won = _buy(alice, YES, 1 ether);
        _resolveWith(4000e8);

        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.Redeemed(alice, won, 0, won);
        assertEq(_redeem(alice), won);
        assertEq(alice.balance, 99 ether + won);
        assertEq(token.balanceOf(alice, yesId), 0);
        assertEq(market.collateral(), 10.98 ether - won);
    }

    function test_Redeem_LoserGetsNothing() public {
        _buy(bob, NO, 1 ether);
        _resolveWith(4000e8);
        assertEq(_redeem(bob), 0);
        assertEq(bob.balance, 99 ether);
        assertEq(token.balanceOf(bob, noId), 0);
    }

    // cu ambele tokenuri se plateste doar partea castigatoare, dar se ard amandoua
    function test_Redeem_BurnsBothSides() public {
        vm.prank(alice);
        market.split{value: 2 ether}();
        uint256 extraNo = _buy(alice, NO, 1 ether);
        _resolveWith(3000e8);
        assertEq(_redeem(alice), 2 ether + extraNo);
        assertEq(token.balanceOf(alice, yesId), 0);
        assertEq(token.balanceOf(alice, noId), 0);
    }

    function test_Redeem_HalfAfterCancel() public {
        uint256 aliceYes = _buy(alice, YES, 1 ether);
        uint256 bobNo = _buy(bob, NO, 1 ether);
        _cancel();
        assertEq(_redeem(alice), aliceYes / 2);
        assertEq(_redeem(bob), bobNo / 2);
    }

    // tokenurile sunt erc1155, deci le poate rascumpara cine le are la final
    function test_Redeem_AfterTransfer() public {
        uint256 won = _buy(alice, YES, 1 ether);
        vm.prank(alice);
        token.safeTransferFrom(alice, bob, yesId, won, "");
        _resolveWith(4000e8);
        assertEq(_redeem(bob), won);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        _redeem(alice);
    }

    function test_Redeem_RevertWhen_Open() public {
        _buy(alice, YES, 1 ether);
        vm.warp(expiry + 1);
        _expectWrongState(IPredictionMarket.State.Open);
        _redeem(alice);
    }

    function test_Redeem_RevertWhen_Twice() public {
        _buy(alice, YES, 1 ether);
        _resolveWith(4000e8);
        _redeem(alice);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        _redeem(alice);
    }

    // o piata nu poate plati tokenurile altei piete
    function test_Redeem_IgnoresOtherMarkets() public {
        vm.prank(carla);
        (, address other) = factory.createMarket{value: 1 ether}(address(feed), STRIKE, expiry, "cid2");
        vm.prank(alice);
        IPredictionMarket(other).buy{value: 1 ether}(YES, 0);

        _resolveWith(4000e8);
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        _redeem(alice);
    }

    // toti isi iau banii

    function test_Everyone_ExitsAfterResolve() public {
        _buy(alice, YES, 3 ether);
        vm.prank(bob);
        market.addLiquidity{value: 5 ether}(0);
        _buy(bob, NO, 1 ether);

        _resolveWith(4000e8);
        _exit(alice);
        _exit(bob);
        _exit(carla);
        // raman doar partea shares urilor blocate si rotunjirile
        assertLt(address(market).balance, 10_000);
        assertApproxEqAbs(alice.balance + bob.balance + carla.balance, 300 ether, 10_000);
    }

    // sume si rezultat la intamplare, ordinea iesirii nu conteaza
    function testFuzz_Everyone_Exits(uint256[4] memory amounts, uint8 outcome, uint8 ending, bool lpFirst) public {
        _buy(alice, YES, bound(amounts[0], 1, 20 ether));
        vm.prank(bob);
        market.addLiquidity{value: bound(amounts[1], 0.001 ether, 20 ether)}(0);
        _buy(bob, outcome % 2, bound(amounts[2], 1, 20 ether));
        vm.prank(alice);
        market.split{value: bound(amounts[3], 1, 20 ether)}();

        if (ending % 3 == 0) _cancel();
        else _resolveWith(ending % 3 == 1 ? int256(4000e8) : int256(3000e8));

        if (lpFirst) _exit(carla);
        _exit(alice);
        _exit(bob);
        if (!lpFirst) _exit(carla);

        assertGe(address(market).balance, market.collateral());
        assertLt(address(market).balance, 100_000);
        assertEq(token.totalSupply(yesId) + token.totalSupply(noId), 0);
    }
}
