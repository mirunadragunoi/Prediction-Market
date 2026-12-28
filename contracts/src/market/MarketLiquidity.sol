// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";
import {AMMMath} from "../libraries/AMMMath.sol";

// lichiditate si comisioane lp
abstract contract MarketLiquidity is MarketBase {
    // minShares ma apara daca se muta pretul inainte sa intre tx mea
    function addLiquidity(uint256 minShares)
        external
        payable
        nonReentrant
        inState(State.Open)
        beforeExpiry
        nonZero(msg.value)
        returns (uint256 sharesMinted)
    {
        sharesMinted = _addLiquidity(msg.sender, msg.value);
        if (sharesMinted < minShares) revert SlippageExceeded(sharesMinted, minShares);
    }

    // merge in orice stare, ca lp ul sa isi poata lua partea si dupa rezolvare
    function removeLiquidity(uint256 sharesToBurn, uint256 minEthOut) external nonReentrant {
        if (sharesToBurn > shares[msg.sender]) revert InsufficientShares();

        (uint256 outYes, uint256 outNo) = AMMMath.calcRemoveLiquidity(sharesToBurn, reserveYes, reserveNo, totalShares);
        // cat e Open o pereche DA + NU valoreaza sigur 1 eth, deci o platesc direct
        // dupa rezolvare dau doar tokenuri, deci ethOut ramane 0
        uint256 ethOut;
        if (state == State.Open) ethOut = outYes < outNo ? outYes : outNo;
        if (ethOut < minEthOut) revert SlippageExceeded(ethOut, minEthOut);

        _settleFees(msg.sender);
        shares[msg.sender] -= sharesToBurn;
        totalShares -= sharesToBurn;
        _updateFeeDebt(msg.sender);
        reserveYes -= outYes;
        reserveNo -= outNo;
        collateral -= ethOut;
        emit LiquidityRemoved(msg.sender, sharesToBurn, ethOut, outYes - ethOut, outNo - ethOut);

        _mintOutcomes(msg.sender, outYes - ethOut, outNo - ethOut);
        if (ethOut > 0) _sendEth(msg.sender, ethOut);
    }

    function claimFees() external nonReentrant returns (uint256 amount) {
        _settleFees(msg.sender);
        _updateFeeDebt(msg.sender);

        // pun pe 0 inainte sa trimit
        amount = claimable[msg.sender];
        claimable[msg.sender] = 0;
        emit FeesClaimed(msg.sender, amount);

        _sendEth(msg.sender, amount);
    }

    function pendingFees(address provider) external view returns (uint256) {
        return claimable[provider] + _accruedFees(provider) - feeDebt[provider];
    }

    // o apeleaza si initialize, pt prima depunere
    function _addLiquidity(address provider, uint256 amount) internal override returns (uint256 minted) {
        uint256 addYes = amount;
        uint256 addNo = amount;
        if (totalShares == 0) {
            if (amount <= LOCKED_SHARES) revert InsufficientShares();
            minted = amount - LOCKED_SHARES;
            shares[address(0)] = LOCKED_SHARES;
            totalShares = LOCKED_SHARES;
        } else {
            (addYes, addNo, minted) = AMMMath.calcAddLiquidity(amount, reserveYes, reserveNo, totalShares);
            // altfel lp ul ar da eth si nu ar primi nimic din pool
            if (minted == 0) revert InsufficientShares();
        }

        _settleFees(provider);
        shares[provider] += minted;
        totalShares += minted;
        _updateFeeDebt(provider);
        reserveYes += addYes;
        reserveNo += addNo;
        collateral += amount;
        emit LiquidityAdded(provider, amount, minted);

        // ce nu incape in pool la pretul curent merge la lp ca tokenuri
        _mintOutcomes(provider, amount - addYes, amount - addNo);
    }

    // fiecare trade din MarketTrading imi trimite comisionul aici
    function _distributeFee(uint256 fee) internal override {
        if (totalShares == 0) return;
        accFeePerShare += fee * 1e18 / totalShares;
    }

    // cat ar fi strans shares urile de acum daca existau de la inceput
    function _accruedFees(address provider) private view returns (uint256) {
        return shares[provider] * accFeePerShare / 1e18;
    }

    // inainte de orice schimbare de shares, altfel lp ul ar pierde ce a strans
    function _settleFees(address provider) private {
        claimable[provider] += _accruedFees(provider) - feeDebt[provider];
    }

    // dupa schimbare, ca de aici sa numar doar comisioanele noi
    function _updateFeeDebt(address provider) private {
        feeDebt[provider] = _accruedFees(provider);
    }

    // ultimul pas, mint ul poate apela codul destinatarului
    function _mintOutcomes(address to, uint256 yesAmount, uint256 noAmount) private {
        if (yesAmount > 0) outcomeToken.mint(to, _tokenId(YES), yesAmount);
        if (noAmount > 0) outcomeToken.mint(to, _tokenId(NO), noAmount);
    }
}
