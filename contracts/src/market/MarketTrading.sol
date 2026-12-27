// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";
import {AMMMath} from "../libraries/AMMMath.sol";

// amm buy sell si split merge 1:1 cu eth
abstract contract MarketTrading is MarketBase {
    // cumpar outcome cu tot msg.value, comisionul se ia din el
    function buy(uint8 outcome, uint256 minTokensOut)
        external
        payable
        nonReentrant
        inState(State.Open)
        beforeExpiry
        validOutcome(outcome)
        nonZero(msg.value)
        returns (uint256 out)
    {
        _requireLiquidity();
        uint256 f;
        uint256 x;
        (out, f, x) = _quoteBuy(outcome, msg.value);
        if (out < minTokensOut) revert SlippageExceeded(out, minTokensOut);

        // effects si event inainte de mint, mint ul poate apela onERC1155Received
        (uint256 rO, uint256 rA) = _reserves(outcome);
        _setReserves(outcome, rO + x - out, rA + x);
        collateral += x;
        _distributeFee(f);
        emit Bought(msg.sender, outcome, msg.value, f, out, priceYes());

        outcomeToken.mint(msg.sender, _tokenId(outcome), out);
    }

    // vand tokensIn actiuni, primesc eth net de comision
    function sell(uint8 outcome, uint256 tokensIn, uint256 minEthOut)
        external
        nonReentrant
        inState(State.Open)
        beforeExpiry
        validOutcome(outcome)
        nonZero(tokensIn)
        returns (uint256 ethOut)
    {
        _requireLiquidity();
        uint256 f;
        uint256 r;
        (ethOut, f, r) = _quoteSell(outcome, tokensIn);
        if (ethOut < minEthOut) revert SlippageExceeded(ethOut, minEthOut);

        // effects si event inainte de burn si de transferul de eth
        (uint256 rO, uint256 rA) = _reserves(outcome);
        _setReserves(outcome, rO + tokensIn - r, rA - r);
        collateral -= r;
        _distributeFee(f);
        emit Sold(msg.sender, outcome, tokensIn, ethOut, f, priceYes());

        outcomeToken.burn(msg.sender, _tokenId(outcome), tokensIn);
        _sendEth(msg.sender, ethOut);
    }

    // v eth devin v DA + v NU, fara pool si fara comision
    function split() external payable nonReentrant inState(State.Open) beforeExpiry nonZero(msg.value) {
        // collateral inainte de mint, mint ul poate apela onERC1155Received
        collateral += msg.value;
        emit Split(msg.sender, msg.value);

        outcomeToken.mint(msg.sender, _tokenId(YES), msg.value);
        outcomeToken.mint(msg.sender, _tokenId(NO), msg.value);
    }

    // ard amount DA + amount NU si primesc amount eth
    // merge e permis si dupa expiry, cat piata e Open
    function merge(uint256 amount) external nonReentrant inState(State.Open) nonZero(amount) {
        // burn ul da revert daca n am tokenuri, nu are callback
        outcomeToken.burn(msg.sender, _tokenId(YES), amount);
        outcomeToken.burn(msg.sender, _tokenId(NO), amount);
        collateral -= amount;
        emit Merged(msg.sender, amount);

        _sendEth(msg.sender, amount);
    }

    // preview pt frontend, aceleasi calcule ca buy fara sa modific nimic
    function quoteBuy(uint8 outcome, uint256 ethIn)
        external
        view
        validOutcome(outcome)
        returns (uint256 tokensOut, uint256 fee)
    {
        _requireLiquidity();
        (tokensOut, fee,) = _quoteBuy(outcome, ethIn);
    }

    function quoteSell(uint8 outcome, uint256 tokensIn)
        external
        view
        validOutcome(outcome)
        returns (uint256 ethOut, uint256 fee)
    {
        _requireLiquidity();
        (ethOut, fee,) = _quoteSell(outcome, tokensIn);
    }

    // pretul DA scalat 1e18
    function priceYes() public view returns (uint256) {
        return AMMMath.priceYes(reserveYes, reserveNo);
    }

    // au ramas doar shares urile blocate, 01 sectiunea 6.6
    function _requireLiquidity() internal view {
        if (totalShares <= LOCKED_SHARES) revert NoLiquidity();
    }

    // out = actiuni primite, f = comision, x = eth net care intra in pool
    function _quoteBuy(uint8 outcome, uint256 ethIn) internal view returns (uint256 out, uint256 f, uint256 x) {
        f = AMMMath.fee(ethIn, feeBps);
        x = ethIn - f;
        (uint256 rO, uint256 rA) = _reserves(outcome);
        out = AMMMath.calcBuy(x, rO, rA);
    }

    // ethOut = eth net pt vanzator, f = comision, r = eth brut scos din pool
    function _quoteSell(uint8 outcome, uint256 tokensIn)
        internal
        view
        returns (uint256 ethOut, uint256 f, uint256 r)
    {
        (uint256 rO, uint256 rA) = _reserves(outcome);
        r = AMMMath.calcSell(tokensIn, rO, rA);
        f = AMMMath.fee(r, feeBps);
        ethOut = r - f;
    }

    // rezerva outcome ului si a celuilalt
    function _reserves(uint8 outcome) internal view returns (uint256 rO, uint256 rA) {
        return outcome == YES ? (reserveYes, reserveNo) : (reserveNo, reserveYes);
    }

    function _setReserves(uint8 outcome, uint256 rO, uint256 rA) internal {
        if (outcome == YES) {
            reserveYes = rO;
            reserveNo = rA;
        } else {
            reserveNo = rO;
            reserveYes = rA;
        }
    }
}
