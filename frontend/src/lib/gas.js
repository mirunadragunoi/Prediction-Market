import { ethers } from "ethers";

// estimez gazul si costul unei tx inainte de trimitere
// fn = contract.buy, args = [outcome, minOut], overrides = { value }
// erorile din estimateGas trec mai departe, le decodeaza GasInfo
export async function estimateTx(provider, fn, args, overrides = {}) {
  const gas = await fn.estimateGas(...args, overrides);
  const feeData = await provider.getFeeData();
  const price = feeData.maxFeePerGas ?? feeData.gasPrice;
  if (price == null) throw new Error("Reteaua nu a dat un pret pentru gaz");
  const priceKey = feeData.maxFeePerGas != null ? "maxFeePerGas" : "gasPrice";

  const gasLimit = (gas * 120n) / 100n; // 20% marja, starea se poate schimba pana intra tx
  const maxCostWei = gasLimit * price;
  // panoul trimite tx cu { value, ...txOverrides }, ca sa nu coste mai mult de maxCostWei
  const txOverrides = { gasLimit, [priceKey]: price };
  return { gas, gasLimit, price, maxCostWei, txOverrides };
}

// cost in usd cu feed ul eth/usd (8 zecimale)
export async function toUsd(costWei, ethUsdFeed) {
  const [, answer] = await ethUsdFeed.latestRoundData();
  return (Number(ethers.formatEther(costWei)) * Number(answer)) / 1e8;
}
