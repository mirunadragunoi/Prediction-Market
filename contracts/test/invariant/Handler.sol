// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IPredictionMarket} from "../../src/interfaces/IPredictionMarket.sol";
import {OutcomeToken} from "../../src/OutcomeToken.sol";
import {PredictionMarket} from "../../src/PredictionMarket.sol";
import {MockPriceFeed} from "../mocks/MockPriceFeed.sol";

// actiuni la intamplare pe o piata, cu sume mereu valide
// dupa resolve sau cancel raman doar removeLiquidity, claimFees si redeem
contract Handler is Test {
    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;
    uint256 internal constant LOCKED_SHARES = 1000;

    PredictionMarket public market;
    OutcomeToken public token;
    MockPriceFeed public feed;
    address[] internal users;
    uint256 internal immutable yesId;
    uint256 internal immutable noId;

    // tot ce a intrat si a iesit din piata, din msg.value si din valorile intoarse de contract
    uint256 public ethDeposited;
    uint256 public ethWithdrawn;
    uint256 internal finishAttempts;

    constructor(
        PredictionMarket _market,
        OutcomeToken _token,
        MockPriceFeed _feed,
        address creator,
        uint256 initialDeposit
    ) {
        market = _market;
        token = _token;
        feed = _feed;
        yesId = _market.marketId() * 2;
        noId = yesId + 1;
        ethDeposited = initialDeposit;

        users.push(creator);
        users.push(makeAddr("alice"));
        users.push(makeAddr("bob"));
        users.push(makeAddr("dan"));
        for (uint256 i = 0; i < users.length; i++) {
            vm.deal(users[i], 1_000_000 ether);
        }
    }

    function getUsers() external view returns (address[] memory) {
        return users;
    }

    function buy(uint256 userSeed, bool yes, uint256 value) external {
        if (!_isOpen() || !_hasLiquidity()) return;
        value = bound(value, 1, 50 ether);
        ethDeposited += value;
        vm.prank(_user(userSeed));
        market.buy{value: value}(yes ? YES : NO, 0);
    }

    function sell(uint256 userSeed, bool yes, uint256 amount) external {
        if (!_isOpen() || !_hasLiquidity()) return;
        address user = _user(userSeed);
        uint256 balance = token.balanceOf(user, yes ? yesId : noId);
        if (balance == 0) return;
        vm.prank(user);
        ethWithdrawn += market.sell(yes ? YES : NO, bound(amount, 1, balance), 0);
    }

    function split(uint256 userSeed, uint256 value) external {
        if (!_isOpen()) return;
        value = bound(value, 1, 50 ether);
        ethDeposited += value;
        vm.prank(_user(userSeed));
        market.split{value: value}();
    }

    function merge(uint256 userSeed, uint256 amount) external {
        if (!_isOpen()) return;
        address user = _user(userSeed);
        uint256 yesBalance = token.balanceOf(user, yesId);
        uint256 noBalance = token.balanceOf(user, noId);
        uint256 pairs = yesBalance < noBalance ? yesBalance : noBalance;
        if (pairs == 0) return;
        amount = bound(amount, 1, pairs);
        ethWithdrawn += amount;
        vm.prank(user);
        market.merge(amount);
    }

    // o suma prea mica pt un share da InsufficientShares, orice alt revert e o problema
    function addLiquidity(uint256 userSeed, uint256 value) external {
        if (!_isOpen()) return;
        value = bound(value, 1, 50 ether);
        vm.prank(_user(userSeed));
        try market.addLiquidity{value: value}(0) {
            ethDeposited += value;
        } catch (bytes memory reason) {
            assertEq(bytes4(reason), IPredictionMarket.InsufficientShares.selector);
        }
    }

    // removeLiquidity nu intoarce suma, o iau din balanta userului
    function removeLiquidity(uint256 userSeed, uint256 amount) external {
        address user = _user(userSeed);
        uint256 owned = market.shares(user);
        if (owned == 0) return;
        uint256 before = user.balance;
        vm.prank(user);
        market.removeLiquidity(bound(amount, 1, owned), 0);
        ethWithdrawn += user.balance - before;
    }

    function claimFees(uint256 userSeed) external {
        vm.prank(_user(userSeed));
        ethWithdrawn += market.claimFees();
    }

    // cat e Open raman inainte de expiry, altfel restul actiunilor ar da TradingClosed
    // peste expiry sar doar resolve si cancel
    function warp(uint256 time) external {
        if (!_isOpen()) return;
        uint256 last = market.expiry() - 1;
        uint256 next = block.timestamp + bound(time, 1, 6 hours);
        vm.warp(next < last ? next : last);
    }

    // primul pret de dupa expiry, in orice moment acceptat de contract
    function resolve(bool yesWins, uint256 delay, uint256 diff) external {
        if (!_canFinish()) return;
        vm.warp(market.expiry() + bound(delay, 0, market.MAX_ORACLE_DELAY()));
        int256 strike = market.strike();
        // la egalitate castiga DA
        int256 change = int256(bound(diff, yesWins ? 0 : 1, uint256(strike) - 1));
        feed.updateAnswer(yesWins ? strike + change : strike - change);
        market.resolve(feed.latestRound());
    }

    // nimeni nu a rezolvat la timp
    function cancel(uint256 delay) external {
        if (!_canFinish()) return;
        vm.warp(market.expiry() + market.RESOLVE_WINDOW() + bound(delay, 0, 30 days));
        market.cancel();
    }

    function redeem(uint256 userSeed) external {
        if (_isOpen()) return;
        address user = _user(userSeed);
        if (token.balanceOf(user, yesId) + token.balanceOf(user, noId) == 0) return;
        vm.prank(user);
        ethWithdrawn += market.redeem();
    }

    // primele incercari le ignor, ca piata sa stea deschisa cam jumatate din actiuni
    function _canFinish() internal returns (bool) {
        return _isOpen() && ++finishAttempts > 4;
    }

    function _isOpen() internal view returns (bool) {
        return market.state() == IPredictionMarket.State.Open;
    }

    function _user(uint256 seed) internal view returns (address) {
        return users[seed % users.length];
    }

    function _hasLiquidity() internal view returns (bool) {
        return market.totalShares() > LOCKED_SHARES;
    }
}
