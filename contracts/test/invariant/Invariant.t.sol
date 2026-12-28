// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MarketFactory} from "../../src/MarketFactory.sol";
import {OutcomeToken} from "../../src/OutcomeToken.sol";
import {PredictionMarket} from "../../src/PredictionMarket.sol";
import {MockPriceFeed} from "../mocks/MockPriceFeed.sol";
import {Handler} from "./Handler.sol";

// invarianti pe trading si lichiditate, cat piata e Open
// fara "pret > 0", priceYes se poate rotunji la 0 cand raman foarte putine shares
/// forge-config: default.invariant.fail-on-revert = true
contract InvariantTest is Test {
    PredictionMarket internal market;
    OutcomeToken internal token;
    Handler internal handler;

    address internal carla = makeAddr("carla");
    uint256 internal yesId;
    uint256 internal noId;

    // setup propriu pana apare BaseTest (P3-05)
    function setUp() public {
        MockPriceFeed feed = new MockPriceFeed(8, 3000e8);
        MarketFactory factory = new MarketFactory(address(new PredictionMarket()));
        factory.setFeedAllowed(address(feed), true);
        token = factory.outcomeToken();

        vm.deal(carla, 10 ether);
        vm.prank(carla);
        (uint256 id, address created) =
            factory.createMarket{value: 10 ether}(address(feed), 3500e8, uint64(block.timestamp + 7 days), "cid");
        market = PredictionMarket(created);
        yesId = id * 2;
        noId = id * 2 + 1;

        handler = new Handler(market, token, carla, 10 ether);
        targetContract(address(handler));
    }

    // fiecare actiune din pool sau de la useri e garantata cu 1 eth
    function invariant_CollateralBacksYes() public view {
        assertEq(market.reserveYes() + token.totalSupply(yesId), market.collateral());
    }

    function invariant_CollateralBacksNo() public view {
        assertEq(market.reserveNo() + token.totalSupply(noId), market.collateral());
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
}
