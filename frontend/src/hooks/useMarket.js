import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { fetchMetadata } from "../lib/ipfs.js";
import { chainOffset, loadMarket, useNow } from "./useMarkets.js";

const HALF = 5n * 10n ** 17n;
const CHUNK = 5000;
const MAX_CHUNKS = 400;

// ce tin minte din fiecare event, amount = suma dupa care decid daca il arat
const PARSERS = {
  Bought: (a) => ({
    type: "buy",
    user: a.buyer,
    outcome: Number(a.outcome),
    eth: a.ethIn,
    tokens: a.tokensOut,
    fee: a.fee,
    priceYes: a.newPriceYes,
    amount: a.ethIn,
  }),
  Sold: (a) => ({
    type: "sell",
    user: a.seller,
    outcome: Number(a.outcome),
    eth: a.ethOut,
    tokens: a.tokensIn,
    fee: a.fee,
    priceYes: a.newPriceYes,
    amount: a.tokensIn,
  }),
  LiquidityAdded: (a) => ({
    type: "add",
    user: a.provider,
    eth: a.ethIn,
    shares: a.sharesMinted,
    amount: a.ethIn,
  }),
  // removeLiquidity(0) nu da revert, deci pot aparea events goale
  LiquidityRemoved: (a) => ({
    type: "remove",
    user: a.provider,
    eth: a.ethOut,
    shares: a.sharesBurned,
    yesOut: a.yesOut,
    noOut: a.noOut,
    amount: a.sharesBurned,
  }),
};
const ACTIVITY_EVENTS = Object.keys(PARSERS);
// nu apar in istoric, dar schimba starea pietei sau soldurile
const REFRESH_EVENTS = ["Split", "Merged", "FeesClaimed", "MarketResolved", "MarketCancelled", "Redeemed"];

// log = EventLog din ethers, intorc null daca suma e 0
export function parseActivity(log) {
  const { amount, ...entry } = PARSERS[log.eventName](log.args);
  if (amount === 0n) return null;
  return {
    ...entry,
    key: `${log.transactionHash}-${log.index}`,
    transactionHash: log.transactionHash,
    blockNumber: log.blockNumber,
    logIndex: log.index,
  };
}

// acelasi event poate veni si din istoric, si live
export function mergeActivity(...lists) {
  const byKey = new Map();
  for (const entry of lists.flat()) byKey.set(entry.key, entry);
  return [...byKey.values()].sort((a, b) => a.blockNumber - b.blockNumber || a.logIndex - b.logIndex);
}

// lichiditatea nu schimba pretul, deci punctele vin doar din buy si sell
// created = blocul crearii, cand pretul e mereu 50%
export function toPricePoints(activity, created) {
  const trades = activity.filter((entry) => entry.priceYes !== undefined);
  const points = trades.map(({ blockNumber, timestamp, priceYes }) => ({ blockNumber, timestamp, priceYes }));
  return created ? [{ ...created, priceYes: HALF }, ...points] : points;
}

// intai tot intervalul, iar daca rpc ul il refuza citesc pe bucati
export async function queryLogs(contract, filter, fromBlock, toBlock) {
  try {
    return await contract.queryFilter(filter, fromBlock, toBlock);
  } catch (err) {
    const chunks = Math.ceil((toBlock - fromBlock + 1) / CHUNK);
    if (chunks <= 1 || chunks > MAX_CHUNKS) throw err;
    const logs = [];
    for (let start = fromBlock; start <= toBlock; start += CHUNK) {
      logs.push(...(await contract.queryFilter(filter, start, Math.min(start + CHUNK - 1, toBlock))));
    }
    return logs;
  }
}

// pun timestamp pe fiecare intrare, un bloc il cer o singura data
async function withTimestamps(entries, provider, cache) {
  const load = (number) => {
    if (!cache.has(number)) {
      const request = provider.getBlock(number).then((block) => block.timestamp);
      // o eroare de retea nu trebuie sa ramana in cache
      request.catch(() => cache.delete(number));
      cache.set(number, request);
    }
    return cache.get(number);
  };
  return Promise.all(entries.map(async (entry) => ({ ...entry, timestamp: await load(entry.blockNumber) })));
}

