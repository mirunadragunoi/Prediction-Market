// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// lichiditate si comisioane lp, stub uri pana la P2-04
abstract contract MarketLiquidity is MarketBase {
    // P2-04: revert SlippageExceeded daca shares primite < minShares
    function addLiquidity(uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    // P2-04: revert SlippageExceeded daca eth primit < minEthOut, dupa rezolvare minEthOut e 0
    function removeLiquidity(uint256, uint256) external {
        revert NotImplemented();
    }

    function claimFees() external returns (uint256) {
        revert NotImplemented();
    }

    function pendingFees(address) external pure returns (uint256) {
        return 0;
    }

    // stub bun pt prima depunere
    // blochez LOCKED_SHARES pe address(0), creatorul primeste restul
    function _addLiquidity(address provider, uint256 amount) internal override returns (uint256) {
        if (amount <= LOCKED_SHARES) revert InsufficientShares();
        uint256 minted = amount - LOCKED_SHARES;
        reserveYes += amount;
        reserveNo += amount;
        collateral += amount;
        totalShares += amount;
        shares[address(0)] += LOCKED_SHARES;
        shares[provider] += minted;
        emit LiquidityAdded(provider, amount, minted);
        return minted;
    }

    // stub, comisionul ramane in contract pana la P2-04
    function _distributeFee(uint256) internal override {}
}
