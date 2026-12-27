// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {IPredictionMarket} from "../interfaces/IPredictionMarket.sol";
import {IOutcomeToken} from "../interfaces/IOutcomeToken.sol";
import {IPriceFeed} from "../interfaces/IPriceFeed.sol";

// storage si modifiers comune pt trading, lichiditate si rezolvare
abstract contract MarketBase is Initializable, ReentrancyGuardTransient, IPredictionMarket {
    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;

    // shares blocate la prima depunere pe address(0), ca pool ul sa nu ajunga niciodata gol
    uint256 internal constant LOCKED_SHARES = 1000;

    // slot 0 pachetat 20 + 8 + 1 + 1 + 2 bytes
    IPriceFeed public feed;
    uint64 public expiry;
    State public state;
    uint8 public winningOutcome;
    uint16 public feeBps;

    IOutcomeToken public outcomeToken;
    uint256 public marketId;
    int256 public strike;

    // amm
    uint256 public reserveYes;
    uint256 public reserveNo;
    uint256 public collateral;

    // lp si comisioane, folosite de MarketLiquidity
    uint256 public totalShares;
    mapping(address => uint256) public shares;
    uint256 public accFeePerShare;
    mapping(address => uint256) internal feeDebt;
    mapping(address => uint256) internal claimable;

    // modifiers
    modifier beforeExpiry() {
        if (block.timestamp >= expiry) revert TradingClosed();
        _;
    }

    modifier inState(State s) {
        if (state != s) revert WrongState(state);
        _;
    }

    modifier validOutcome(uint8 outcome) {
        if (outcome > NO) revert InvalidOutcome();
        _;
    }

    modifier nonZero(uint256 amount) {
        if (amount == 0) revert ZeroAmount();
        _;
    }

    // init apelat din PredictionMarket.initialize
    function _initBase(
        uint256 _marketId,
        address _outcomeToken,
        address _feed,
        int256 _strike,
        uint64 _expiry,
        uint16 _feeBps
    ) internal onlyInitializing {
        marketId = _marketId;
        outcomeToken = IOutcomeToken(_outcomeToken);
        feed = IPriceFeed(_feed);
        strike = _strike;
        expiry = _expiry;
        feeBps = _feeBps;
        state = State.Open;
    }

    // implementate in MarketLiquidity
    // _addLiquidity e folosita si la init, _distributeFee la fiecare trade
    function _addLiquidity(address provider, uint256 amount) internal virtual returns (uint256);
    function _distributeFee(uint256 fee) internal virtual;

    // id ul de token pt outcome
    function _tokenId(uint8 outcome) internal view returns (uint256) {
        return marketId * 2 + outcome;
    }

    // trimit eth cu call, revert daca nu merge
    function _sendEth(address to, uint256 amount) internal {
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
