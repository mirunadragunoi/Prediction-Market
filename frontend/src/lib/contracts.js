import { ethers } from "ethers";
import FactoryAbi from "../abi/MarketFactory.json";
import MarketAbi from "../abi/PredictionMarket.json";
import OutcomeTokenAbi from "../abi/OutcomeToken.json";
import FeedAbi from "../abi/MockPriceFeed.json";

// { 31337: {...}, 11155111: {...} }, scrise de scripts/sync-frontend.sh
// o retea noua apare singura dupa deploy + sync, fara import scris de mana
const files = import.meta.glob("../config/addresses.*.json", { eager: true, import: "default" });
const ADDRESSES = Object.fromEntries(
  Object.entries(files).map(([path, addresses]) => [path.match(/addresses\.(\d+)\.json$/)[1], addresses]),
);

// runner = provider pt citiri sau signer pt tx
// null daca nu am facut deploy pe reteaua asta
// face obiecte noi la fiecare apel, deci in componente il chemi din useMemo
export function getContracts(chainId, runner) {
  const a = ADDRESSES[Number(chainId)];
  if (!a) return null;
  const feeds = [{ label: "ETH/USD", address: a.ethUsdFeed }];
  if (a.btcUsdFeed) feeds.push({ label: "BTC/USD", address: a.btcUsdFeed });
  return {
    factory: new ethers.Contract(a.factory, FactoryAbi, runner),
    token: new ethers.Contract(a.outcomeToken, OutcomeTokenAbi, runner),
    ethUsdFeed: getFeed(a.ethUsdFeed, runner),
    feeds,
    // forma ceruta de MarketList si MarketPage
    feedLabels: Object.fromEntries(feeds.map(({ address, label }) => [address, label])),
    deployBlock: Number(a.deployBlock ?? 0),
    addresses: a,
  };
}

export function getMarket(address, runner) {
  return new ethers.Contract(address, MarketAbi, runner);
}

// MockPriceFeed are aceleasi functii de citire ca un feed chainlink, deci abi ul merge si pe sepolia
export function getFeed(address, runner) {
  return new ethers.Contract(address, FeedAbi, runner);
}
