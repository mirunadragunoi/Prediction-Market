// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {IOutcomeToken} from "../src/interfaces/IOutcomeToken.sol";
import {IPredictionMarket} from "../src/interfaces/IPredictionMarket.sol";
import {MarketFactory} from "../src/MarketFactory.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {ReentrancyAttacker} from "./attackers/ReentrancyAttacker.sol";
import {MockPriceFeed} from "./mocks/MockPriceFeed.sol";
import {BaseTest} from "./utils/BaseTest.sol";

contract SecurityTest is BaseTest {
    ReentrancyAttacker internal attacker;

    bytes4 internal constant GUARD = ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector;

    function setUp() public override {
        super.setUp();
        attacker = new ReentrancyAttacker(address(market));
        // are tokenuri si shares, ca reintrarea sa nu pice din alt motiv
        attacker.execute{value: 2 ether}(abi.encodeCall(market.split, ()));
        attacker.execute{value: 2 ether}(abi.encodeCall(market.addLiquidity, (0)));
        _buy(alice, YES, 1 ether);
    }

    // data = apelul initial, payload = reintrarea
    // intai atacatorul lasa eroarea sa treaca mai departe, deci pica toata tx
    // apoi o inghite, ca sa verific ca l a oprit nonReentrant si nu altceva
    function _checkBlocked(bytes memory data, uint256 value, bytes memory payload, bytes4 expected) internal {
        attacker.arm(payload, false);
        vm.expectRevert(expected);
        attacker.execute{value: value}(data);

        attacker.arm(payload, true);
        attacker.execute{value: value}(data);
        assertFalse(attacker.reentered());
        assertEq(attacker.blockedWith(), GUARD);
        assertGe(address(market).balance, market.collateral());
    }

    // reintrare prin onERC1155Received, mint ul da mai departe eroarea

    function test_Reentrancy_BuyIntoBuy() public {
        _checkBlocked(abi.encodeCall(market.buy, (YES, 0)), 1 ether, abi.encodeCall(market.buy, (NO, 0)), GUARD);
    }

    function test_Reentrancy_BuyIntoSell() public {
        _checkBlocked(
            abi.encodeCall(market.buy, (YES, 0)), 1 ether, abi.encodeCall(market.sell, (YES, 1 ether, 0)), GUARD
        );
    }

    function test_Reentrancy_SplitIntoMerge() public {
        _checkBlocked(abi.encodeCall(market.split, ()), 1 ether, abi.encodeCall(market.merge, (1 ether)), GUARD);
    }

    function test_Reentrancy_AddLiquidityIntoRemove() public {
        _checkBlocked(
            abi.encodeCall(market.addLiquidity, (0)),
            1 ether,
            abi.encodeCall(market.removeLiquidity, (1 ether, 0)),
            GUARD
        );
    }

    // reintrare prin receive, _sendEth transforma eroarea in TransferFailed

    function test_Reentrancy_Sell() public {
        bytes memory data = abi.encodeCall(market.sell, (YES, 0.5 ether, 0));
        _checkBlocked(data, 0, data, IPredictionMarket.TransferFailed.selector);
    }

    function test_Reentrancy_Merge() public {
        bytes memory data = abi.encodeCall(market.merge, (0.5 ether));
        _checkBlocked(data, 0, data, IPredictionMarket.TransferFailed.selector);
    }

    function test_Reentrancy_ClaimFees() public {
        bytes memory data = abi.encodeCall(market.claimFees, ());
        _checkBlocked(data, 0, data, IPredictionMarket.TransferFailed.selector);
    }

    // retragerea trimite si tokenuri, deci opresc atacul la primul callback, care e cel de la mint
    function test_Reentrancy_RemoveLiquidity() public {
        bytes memory data = abi.encodeCall(market.removeLiquidity, (0.5 ether, 0));
        _checkBlocked(data, 0, data, GUARD);
    }

    // pe o piata echilibrata nu primeste tokenuri, deci singurul callback e receive
    function test_Reentrancy_RemoveLiquidity_ThroughReceive() public {
        vm.prank(carla);
        (, address created) = factory.createMarket{value: 1 ether}(address(feed), STRIKE, expiry, "cid");
        market = PredictionMarket(created);
        attacker = new ReentrancyAttacker(created);
        attacker.execute{value: 2 ether}(abi.encodeCall(market.addLiquidity, (0)));

        bytes memory data = abi.encodeCall(market.removeLiquidity, (0.5 ether, 0));
        _checkBlocked(data, 0, data, IPredictionMarket.TransferFailed.selector);
    }

    function test_Reentrancy_Redeem() public {
        _resolveWith(4000e8);
        bytes memory data = abi.encodeCall(market.redeem, ());
        _checkBlocked(data, 0, data, IPredictionMarket.TransferFailed.selector);
        assertEq(token.balanceOf(address(attacker), yesId), 0);
    }

    function test_Reentrancy_RedeemIntoClaimFees() public {
        _resolveWith(4000e8);
        _checkBlocked(
            abi.encodeCall(market.redeem, ()),
            0,
            abi.encodeCall(market.claimFees, ()),
            IPredictionMarket.TransferFailed.selector
        );
    }

    // permisiuni pe OutcomeToken

    function test_Mint_RevertWhen_CalledByUser() public {
        vm.prank(alice);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.mint(alice, yesId, 1 ether);
    }

    function test_Burn_RevertWhen_CalledByUser() public {
        vm.prank(bob);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.burn(alice, yesId, 1);
    }

    // o piata reala nu poate face mint pe tokenurile altei piete
    function test_Mint_RevertWhen_OtherMarket() public {
        vm.prank(carla);
        (, address other) = factory.createMarket{value: 1 ether}(address(feed), STRIKE, expiry, "cid");
        vm.prank(other);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        token.mint(alice, yesId, 1 ether);
    }

    // clona facuta de mana pretinde ca e piata 0, dar tokenul nu o cunoaste
    function test_FakeClone_CannotMint() public {
        PredictionMarket fake = PredictionMarket(Clones.clone(factory.implementation()));
        fake.initialize{value: 1 ether}(0, address(token), address(feed), STRIKE, expiry, 0, address(this));
        assertFalse(factory.isMarket(address(fake)));

        vm.prank(alice);
        vm.expectRevert(IOutcomeToken.NotMarketOwner.selector);
        fake.buy{value: 1 ether}(YES, 0);
    }

    function test_RegisterMarket_RevertWhen_NotFactory() public {
        vm.prank(alice);
        vm.expectRevert(IOutcomeToken.NotFactory.selector);
        token.registerMarket(99, alice, "cid");
    }

    // initializare

    function test_Initialize_RevertWhen_Implementation() public {
        PredictionMarket implementation = PredictionMarket(factory.implementation());
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        implementation.initialize{value: 1 ether}(0, address(token), address(feed), STRIKE, expiry, 0, alice);
    }

    function test_Initialize_RevertWhen_CloneAlreadyInitialized() public {
        vm.expectRevert(Initializable.InvalidInitialization.selector);
        market.initialize{value: 1 ether}(0, address(token), address(feed), STRIKE, expiry, 0, alice);
    }

    // un feed facut de atacator ar decide singur rezultatul
    function test_CreateMarket_RevertWhen_FeedNotAllowed() public {
        MockPriceFeed evil = new MockPriceFeed(8, 1);
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(MarketFactory.FeedNotAllowed.selector, address(evil)));
        factory.createMarket{value: 1 ether}(address(evil), STRIKE, expiry, "cid");
    }

    // daca scot feed ul din whitelist, pietele deja create se pot rezolva in continuare
    function test_Resolve_WorksAfterFeedRemoved() public {
        factory.setFeedAllowed(address(feed), false);
        _resolveWith(4000e8);
        assertEq(market.winningOutcome(), YES);
    }

    function test_PlainEth_RevertWhen_SentToMarket() public {
        uint256 before = address(market).balance;
        vm.prank(alice);
        (bool ok,) = address(market).call{value: 1 ether}("");
        assertFalse(ok);
        assertEq(address(market).balance, before);
    }
}
