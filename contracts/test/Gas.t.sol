// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {BaseTest} from "./utils/BaseTest.sol";

// masuratorile din docs/gas.md, din ele iese si .gas-snapshot
// isolate = fiecare apel e o tx separata, ca in realitate, si il setez eu ca nu toate versiunile il au pornit
/// forge-config: default.isolate = true
contract GasTest is BaseTest {
    // gazul intregii tx, ca in receipt, dar inainte de refund
    function _claimGas() internal returns (uint256) {
        vm.prank(carla);
        market.claimFees();
        return vm.lastCallGas().gasTotalUsed;
    }

    function _buyGas() internal returns (uint256) {
        _buy(alice, YES, 1 ether);
        return vm.lastCallGas().gasTotalUsed;
    }

    // fara isolate, ca sa masor doar crearea, fara costul de baza al unei tx
    // folosesc creationCode pt ca forge inlocuieste new din teste cu altceva si iese mult mai ieftin
    /// forge-config: default.isolate = false
    function test_Clone_CheaperThanNew() public {
        address implementation = factory.implementation();
        uint256 gasBefore = gasleft();
        Clones.clone(implementation);
        uint256 cloneGas = gasBefore - gasleft();

        bytes memory code = type(PredictionMarket).creationCode;
        address created;
        gasBefore = gasleft();
        assembly {
            created := create(0, add(code, 0x20), mload(code))
        }
        uint256 newGas = gasBefore - gasleft();

        assertEq(created.code.length, implementation.code.length);
        assertLt(cloneGas * 40, newGas);
    }

    // comisioanele nu au bucle, deci nu conteaza cati lp sunt
    function test_ClaimFees_SameCostWithMoreLps() public {
        uint256 snapshot = vm.snapshotState();
        _buy(alice, YES, 1 ether);
        uint256 oneLp = _claimGas();
        vm.revertToState(snapshot);

        for (uint256 i = 0; i < 20; i++) {
            address lp = makeAddr(string.concat("lp", vm.toString(i)));
            vm.deal(lp, 1 ether);
            vm.prank(lp);
            market.addLiquidity{value: 1 ether}(0);
        }
        _buy(alice, YES, 1 ether);
        assertEq(_claimGas(), oneLp);
    }

    // balanta, supply ul pietei, supply ul total si accFeePerShare trec prima data de la 0
    function test_Buy_FirstPaysFourNewSlots() public {
        uint256 first = _buyGas();
        assertEq(first - _buyGas(), 4 * 17_100);
    }

    function test_CreateMarket() public {
        vm.prank(alice);
        factory.createMarket{value: 10 ether}(address(feed), STRIKE, expiry, "");
        assertEq(factory.marketCount(), 2);
    }

    function test_AddAndRemoveLiquidity() public {
        vm.startPrank(bob);
        uint256 minted = market.addLiquidity{value: 2 ether}(0);
        market.removeLiquidity(minted, 0);
        vm.stopPrank();
        assertEq(market.shares(bob), 0);
    }

    function test_Resolve() public {
        _resolveWith(STRIKE);
        assertEq(uint8(market.state()), uint8(IPredictionMarket.State.Resolved));
    }

    function test_Redeem() public {
        uint256 out = _buy(alice, YES, 1 ether);
        _resolveWith(STRIKE);
        vm.prank(alice);
        assertEq(market.redeem(), out);
    }
}
