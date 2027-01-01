// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {MockPriceFeed} from "../test/mocks/MockPriceFeed.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {MarketFactory} from "../src/MarketFactory.sol";

// deploy complet pe anvil, cu piete in stari diferite, si scriu adresele in deployments/31337.json
contract DeployLocal is Script {
    string internal constant ANVIL_MNEMONIC = "test test test test test test test test test test test junk";

    function run() external {
        vm.startBroadcast();

        MockPriceFeed ethUsd = new MockPriceFeed(8, 3000e8);
        PredictionMarket implementation = new PredictionMarket();
        MarketFactory factory = new MarketFactory(address(implementation));
        factory.setFeedAllowed(address(ethUsd), true);

        // piata demo, ETH >= 3500 peste 7 zile, fara metadata pe ipfs
        // docs/demo.md depinde de ea, deci tot ce e nou vine dupa
        factory.createMarket{value: 10 ether}(address(ethUsd), 3500e8, uint64(block.timestamp + 7 days), "");

        (, address active) =
            factory.createMarket{value: 5 ether}(address(ethUsd), 3200e8, uint64(block.timestamp + 14 days), "");
        // 1 ora e chiar minimul din contract, iar pana intra tx ar fi deja prea putin
        factory.createMarket{value: 2 ether}(address(ethUsd), 2900e8, uint64(block.timestamp + 65 minutes), "");

        MockPriceFeed btcUsd = new MockPriceFeed(8, 95_000e8);
        factory.setFeedAllowed(address(btcUsd), true);
        factory.createMarket{value: 3 ether}(address(btcUsd), 100_000e8, uint64(block.timestamp + 30 days), "");

        vm.stopBroadcast();

        _trade(PredictionMarket(active));

        // cheile astea le citeste lib/contracts.js din frontend
        string memory obj = "deploy";
        vm.serializeAddress(obj, "factory", address(factory));
        vm.serializeAddress(obj, "outcomeToken", address(factory.outcomeToken()));
        vm.serializeAddress(obj, "implementation", address(implementation));
        vm.serializeAddress(obj, "btcUsdFeed", address(btcUsd));
        string memory json = vm.serializeAddress(obj, "ethUsdFeed", address(ethUsd));
        vm.writeJson(json, "./deployments/31337.json");
    }

    // istoric pt grafic si activitate, facut de conturile 1-3 din anvil
    function _trade(PredictionMarket market) internal {
        vm.startBroadcast(vm.deriveKey(ANVIL_MNEMONIC, 1));
        uint256 bought = market.buy{value: 1 ether}(0, 0);
        vm.stopBroadcast();

        vm.startBroadcast(vm.deriveKey(ANVIL_MNEMONIC, 2));
        market.buy{value: 0.4 ether}(1, 0);
        vm.stopBroadcast();

        vm.startBroadcast(vm.deriveKey(ANVIL_MNEMONIC, 3));
        market.addLiquidity{value: 2 ether}(0);
        market.buy{value: 0.5 ether}(0, 0);
        vm.stopBroadcast();

        vm.startBroadcast(vm.deriveKey(ANVIL_MNEMONIC, 1));
        market.sell(0, bought / 4, 0);
        vm.stopBroadcast();
    }
}
