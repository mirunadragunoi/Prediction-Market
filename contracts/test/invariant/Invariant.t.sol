// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPredictionMarket} from "../../src/interfaces/IPredictionMarket.sol";
import {BaseTest} from "../utils/BaseTest.sol";
import {Handler} from "./Handler.sol";

// invarianti pe toata viata pietei: trading, lichiditate, rezolvare, anulare
// fara "pret > 0", priceYes se poate rotunji la 0 cand raman foarte putine shares
/// forge-config: default.invariant.fail-on-revert = true
contract InvariantTest is BaseTest {
    Handler internal handler;

    function setUp() public override {
        super.setUp();
        handler = new Handler(market, token, feed, carla, 10 ether);
        targetContract(address(handler));
    }

    // fiecare actiune din pool sau de la useri e garantata cu 1 eth
    function invariant_CollateralBacksYes() public view {
        if (!_isFullyBacked(YES)) return;
        assertEq(market.reserveYes() + token.totalSupply(yesId), market.collateral());
    }

    function invariant_CollateralBacksNo() public view {
        if (!_isFullyBacked(NO)) return;
        assertEq(market.reserveNo() + token.totalSupply(noId), market.collateral());
    }

    // dupa cancel fiecare actiune valoreaza 0.5 eth
    // nu e egalitate, redeem rotunjeste plata in jos
    function invariant_CancelledBacksHalf() public view {
        if (market.state() != IPredictionMarket.State.Cancelled) return;
        uint256 yes = market.reserveYes() + token.totalSupply(yesId);
        uint256 no = market.reserveNo() + token.totalSupply(noId);
        assertGe(2 * market.collateral(), yes + no);
    }

    // piata are mereu destui bani
    function invariant_Solvent() public view {
        assertGe(address(market).balance, market.collateral());
    }

    // si comisioanele neretrase sunt acoperite, nu doar collateral ul
    function invariant_FeesCovered() public view {
        address[] memory users = handler.getUsers();
        uint256 fees = market.pendingFees(address(0));
        for (uint256 i = 0; i < users.length; i++) {
            fees += market.pendingFees(users[i]);
        }
        assertGe(address(market).balance, market.collateral() + fees);
    }

    // nu apare si nu dispare eth
    function invariant_EthConserved() public view {
        assertEq(handler.ethDeposited() - handler.ethWithdrawn(), address(market).balance);
    }

    // redeem arde si actiunile pierzatoare, fara plata
    // deci dupa resolve ramane doar castigatorul, iar dupa cancel niciunul
    function _isFullyBacked(uint8 outcome) internal view returns (bool) {
        IPredictionMarket.State state = market.state();
        if (state == IPredictionMarket.State.Open) return true;
        return state == IPredictionMarket.State.Resolved && market.winningOutcome() == outcome;
    }
}
