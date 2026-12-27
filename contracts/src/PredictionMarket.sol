// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketTrading} from "./market/MarketTrading.sol";
import {MarketLiquidity} from "./market/MarketLiquidity.sol";
import {MarketResolution} from "./market/MarketResolution.sol";

// contractul final, implementarea clonata de factory
contract PredictionMarket is MarketTrading, MarketLiquidity, MarketResolution {
    // blochez implementarea, doar clonele se initializeaza
    constructor() {
        _disableInitializers();
    }

    function initialize(
        uint256 _marketId,
        address _outcomeToken,
        address _feed,
        int256 _strike,
        uint64 _expiry,
        uint16 _feeBps,
        address creator
    ) external payable initializer {
        if (msg.value == 0) revert ZeroAmount();
        _initBase(_marketId, _outcomeToken, _feed, _strike, _expiry, _feeBps);
        _addLiquidity(creator, msg.value);
    }
}
