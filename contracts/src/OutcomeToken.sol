// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {ERC1155Supply} from "@openzeppelin/contracts/token/ERC1155/extensions/ERC1155Supply.sol";
import {IOutcomeToken} from "./interfaces/IOutcomeToken.sol";

// actiunile DA si NU ale tuturor pietelor, id = marketId * 2 + outcome
contract OutcomeToken is ERC1155Supply, IOutcomeToken {
    address public immutable factory;
    mapping(uint256 => address) public marketOf;
    mapping(uint256 => string) public metadataCid;

    modifier onlyFactory() {
        if (msg.sender != factory) revert NotFactory();
        _;
    }

    // doar piata care detine id ul poate face mint si burn pe el
    modifier onlyMarketOf(uint256 id) {
        if (marketOf[id / 2] != msg.sender) revert NotMarketOwner();
        _;
    }

    // uri gol, il construiesc in uri() din cid ul fiecarei piete
    constructor(address _factory) ERC1155("") {
        factory = _factory;
    }

    function registerMarket(uint256 marketId, address market, string calldata cid) external onlyFactory {
        if (marketOf[marketId] != address(0)) revert AlreadyRegistered();
        marketOf[marketId] = market;
        metadataCid[marketId] = cid;
        emit MarketRegistered(marketId, market, cid);
    }

    function mint(address to, uint256 id, uint256 amount) external onlyMarketOf(id) {
        _mint(to, id, amount, "");
    }

    // nu cer approve de la user, piata trebuie sa arda doar de la msg.sender
    function burn(address from, uint256 id, uint256 amount) external onlyMarketOf(id) {
        _burn(from, id, amount);
    }

    function tokenId(uint256 marketId, uint8 outcome) external pure returns (uint256) {
        return marketId * 2 + outcome;
    }

    // DA si NU au aceeasi metadata, cea a pietei
    function uri(uint256 id) public view override returns (string memory) {
        return string.concat("ipfs://", metadataCid[id / 2]);
    }
}
