// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {MockPriceFeed} from "../test/mocks/MockPriceFeed.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {MarketFactory} from "../src/MarketFactory.sol";

// deploy complet pe anvil si scriu adresele in deployments/31337.json
contract DeployLocal is Script {
    function run() external {
        vm.startBroadcast();

        MockPriceFeed ethUsd = new MockPriceFeed(8, 3000e8);
        PredictionMarket implementation = new PredictionMarket();
        MarketFactory factory = new MarketFactory(address(implementation));
        factory.setFeedAllowed(address(ethUsd), true);

        // piata demo, ETH >= 3500 peste 7 zile, fara metadata pe ipfs
        factory.createMarket{value: 10 ether}(address(ethUsd), 3500e8, uint64(block.timestamp + 7 days), "");

        vm.stopBroadcast();

        // cheile astea le citeste lib/contracts.js din frontend
        string memory obj = "deploy";
        vm.serializeAddress(obj, "factory", address(factory));
        vm.serializeAddress(obj, "outcomeToken", address(factory.outcomeToken()));
        vm.serializeAddress(obj, "implementation", address(implementation));
        string memory json = vm.serializeAddress(obj, "ethUsdFeed", address(ethUsd));
        vm.writeJson(json, "./deployments/31337.json");
    }
}
