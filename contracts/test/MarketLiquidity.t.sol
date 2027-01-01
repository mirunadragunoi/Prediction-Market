// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {BaseTest} from "./utils/BaseTest.sol";

contract MarketLiquidityTest is BaseTest {
    uint256 internal constant LOCKED = 1000;

    // fuzz ul cheltuie mai mult de 100 eth, iar carla a pus deja 10 in piata
    function setUp() public override {
        super.setUp();
        vm.deal(alice, 1000 ether);
        vm.deal(bob, 1000 ether);
        vm.deal(carla, 990 ether);
    }

    function _add(address user, uint256 amount) internal returns (uint256) {
        vm.prank(user);
        return market.addLiquidity{value: amount}(0);
    }

    function _remove(address user, uint256 amount) internal {
        vm.prank(user);
        market.removeLiquidity(amount, 0);
    }

    function _claim(address user) internal returns (uint256) {
        vm.prank(user);
        return market.claimFees();
    }

    function _redeem(address user) internal returns (uint256) {
        vm.prank(user);
        return market.redeem();
    }

    function _checkInvariants() internal view {
        assertEq(market.reserveYes() + token.totalSupply(yesId), market.collateral());
        assertEq(market.reserveNo() + token.totalSupply(noId), market.collateral());
        uint256 fees = market.pendingFees(alice) + market.pendingFees(bob) + market.pendingFees(carla)
            + market.pendingFees(address(0));
        assertGe(address(market).balance, market.collateral() + fees);
    }

    function test_AddLiquidity_KeepsPrice() public {
        _buy(alice, YES, 1 ether);
        uint256 priceBefore = market.priceYes();
        _add(bob, 2 ether);
        assertApproxEqAbs(market.priceYes(), priceBefore, 1);
    }

    // exemplul cu Bob din docs/01 sectiunea 4
    function test_AddLiquidity_SendsExtraTokens() public {
        _buy(alice, YES, 1 ether);
        assertApproxEqAbs(market.reserveYes(), 9.1075 ether, 0.0001 ether);
        assertEq(market.reserveNo(), 10.98 ether);
        uint256 minted = _add(bob, 2 ether);
        assertApproxEqAbs(minted, 1.8215 ether, 0.0001 ether);
        assertEq(market.shares(bob), minted);
        assertApproxEqAbs(token.balanceOf(bob, yesId), 0.3411 ether, 0.0001 ether);
        assertEq(token.balanceOf(bob, noId), 0);
    }

    function test_AddLiquidity_EmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.LiquidityAdded(bob, 2 ether, 2 ether);
        _add(bob, 2 ether);
    }

    function test_AddLiquidity_AcceptsExactMinShares() public {
        vm.prank(bob);
        assertEq(market.addLiquidity{value: 2 ether}(2 ether), 2 ether);
    }

    function test_AddLiquidity_RevertWhen_BelowMinShares() public {
        vm.prank(bob);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.SlippageExceeded.selector, 2 ether, 2 ether + 1));
        market.addLiquidity{value: 2 ether}(2 ether + 1);
    }

    function test_AddLiquidity_RevertWhen_ZeroAmount() public {
        vm.expectRevert(IPredictionMarket.ZeroAmount.selector);
        _add(bob, 0);
    }

    function test_AddLiquidity_RevertWhen_Expired() public {
        vm.warp(expiry);
        vm.expectRevert(IPredictionMarket.TradingClosed.selector);
        _add(bob, 1 ether);
    }

    function test_AddLiquidity_RevertWhen_Resolved() public {
        _resolveWith(STRIKE);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.WrongState.selector, IPredictionMarket.State.Resolved));
        _add(bob, 1 ether);
    }

    function test_AddLiquidity_RevertWhen_ZeroShares() public {
        _remove(carla, market.shares(carla) - 1);
        _buy(carla, YES, 10 ether);
        vm.expectRevert(IPredictionMarket.InsufficientShares.selector);
        _add(bob, 1 gwei);
    }

    // carla lasa un singur share si umfla rezervele, bob trebuie sa isi poata lua totusi banii inapoi
    function test_AddLiquidity_SoleLpCannotTakeDeposit() public {
        _remove(carla, market.shares(carla) - 1);
        _buy(carla, YES, 10 ether);

        uint256 minted = _add(bob, 5 ether);
        _remove(bob, minted);

        // perechile DA + NU le schimb in eth, ca sa vad exact cat recupereaza
        uint256 yes = token.balanceOf(bob, yesId);
        uint256 no = token.balanceOf(bob, noId);
        vm.prank(bob);
        market.merge(yes < no ? yes : no);
        assertGt(bob.balance, 999.98 ether);
    }

    function test_AddLiquidity_WorksAfterAllLeft() public {
        _remove(carla, market.shares(carla));
        assertEq(market.totalShares(), LOCKED);

        _add(bob, 2 ether);
        assertGt(_buy(alice, YES, 1 ether), 0);
        _checkInvariants();
    }

    function test_RemoveLiquidity_ReturnsEth() public {
        _remove(carla, 4 ether);
        assertEq(carla.balance, 994 ether);
        assertEq(market.collateral(), 6 ether);
        assertEq(market.shares(carla), 6 ether - LOCKED);
    }

    function test_RemoveLiquidity_SendsExtraTokens() public {
        _buy(alice, YES, 1 ether);
        uint256 reserveYes = market.reserveYes();
        uint256 reserveNo = market.reserveNo();
        _remove(carla, 5 ether);
        assertEq(carla.balance, 990 ether + reserveYes / 2);
        assertEq(token.balanceOf(carla, noId), reserveNo / 2 - reserveYes / 2);
        assertEq(token.balanceOf(carla, yesId), 0);
    }

    function test_RemoveLiquidity_WorksAfterExpiry() public {
        vm.warp(expiry);
        _remove(carla, 4 ether);
        assertEq(carla.balance, 994 ether);
    }

    function test_RemoveLiquidity_OnlyTokensAfterResolved() public {
        _resolveWith(STRIKE);
        _remove(carla, 4 ether);
        assertEq(carla.balance, 990 ether);
        assertEq(token.balanceOf(carla, yesId), 4 ether);
        assertEq(token.balanceOf(carla, noId), 4 ether);

        assertEq(_redeem(carla), 4 ether);
        assertEq(carla.balance, 994 ether);
    }

    // pe un pool dezechilibrat lp ul primeste la redeem doar partea castigatoare
    function test_RemoveLiquidity_RedeemAfterResolved_Unbalanced() public {
        _buy(alice, YES, 1 ether);
        uint256 reserveYes = market.reserveYes();
        _resolveWith(STRIKE);
        _remove(carla, 5 ether);
        assertEq(token.balanceOf(carla, yesId), reserveYes / 2);
        assertEq(_redeem(carla), reserveYes / 2);
    }

    function test_RemoveLiquidity_RedeemHalfAfterCancelled() public {
        _buy(alice, YES, 1 ether);
        uint256 reserveYes = market.reserveYes();
        uint256 reserveNo = market.reserveNo();
        _cancel();
        _remove(carla, 5 ether);
        assertEq(carla.balance, 990 ether);
        assertEq(_redeem(carla), (reserveYes / 2 + reserveNo / 2) / 2);
    }

    // carla pune 10 eth, alice cumpara DA cu 1 eth, iar carla iese cu tot
    // daca iese DA pierde cat a castigat alice, daca iese NU castiga cat a platit alice
    function test_RemoveLiquidity_All_MatchesTraderResult() public {
        uint256 out = _buy(alice, YES, 1 ether);
        uint256 yesLeft = market.reserveYes();
        uint256 noLeft = market.reserveNo();
        _remove(carla, market.shares(carla));

        // share urile blocate raman cu partea lor, putin peste 1 wei de fiecare
        uint256 ethOut = carla.balance - 990 ether;
        assertApproxEqAbs(ethOut, yesLeft, 2 * LOCKED);
        assertEq(token.balanceOf(carla, yesId), 0);
        assertApproxEqAbs(ethOut + token.balanceOf(carla, noId), noLeft, 2 * LOCKED);

        // 0.98 eth e ce a intrat in pool, restul e comisionul
        assertApproxEqAbs(ethOut, 10.98 ether - out, 2 * LOCKED);
        assertEq(noLeft, 10.98 ether);
        assertApproxEqAbs(_claim(carla), 0.02 ether, 10);
        _checkInvariants();
    }

    function test_RemoveLiquidity_RevertWhen_MinEthOutAfterResolved() public {
        _resolveWith(STRIKE);
        vm.prank(carla);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.SlippageExceeded.selector, 0, 1));
        market.removeLiquidity(4 ether, 1);
    }

    function test_RemoveLiquidity_RevertWhen_BelowMinEthOut() public {
        vm.prank(carla);
        vm.expectRevert(abi.encodeWithSelector(IPredictionMarket.SlippageExceeded.selector, 4 ether, 4 ether + 1));
        market.removeLiquidity(4 ether, 4 ether + 1);
    }

    function test_RemoveLiquidity_EmitsEvent() public {
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.LiquidityRemoved(carla, 4 ether, 4 ether, 0, 0);
        _remove(carla, 4 ether);
    }

    // dupa un buy pleaca si eth, si tokenuri, deci verific toate argumentele
    function test_RemoveLiquidity_EmitsEvent_Unbalanced() public {
        _buy(alice, YES, 1 ether);
        uint256 yesOut = market.reserveYes() / 2;
        uint256 noOut = market.reserveNo() / 2;
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.LiquidityRemoved(carla, 5 ether, yesOut, 0, noOut - yesOut);
        _remove(carla, 5 ether);
    }

    function test_RemoveLiquidity_RevertWhen_NotEnoughShares() public {
        uint256 tooMany = market.shares(carla) + 1;
        vm.expectRevert(IPredictionMarket.InsufficientShares.selector);
        _remove(carla, tooMany);
    }

    // pierd cativa wei pt ca o parte mica din comision e a share urilor blocate
    function test_ClaimFees_FromBuyAndSell() public {
        uint256 out = _buy(alice, YES, 1 ether);
        (, uint256 sellFee) = market.quoteSell(YES, out);
        vm.prank(alice);
        market.sell(YES, out, 0);

        assertApproxEqAbs(_claim(carla), 0.02 ether + sellFee, 10);
        assertApproxEqAbs(carla.balance, 990.02 ether + sellFee, 10);
    }

    function test_ClaimFees_SecondTimePaysNothing() public {
        _buy(alice, YES, 1 ether);
        assertGt(_claim(carla), 0);
        assertEq(_claim(carla), 0);
    }

    function test_ClaimFees_EmitsEvent() public {
        _buy(alice, YES, 1 ether);
        uint256 amount = market.pendingFees(carla);
        vm.expectEmit(true, false, false, true, address(market));
        emit IPredictionMarket.FeesClaimed(carla, amount);
        _claim(carla);
    }

    function test_PendingFees_SplitByShares() public {
        _add(bob, 30 ether);
        _buy(alice, YES, 1 ether);
        assertApproxEqAbs(market.pendingFees(carla), 0.005 ether, 10);
        assertApproxEqAbs(market.pendingFees(bob), 0.015 ether, 10);
    }

    function test_PendingFees_EqualForEqualShares() public {
        _add(bob, 10 ether);
        vm.prank(carla);
        market.addLiquidity{value: LOCKED}(0);
        assertEq(market.shares(bob), market.shares(carla));

        _buy(alice, YES, 1 ether);
        _buy(alice, NO, 2 ether);
        assertGt(market.pendingFees(bob), 0);
        assertEq(market.pendingFees(bob), market.pendingFees(carla));
    }

    function test_PendingFees_LaterLpGetsNoOldFees() public {
        _buy(alice, YES, 1 ether);
        _add(bob, 2 ether);
        assertEq(market.pendingFees(bob), 0);

        _buy(alice, YES, 1 ether);
        assertGt(market.pendingFees(bob), 0);
    }

    function test_PendingFees_KeptAfterAdd() public {
        _buy(alice, YES, 1 ether);
        uint256 pending = market.pendingFees(carla);
        _add(carla, 5 ether);
        assertEq(market.pendingFees(carla), pending);
    }

    function test_PendingFees_KeptAfterRemove() public {
        _buy(alice, YES, 1 ether);
        uint256 pending = market.pendingFees(carla);
        _remove(carla, market.shares(carla));
        assertEq(market.pendingFees(carla), pending);
        assertEq(_claim(carla), pending);
    }

    // la sume de cativa wei rotunjirile conteaza, deci contractul nu are voie sa promita mai mult decat are
    function testFuzz_ClaimFees_TinyTradesStaySolvent(uint256 firstBuy, uint256 secondBuy, uint256[10] memory amounts)
        public
    {
        vm.prank(carla);
        (, address created) = factory.createMarket{value: 0.01 ether}(address(feed), STRIKE, expiry, "cid");
        market = PredictionMarket(created);

        _buy(alice, YES, bound(firstBuy, 1, 10_000));
        address[10] memory lps;
        for (uint256 i = 0; i < lps.length; i++) {
            lps[i] = makeAddr(string.concat("lp", vm.toString(i)));
            vm.deal(lps[i], 1 ether);
            _add(lps[i], bound(amounts[i], 0.0001 ether, 1 ether));
        }
        _buy(alice, YES, bound(secondBuy, 1, 10_000));

        uint256 fees = market.pendingFees(carla);
        for (uint256 i = 0; i < lps.length; i++) {
            fees += market.pendingFees(lps[i]);
        }
        assertGe(address(market).balance, market.collateral() + fees);

        _claim(carla);
        for (uint256 i = 0; i < lps.length; i++) {
            _claim(lps[i]);
        }
        assertGe(address(market).balance, market.collateral());
    }

    // 20 de actiuni la intamplare, dupa fiecare verific ca piata isi poate plati datoriile
    function testFuzz_RandomActions(uint256[20] memory seeds) public {
        address[3] memory users = [alice, bob, carla];
        for (uint256 i = 0; i < seeds.length; i++) {
            uint256 seed = seeds[i];
            address user = users[seed % 3];
            uint8 outcome = uint8((seed >> 8) % 2);
            _randomAction((seed >> 16) % 5, user, outcome, seed >> 32);
            _checkInvariants();
        }
    }

    function _randomAction(uint256 action, address user, uint8 outcome, uint256 random) internal {
        bool canTrade = market.totalShares() > LOCKED;
        if (action == 0 && canTrade) {
            _buy(user, outcome, bound(random, 1, 40 ether));
        } else if (action == 1 && canTrade) {
            uint256 balance = token.balanceOf(user, yesId + outcome);
            if (balance == 0) return;
            vm.prank(user);
            market.sell(outcome, bound(random, 1, balance), 0);
        } else if (action == 2) {
            // sumele prea mici pt un share dau revert, altceva nu am voie sa primesc
            vm.prank(user);
            try market.addLiquidity{value: bound(random, 1, 40 ether)}(0) {}
            catch (bytes memory reason) {
                assertEq(bytes4(reason), IPredictionMarket.InsufficientShares.selector);
            }
        } else if (action == 3) {
            _remove(user, bound(random, 0, market.shares(user)));
        } else if (action == 4) {
            _claim(user);
        }
    }
}
