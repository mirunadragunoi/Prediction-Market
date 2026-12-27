// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IPredictionMarket {
    enum State { Open, Resolved, Cancelled }

    // events
    // newPriceYes = pretul DA dupa tx, frontend ul face graficul doar din events
    event Bought(address indexed buyer, uint8 indexed outcome, uint256 ethIn, uint256 fee, uint256 tokensOut, uint256 newPriceYes);
    event Sold(address indexed seller, uint8 indexed outcome, uint256 tokensIn, uint256 ethOut, uint256 fee, uint256 newPriceYes);
    event LiquidityAdded(address indexed provider, uint256 ethIn, uint256 sharesMinted);
    event LiquidityRemoved(address indexed provider, uint256 sharesBurned, uint256 ethOut, uint256 yesOut, uint256 noOut);
    event Split(address indexed user, uint256 amount);
    event Merged(address indexed user, uint256 amount);
    event FeesClaimed(address indexed provider, uint256 amount);
    event MarketResolved(uint8 indexed winningOutcome, int256 price, uint80 roundId);
    event MarketCancelled();
    event Redeemed(address indexed user, uint256 yesBurned, uint256 noBurned, uint256 payout);

    // errors
    // SlippageExceeded e folosita si pt minShares la addLiquidity si minEthOut la removeLiquidity
    error InvalidOutcome();
    error ZeroAmount();
    error TradingClosed();
    error WrongState(State current);
    error SlippageExceeded(uint256 got, uint256 minimum);
    error NoLiquidity();
    error InsufficientShares();
    error TooEarly();
    error InvalidRound();
    error TransferFailed();
    error NotImplemented();

    // init, apelat doar de factory
    function initialize(
        uint256 marketId,
        address outcomeToken,
        address feed,
        int256 strike,
        uint64 expiry,
        uint16 feeBps,
        address creator
    ) external payable;

    // trading
    function buy(uint8 outcome, uint256 minTokensOut) external payable returns (uint256 tokensOut);
    function sell(uint8 outcome, uint256 tokensIn, uint256 minEthOut) external returns (uint256 ethOut);
    function split() external payable;
    function merge(uint256 amount) external;

    // lichiditate
    // dupa rezolvare minEthOut se pune 0, retragerea da doar tokenuri
    function addLiquidity(uint256 minShares) external payable returns (uint256 sharesMinted);
    function removeLiquidity(uint256 sharesToBurn, uint256 minEthOut) external;
    function claimFees() external returns (uint256 amount);

    // rezolvare
    function resolve(uint80 roundId) external;
    function cancel() external;
    function redeem() external returns (uint256 payout);

    // views
    function quoteBuy(uint8 outcome, uint256 ethIn) external view returns (uint256 tokensOut, uint256 fee);
    function quoteSell(uint8 outcome, uint256 tokensIn) external view returns (uint256 ethOut, uint256 fee);
    function priceYes() external view returns (uint256);
    function pendingFees(address provider) external view returns (uint256);
}