// deployBlock = blocul factory ului, pe sepolia e nevoie de el ca sa nu caut de la 0
export async function loadHistory({ market, factory, provider, deployBlock = 0, cache = new Map() }) {
  const latest = await provider.getBlockNumber();
  const address = await market.getAddress();
  const [createdLog] = await queryLogs(factory, factory.filters.MarketCreated(null, address), deployBlock, latest);
  const fromBlock = createdLog?.blockNumber ?? deployBlock;

  const logs = await Promise.all(
    ACTIVITY_EVENTS.map((name) => queryLogs(market, market.filters[name](), fromBlock, latest)),
  );
  const entries = logs.flat().map(parseActivity).filter(Boolean);
  const [created] = createdLog ? await withTimestamps([{ blockNumber: fromBlock }], provider, cache) : [null];
  return { created, activity: mergeActivity(await withTimestamps(entries, provider, cache)) };
}

const EMPTY = { market: null, clockOffset: 0 };
const NO_HISTORY = { created: null, activity: [] };

// datele unei piete, istoricul si events live
// ca la useMarkets, contractele si provider ul trebuie sa fie stabile intre randari
export function useMarket({ address, factory, token, provider, getMarket, deployBlock = 0 }) {
  const contract = useMemo(
    () => (address && provider && getMarket ? getMarket(address, provider) : null),
    [address, provider, getMarket],
  );
  const [data, setData] = useState(EMPTY);
  const [history, setHistory] = useState(NO_HISTORY);
  const [metadata, setMetadata] = useState(null);
  const [error, setError] = useState(null);
  const [historyError, setHistoryError] = useState(null);
  const lastRequest = useRef(0);

  const cancelPending = useCallback(() => {
    lastRequest.current++;
  }, []);

  const refresh = useCallback(async () => {
    if (!contract || !token) return;
    const request = ++lastRequest.current;
    const isCurrent = () => request === lastRequest.current;
    try {
      const block = await provider.getBlock("latest");
      const market = await loadMarket(contract, address, token, { blockTag: block.number });
      if (!isCurrent()) return;
      setData({ market, clockOffset: chainOffset(block.timestamp) });
      setError(null);
    } catch (err) {
      if (isCurrent()) setError(err);
    }
  }, [contract, address, token, provider]);

  useEffect(() => {
    refresh();
    return () => {
      cancelPending();
      setData(EMPTY);
      setError(null);
    };
  }, [refresh, cancelPending]);

  useEffect(() => {
    if (!contract || !factory) return;
    let active = true;
    const cache = new Map();
    const add = (entries) =>
      setHistory((old) => ({ ...old, activity: mergeActivity(old.activity, entries) }));

    // ethers pune payload ul ca ultim argument, log ul complet e in el
    const onActivity = async (...args) => {
      refresh();
      const entry = parseActivity(args.at(-1).log);
      if (!entry) return;
      try {
        const entries = await withTimestamps([entry], provider, cache);
        if (active) add(entries);
      } catch (err) {
        if (active) setHistoryError(err);
      }
    };
    const onRefresh = () => refresh();

    const start = async () => {
      try {
        // ma abonez inainte de istoric, ca sa nu pierd ce apare intre ele
        await Promise.all([
          ...ACTIVITY_EVENTS.map((name) => contract.on(name, onActivity)),
          ...REFRESH_EVENTS.map((name) => contract.on(name, onRefresh)),
        ]);
        if (!active) return;
        const loaded = await loadHistory({ market: contract, factory, provider, deployBlock, cache });
        if (!active) return;
        setHistory((old) => ({
          created: loaded.created,
          activity: mergeActivity(loaded.activity, old.activity),
        }));
      } catch (err) {
        if (active) setHistoryError(err);
      }
    };
    const started = start();

    return () => {
      active = false;
      setHistory(NO_HISTORY);
      setHistoryError(null);
      // off abia dupa ce s au terminat abonarile, altfel ar ramane listeners
      started.then(() => {
        for (const name of ACTIVITY_EVENTS) contract.off(name, onActivity);
        for (const name of REFRESH_EVENTS) contract.off(name, onRefresh);
      });
    };
  }, [contract, factory, provider, deployBlock, refresh]);

  const cid = data.market?.cid;
  useEffect(() => {
    if (!cid) return;
    let active = true;
    fetchMetadata(cid).then((found) => {
      if (active) setMetadata(found);
    });
    return () => {
      active = false;
      setMetadata(null);
    };
  }, [cid]);

  const pricePoints = useMemo(() => toPricePoints(history.activity, history.created), [history]);
  const now = useNow(data.clockOffset);

  return {
    contract,
    market: data.market,
    metadata,
    activity: history.activity,
    pricePoints,
    now,
    error,
    historyError,
    refresh,
  };
}
