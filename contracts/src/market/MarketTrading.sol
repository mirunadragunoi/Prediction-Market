// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// amm buy sell split merge, stub uri pana la P1-03 si P1-04
abstract contract MarketTrading is MarketBase {
    // P1-03: revert NoLiquidity daca totalShares <= LOCKED_SHARES
    function buy(uint8, uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    // P1-03: revert NoLiquidity daca totalShares <= LOCKED_SHARES
    function sell(uint8, uint256, uint256) external returns (uint256) {
        revert NotImplemented();
    }

    function split() external payable {
        revert NotImplemented();
    }

    function merge(uint256) external {
        revert NotImplemented();
    }

    // valori de proba pt frontend
    // P1-03: revert NoLiquidity daca totalShares <= LOCKED_SHARES
    function quoteBuy(uint8, uint256 ethIn) external pure returns (uint256, uint256) {
        return (ethIn * 2, ethIn / 50);
    }

    // P1-03: revert NoLiquidity daca totalShares <= LOCKED_SHARES
    function quoteSell(uint8, uint256 tokensIn) external pure returns (uint256, uint256) {
        return (tokensIn / 2, tokensIn / 100);
    }

    function priceYes() public pure returns (uint256) {
        return 5e17;
    }
}
