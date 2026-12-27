// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AMMMath} from "../src/libraries/AMMMath.sol";

// expun fct internal ale librariei ca external pt teste
contract AMMMathHarness {
    function fee(uint256 amount, uint16 feeBps) external pure returns (uint256) {
        return AMMMath.fee(amount, feeBps);
    }

    function calcBuy(uint256 x, uint256 rBuy, uint256 rOther) external pure returns (uint256) {
        return AMMMath.calcBuy(x, rBuy, rOther);
    }

    function calcSell(uint256 a, uint256 rSell, uint256 rOther) external pure returns (uint256) {
        return AMMMath.calcSell(a, rSell, rOther);
    }

    function priceYes(uint256 rYes, uint256 rNo) external pure returns (uint256) {
        return AMMMath.priceYes(rYes, rNo);
    }

    function calcAddLiquidity(uint256 x, uint256 rYes, uint256 rNo, uint256 total)
        external
        pure
        returns (uint256, uint256, uint256)
    {
        return AMMMath.calcAddLiquidity(x, rYes, rNo, total);
    }

    function calcRemoveLiquidity(uint256 s, uint256 rYes, uint256 rNo, uint256 total)
        external
        pure
        returns (uint256, uint256)
    {
        return AMMMath.calcRemoveLiquidity(s, rYes, rNo, total);
    }
}

contract AMMMathTest is Test {
    AMMMathHarness internal m;

    uint256 internal constant MIN = 1e15;
    uint256 internal constant MAX = 1e24;

    function setUp() public {
        m = new AMMMathHarness();
    }

    // unit pe exemplul din 01 sectiunea 4

    function test_Fee_TwoPercent() public view {
        assertEq(m.fee(1e18, 200), 0.02e18);
    }

    function test_Fee_RoundsUp() public view {
        // 1 wei * 2% e sub 1 wei, iau totusi 1
        assertEq(m.fee(1, 200), 1);
        assertEq(m.fee(0, 200), 0);
    }

    function test_CalcBuy_Example() public view {
        assertApproxEqAbs(m.calcBuy(0.98e18, 10e18, 10e18), 1.8725e18, 0.0001e18);
    }

    function test_CalcSell_Example() public view {
        assertApproxEqAbs(m.calcSell(1.872531876138435e18, 9.107468123861565e18, 10.98e18), 0.98e18, 1e6);
    }

    function test_BuyThenSell_ReturnsNet() public view {
        uint256 out = m.calcBuy(0.98e18, 10e18, 10e18);
        uint256 back = m.calcSell(out, 10e18 + 0.98e18 - out, 10e18 + 0.98e18);
        assertLe(back, 0.98e18);
        assertApproxEqAbs(back, 0.98e18, 10);
    }

    function test_PriceYes_Half() public view {
        assertEq(m.priceYes(10e18, 10e18), 0.5e18);
    }

    function test_PriceYes_AfterBuy() public view {
        uint256 out = m.calcBuy(0.98e18, 10e18, 10e18);
        assertApproxEqAbs(m.priceYes(10.98e18 - out, 10.98e18), 0.547e18, 0.001e18);
    }

    function test_CalcAddLiquidity_Example() public view {
        uint256 out = m.calcBuy(0.98e18, 10e18, 10e18);
        uint256 rYes = 10.98e18 - out;
        (uint256 addYes, uint256 addNo, uint256 minted) = m.calcAddLiquidity(2e18, rYes, 10.98e18, 10e18);
        assertApproxEqAbs(addYes, 1.6589e18, 0.0001e18);
        assertEq(addNo, 2e18);
        assertApproxEqAbs(minted, 1.8215e18, 0.0001e18);
    }

    function test_CalcRemoveLiquidity_AllShares() public view {
        (uint256 outYes, uint256 outNo) = m.calcRemoveLiquidity(10e18, 9.1e18, 10.98e18, 10e18);
        assertEq(outYes, 9.1e18);
        assertEq(outNo, 10.98e18);
    }

    // fuzz

    function testFuzz_CalcBuy_KeepsProduct(uint256 x, uint256 r1, uint256 r2) public view {
        x = bound(x, MIN, MAX);
        r1 = bound(r1, MIN, MAX);
        r2 = bound(r2, MIN, MAX);
        uint256 out = m.calcBuy(x, r1, r2);
        assertLt(out, r1 + x);
        assertGe((r1 + x - out) * (r2 + x), r1 * r2);
    }

    function testFuzz_CalcSell_LessThanOther(uint256 a, uint256 r1, uint256 r2) public view {
        a = bound(a, MIN, MAX);
        r1 = bound(r1, MIN, MAX);
        r2 = bound(r2, MIN, MAX);
        uint256 r = m.calcSell(a, r1, r2);
        assertLt(r, r2);
        // produsul nu scade nici la sell
        assertGe((r1 + a - r) * (r2 - r), r1 * r2);
    }

    function testFuzz_BuyThenSell_NoProfit(uint256 x, uint256 r1, uint256 r2) public view {
        x = bound(x, MIN, MAX);
        r1 = bound(r1, MIN, MAX);
        r2 = bound(r2, MIN, MAX);
        uint256 out = m.calcBuy(x, r1, r2);
        assertLe(m.calcSell(out, r1 + x - out, r2 + x), x);
    }

    function testFuzz_PriceYes_InRange(uint256 rYes, uint256 rNo) public view {
        rYes = bound(rYes, MIN, MAX);
        rNo = bound(rNo, MIN, MAX);
        uint256 p = m.priceYes(rYes, rNo);
        assertGt(p, 0);
        assertLt(p, 1e18);
    }

    function testFuzz_CalcAddLiquidity_KeepsPrice(uint256 x, uint256 rYes, uint256 rNo, uint256 total)
        public
        view
    {
        x = bound(x, MIN, MAX);
        rYes = bound(rYes, MIN, MAX);
        rNo = bound(rNo, MIN, MAX);
        total = bound(total, MIN, MAX);
        (uint256 addYes, uint256 addNo,) = m.calcAddLiquidity(x, rYes, rNo, total);
        assertLe(addYes, x);
        assertLe(addNo, x);
        // pe partea mai mare intra exact x
        assertEq(rYes >= rNo ? addYes : addNo, x);
        // 1 wei de rotunjire muta pretul cu cel mult ~1e18 / suma rezervelor
        uint256 newYes = rYes + addYes;
        uint256 newNo = rNo + addNo;
        uint256 tol = 1e18 / (newYes + newNo) + 2;
        assertApproxEqAbs(m.priceYes(newYes, newNo), m.priceYes(rYes, rNo), tol);
    }

    function testFuzz_CalcRemoveLiquidity_NotMoreThanReserves(uint256 s, uint256 rYes, uint256 rNo, uint256 total)
        public
        view
    {
        total = bound(total, MIN, MAX);
        s = bound(s, 0, total);
        rYes = bound(rYes, MIN, MAX);
        rNo = bound(rNo, MIN, MAX);
        (uint256 outYes, uint256 outNo) = m.calcRemoveLiquidity(s, rYes, rNo, total);
        assertLe(outYes, rYes);
        assertLe(outNo, rNo);
    }
}
