// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

// extinde IERC1155 ca piata sa poata citi balanceOf
// nu redeclar balanceOf / totalSupply, altfel e conflict cu implementarea OZ
interface IOutcomeToken is IERC1155 {
    event MarketRegistered(uint256 indexed marketId, address indexed market, string metadataCid);

    error NotFactory();
    error NotMarketOwner();
    error AlreadyRegistered();

    function registerMarket(uint256 marketId, address market, string calldata metadataCid) external;
    function mint(address to, uint256 id, uint256 amount) external;
    function burn(address from, uint256 id, uint256 amount) external;
    function tokenId(uint256 marketId, uint8 outcome) external pure returns (uint256);
}
