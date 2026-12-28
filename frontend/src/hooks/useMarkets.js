import { useCallback, useEffect, useRef, useState } from "react";
import { formatStrike, shortAddress } from "../lib/format.js";
import { fetchMetadata } from "../lib/ipfs.js";

const STATUS_BY_STATE = ["open", "resolved", "cancelled"];
const EMPTY = { markets: [], clockOffset: 0 };

const wallClock = () => Math.floor(Date.now() / 1000);

// pe anvil timpul din lant poate fi inaintea ceasului, dupa evm_increaseTime
export const chainOffset = (blockTimestamp) => Math.max(0, blockTimestamp - wallClock());

// ora din lant, merge inainte si fara o citire noua, ca sa scada timpul ramas
export function useNow(offset) {
  const [clock, setClock] = useState(wallClock);
  useEffect(() => {
    const timer = setInterval(() => setClock(wallClock()), 30_000);
    return () => clearInterval(timer);
  }, []);
  return clock + offset;
}

// citesc toate pietele la acelasi bloc, ca pretul si rezervele sa se potriveasca intre ele
// getMarket(address, runner) e cel din lib/contracts.js
export async function loadMarkets({ factory, token, provider, getMarket }) {
  const block = await provider.getBlock("latest");
  const at = { blockTag: block.number };

  const count = await factory.marketCount(at);
  const addresses = count === 0n ? [] : await factory.getMarkets(0, count, at);
  const markets = await Promise.all(
    addresses.map((address) => loadMarket(getMarket(address, provider), address, token, at)),
  );
  return { markets, blockNumber: block.number, timestamp: block.timestamp };
}

export async function loadMarket(market, address, token, at) {
  const [marketId, feed, strike, expiry, state, winningOutcome, priceYes, reserveYes, reserveNo, collateral] =
    await Promise.all([
      market.marketId(at),
      market.feed(at),
      market.strike(at),
      market.expiry(at),
      market.state(at),
      market.winningOutcome(at),
      market.priceYes(at),
      market.reserveYes(at),
      market.reserveNo(at),
      market.collateral(at),
    ]);
  const cid = await token.metadataCid(marketId, at);
  return {
    address,
    marketId,
    feed,
    strike,
    expiry,
    state: Number(state),
    winningOutcome: Number(winningOutcome),
    priceYes,
    reserveYes,
    reserveNo,
    collateral,
    cid,
  };
}

// "active", "expired" (inca nerezolvata), "resolved" sau "cancelled"
export function marketStatus(market, now) {
  const status = STATUS_BY_STATE[market.state];
  if (status !== "open") return status;
  return now < Number(market.expiry) ? "active" : "expired";
}

// feedLabels = { adresa feed: "ETH/USD" }, fara el arat adresa scurtata
export function assetLabel(market, feedLabels = {}) {
  const feed = market.feed.toLowerCase();
  const known = Object.entries(feedLabels).find(([address]) => address.toLowerCase() === feed);
  return known ? known[1] : shortAddress(market.feed);
}

// titlul din ipfs, sau unul generat daca piata nu are metadata
export function marketTitle(market, metadata, feedLabels) {
  const name = metadata?.name;
  if (typeof name === "string" && name.trim()) return name;
  return `${assetLabel(market, feedLabels)} ≥ ${formatStrike(market.strike)}`;
}

// contractele si provider ul trebuie sa fie stabile intre randari (useMemo), altfel recitesc mereu
export function useMarkets({ factory, token, provider, getMarket }) {
  const ready = Boolean(factory && token && provider && getMarket);
  const [data, setData] = useState(EMPTY);
  const [metadata, setMetadata] = useState({});
  const [loading, setLoading] = useState(ready);
  const [error, setError] = useState(null);
  const now = useNow(data.clockOffset);
  const lastRequest = useRef(0);

  // dupa asta, raspunsul unei citiri pornite deja nu mai conteaza
  const cancelPending = useCallback(() => {
    lastRequest.current++;
  }, []);

  const refresh = useCallback(async () => {
    if (!ready) return;
    const request = ++lastRequest.current;
    const isCurrent = () => request === lastRequest.current;
    setLoading(true);
    try {
      const { markets, timestamp } = await loadMarkets({ factory, token, provider, getMarket });
      if (!isCurrent()) return;
      setData({ markets, clockOffset: chainOffset(timestamp) });
      setError(null);
      // ipfs poate fi lent, deci arat lista si pun titlurile pe masura ce vin
      for (const { cid } of markets) {
        if (!cid) continue;
        fetchMetadata(cid).then((found) => {
          if (found && isCurrent()) setMetadata((old) => ({ ...old, [cid]: found }));
        });
      }
    } catch (err) {
      if (isCurrent()) setError(err);
    } finally {
      if (isCurrent()) setLoading(false);
    }
  }, [ready, factory, token, provider, getMarket]);

  useEffect(() => {
    refresh();
    return () => {
      // alta retea sau alt cont, nu amestec pietele vechi cu cele noi
      cancelPending();
      setData(EMPTY);
      setError(null);
      setLoading(false);
    };
  }, [refresh, cancelPending]);

  return { markets: data.markets, metadata, now, ready, loading, error, refresh };
}
