// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// rezolvare prin chainlink, anulare si rascumparare
abstract contract MarketResolution is MarketBase {
    uint256 public constant RESOLVE_WINDOW = 3 days;
    uint256 public constant MAX_ORACLE_DELAY = 1 days;

    // oricine poate rezolva, dar doar cu primul round publicat dupa expiry
    function resolve(uint80 roundId) external inState(State.Open) {
        if (block.timestamp < expiry) revert TooEarly();
        // altfel roundId - 1 ar da Panic
        if (roundId == 0) revert InvalidRound();

        (int256 answer, uint256 updatedAt) = _readRound(roundId);
        if (updatedAt < expiry || updatedAt > expiry + MAX_ORACLE_DELAY) revert InvalidRound();
        // un pret <= 0 inseamna ca feed ul e stricat, mai bine se anuleaza piata
        if (answer <= 0) revert InvalidRound();

        // round ul anterior trebuie sa fie inainte de expiry, ca nimeni sa nu aleaga un pret convenabil
        (, uint256 prevUpdatedAt) = _readRound(roundId - 1);
        if (prevUpdatedAt >= expiry) revert InvalidRound();

        winningOutcome = answer >= strike ? YES : NO;
        state = State.Resolved;
        emit MarketResolved(winningOutcome, answer, roundId);
    }

    // daca oracolul nu a putut fi folosit la timp, oricine poate anula piata
    function cancel() external inState(State.Open) {
        if (block.timestamp < expiry + RESOLVE_WINDOW) revert TooEarly();
        state = State.Cancelled;
        emit MarketCancelled();
    }

    // ard toate tokenurile lui msg.sender si ii platesc partea castigatoare
    // dupa cancel fiecare token valoreaza 0.5 eth
    function redeem() external nonReentrant returns (uint256 payout) {
        if (state == State.Open) revert WrongState(state);

        uint256 yesAmount = outcomeToken.balanceOf(msg.sender, _tokenId(YES));
        uint256 noAmount = outcomeToken.balanceOf(msg.sender, _tokenId(NO));
        if (yesAmount + noAmount == 0) revert ZeroAmount();

        if (state == State.Cancelled) payout = (yesAmount + noAmount) / 2;
        else payout = winningOutcome == YES ? yesAmount : noAmount;

        // effects si burn inainte de transferul de eth
        collateral -= payout;
        emit Redeemed(msg.sender, yesAmount, noAmount, payout);

        if (yesAmount > 0) outcomeToken.burn(msg.sender, _tokenId(YES), yesAmount);
        if (noAmount > 0) outcomeToken.burn(msg.sender, _tokenId(NO), noAmount);
        if (payout > 0) _sendEth(msg.sender, payout);
    }

    // unele feed uri dau revert pe un round inexistent, altele intorc 0
    // in ambele cazuri vreau aceeasi eroare
    function _readRound(uint80 roundId) private view returns (int256 answer, uint256 updatedAt) {
        try feed.getRoundData(roundId) returns (uint80, int256 a, uint256, uint256 u, uint80) {
            (answer, updatedAt) = (a, u);
        } catch {
            revert InvalidRound();
        }
        if (updatedAt == 0) revert InvalidRound();
    }
}
