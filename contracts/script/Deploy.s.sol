// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {IPriceFeed} from "../src/interfaces/IPriceFeed.sol";
import {MarketFactory} from "../src/MarketFactory.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";

// deploy pe sepolia cu feed urile chainlink reale
contract Deploy is Script {
    address internal constant ETH_USD = 0x694AA1769357215DE4FAC081bf1f309aDC325306;
    address internal constant BTC_USD = 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43;
    uint256 internal constant LIQUIDITY = 0.05 ether;

    function run() external {
        // pe alta retea feed urile nu exista, iar piata nu s ar putea rezolva niciodata
        require(ETH_USD.code.length > 0 && BTC_USD.code.length > 0, "feed urile sunt doar pe sepolia");
        // frontend ul cauta events de aici, nu de la blocul 0
        uint256 deployBlock = block.number;

        vm.startBroadcast();

        PredictionMarket implementation = new PredictionMarket();
        MarketFactory factory = new MarketFactory(address(implementation));
        factory.setFeedAllowed(ETH_USD, true);
        factory.setFeedAllowed(BTC_USD, true);

        // prag la pretul de acum rotunjit la 100 $, ca piata sa porneasca aproape de 50%
        (, int256 price,,,) = IPriceFeed(ETH_USD).latestRoundData();
        int256 strike = ((price + 50e8) / 100e8) * 100e8;
        (, address market) =
            factory.createMarket{value: LIQUIDITY}(ETH_USD, strike, uint64(block.timestamp + 7 days), "");

        vm.stopBroadcast();

        console.log("factory", address(factory));
        console.log("prima piata", market);

        // la o simulare adresele nu exista pe retea, deci nu scriu fisierul
        if (!vm.isContext(VmSafe.ForgeContext.ScriptBroadcast)) return;

        // aceleasi chei ca in 31337.json, plus cele de care are nevoie doar sepolia
        string memory obj = "deploy";
        vm.serializeAddress(obj, "factory", address(factory));
        vm.serializeAddress(obj, "outcomeToken", address(factory.outcomeToken()));
        vm.serializeAddress(obj, "implementation", address(implementation));
        vm.serializeAddress(obj, "btcUsdFeed", BTC_USD);
        vm.serializeUint(obj, "deployBlock", deployBlock);
        string memory json = vm.serializeAddress(obj, "ethUsdFeed", ETH_USD);
        vm.writeJson(json, string.concat("./deployments/", vm.toString(block.chainid), ".json"));
    }
}
