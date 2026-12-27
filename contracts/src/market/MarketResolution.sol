// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// rezolvare prin oracol, anulare si rascumparare, stub uri pana la P3-07
abstract contract MarketResolution is MarketBase {
    function resolve(uint80) external {
        revert NotImplemented();
    }

    function cancel() external {
        revert NotImplemented();
    }

    function redeem() external returns (uint256) {
        revert NotImplemented();
    }
}
