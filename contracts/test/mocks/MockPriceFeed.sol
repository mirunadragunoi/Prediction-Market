// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPriceFeed} from "../../src/interfaces/IPriceFeed.sol";

// mock pt anvil si teste, setez pretul cu updateAnswer
contract MockPriceFeed is IPriceFeed {
    struct Round {
        int256 answer;
        uint256 updatedAt;
    }

    uint8 public immutable decimals;
    uint80 public latestRound;
    mapping(uint80 => Round) public rounds;

    constructor(uint8 _decimals, int256 initialAnswer) {
        decimals = _decimals;
        updateAnswer(initialAnswer);
    }

    // fiecare update e un round nou
    function updateAnswer(int256 answer) public {
        latestRound++;
        rounds[latestRound] = Round(answer, block.timestamp);
    }

    // doar pt teste, round cu id si timestamp alese de mine
    function setRound(uint80 roundId, int256 answer, uint256 updatedAt) external {
        rounds[roundId] = Round(answer, updatedAt);
        if (roundId > latestRound) latestRound = roundId;
    }

    function getRoundData(uint80 roundId) public view returns (uint80, int256, uint256, uint256, uint80) {
        Round memory r = rounds[roundId];
        require(r.updatedAt != 0, "no data");
        return (roundId, r.answer, r.updatedAt, r.updatedAt, roundId);
    }

    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80) {
        return getRoundData(latestRound);
    }
}
