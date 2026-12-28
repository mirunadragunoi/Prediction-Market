// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {OutcomeToken} from "./OutcomeToken.sol";
import {IPredictionMarket} from "./interfaces/IPredictionMarket.sol";

// creeaza pietele ca clone eip 1167 ale unei implementari
contract MarketFactory is Ownable {
    uint16 public constant FEE_BPS = 200;
    uint256 public constant MIN_LIQUIDITY = 0.01 ether;
    uint256 public constant MIN_DURATION = 1 hours;
    uint256 public constant MAX_DURATION = 365 days;

    address public immutable implementation;
    OutcomeToken public immutable outcomeToken;

    address[] internal markets;
    mapping(address => bool) public allowedFeeds;
    mapping(address => bool) public isMarket;

    error FeedNotAllowed(address feed);
    error InvalidExpiry();
    error InvalidStrike();
    error InsufficientLiquidity();

    event MarketCreated(
        uint256 indexed marketId,
        address indexed market,
        address indexed creator,
        address feed,
        int256 strike,
        uint64 expiry,
        string metadataCid
    );
    event FeedAllowed(address indexed feed, bool allowed);

    // factory ul creeaza tokenul, deci e singurul care poate inregistra piete
    constructor(address _implementation) Ownable(msg.sender) {
        implementation = _implementation;
        outcomeToken = new OutcomeToken(address(this));
    }

    function createMarket(address feed, int256 strike, uint64 expiry, string calldata metadataCid)
        external
        payable
        returns (uint256 marketId, address market)
    {
        if (!allowedFeeds[feed]) revert FeedNotAllowed(feed);
        if (strike <= 0) revert InvalidStrike();
        if (expiry < block.timestamp + MIN_DURATION || expiry > block.timestamp + MAX_DURATION) revert InvalidExpiry();
        if (msg.value < MIN_LIQUIDITY) revert InsufficientLiquidity();

        marketId = markets.length;
        market = Clones.clone(implementation);
        markets.push(market);
        isMarket[market] = true;

        // initializez in aceeasi tx cu clonarea, ca nimeni sa nu apuce sa o faca inaintea mea
        outcomeToken.registerMarket(marketId, market, metadataCid);
        IPredictionMarket(market).initialize{value: msg.value}(
            marketId, address(outcomeToken), feed, strike, expiry, FEE_BPS, msg.sender
        );

        emit MarketCreated(marketId, market, msg.sender, feed, strike, expiry, metadataCid);
    }

    function setFeedAllowed(address feed, bool allowed) external onlyOwner {
        allowedFeeds[feed] = allowed;
        emit FeedAllowed(feed, allowed);
    }

    function marketCount() external view returns (uint256) {
        return markets.length;
    }

    // pe bucati, ca lista poate creste oricat si nu ar mai incape intr un apel
    function getMarkets(uint256 offset, uint256 limit) external view returns (address[] memory page) {
        uint256 total = markets.length;
        if (offset >= total) return page;

        uint256 available = total - offset;
        uint256 size = limit < available ? limit : available;
        page = new address[](size);
        for (uint256 i = 0; i < size; i++) {
            page[i] = markets[offset + i];
        }
    }
}
