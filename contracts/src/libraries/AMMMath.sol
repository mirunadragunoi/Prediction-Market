// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

// formulele amm cu produs constant, toate rotunjirile in favoarea pool ului
library AMMMath {
    uint256 internal constant BPS = 10_000;

    // comisionul dintr o suma, rotunjit in sus ca sa nu pierd praf la LP uri
    function fee(uint256 amount, uint16 feeBps) internal pure returns (uint256) {
        return Math.mulDiv(amount, feeBps, BPS, Math.Rounding.Ceil);
    }

    // cate actiuni primeste cumparatorul pt x eth net
    // rezerva noua rotunjita in sus, deci out rotunjit in jos
    function calcBuy(uint256 x, uint256 rBuy, uint256 rOther) internal pure returns (uint256) {
        uint256 newRBuy = Math.mulDiv(rBuy, rOther, rOther + x, Math.Rounding.Ceil);
        return rBuy + x - newRBuy;
    }

    // cat eth brut primeste vanzatorul pt a actiuni
    // r^2 - r(rSell + rOther + a) + a*rOther = 0, iau radacina mica
    // d >= (rOther - a)^2 >= 0, deci nu fac underflow
    function calcSell(uint256 a, uint256 rSell, uint256 rOther) internal pure returns (uint256) {
        uint256 b = rSell + rOther + a;
        uint256 d = b * b - 4 * a * rOther;
        // sqrt rotunjit in sus ca r sa iasa rotunjit in jos
        return (b - Math.sqrt(d, Math.Rounding.Ceil)) / 2;
    }

    // pretul DA scalat 1e18
    function priceYes(uint256 rYes, uint256 rNo) internal pure returns (uint256) {
        return Math.mulDiv(rNo, 1e18, rYes + rNo);
    }

    // adaug x eth fara sa schimb pretul, 01 sectiunea 6.6
    // ce intra in pool rotunjesc in sus, shares urile in jos
    function calcAddLiquidity(uint256 x, uint256 rYes, uint256 rNo, uint256 total)
        internal
        pure
        returns (uint256 addYes, uint256 addNo, uint256 minted)
    {
        uint256 max = rYes > rNo ? rYes : rNo;
        addYes = Math.mulDiv(x, rYes, max, Math.Rounding.Ceil);
        addNo = Math.mulDiv(x, rNo, max, Math.Rounding.Ceil);
        minted = Math.mulDiv(x, total, max);
    }

    // partea din rezerve pt s shares, rotunjita in jos
    function calcRemoveLiquidity(uint256 s, uint256 rYes, uint256 rNo, uint256 total)
        internal
        pure
        returns (uint256 outYes, uint256 outNo)
    {
        outYes = Math.mulDiv(rYes, s, total);
        outNo = Math.mulDiv(rNo, s, total);
    }
}
