import { useEffect, useState } from "react";
import { impactLevel, priceImpact, sellPriceImpact } from "../lib/format.js";
import { estimateTx } from "../lib/gas.js";

const WAD = 10n ** 18n;
const DEBOUNCE_MS = 300;
const NO_QUOTE = { key: null, quote: null, error: null };

// cat primesc cel putin, slippageBps = 100 inseamna 1%
export function minOut(quoted, slippageBps) {
  return (quoted * (10_000n - BigInt(slippageBps))) / 10_000n;
}

// mode = "buy" (amount in wei) sau "sell" (amount in actiuni)
// iau quote ul si rezervele de la acelasi bloc, ca pretul nou sa iasa exact
export async function loadQuote({ contract, mode, outcome, amount }) {
  const at = { blockTag: await contract.runner.provider.getBlockNumber() };
  const isBuy = mode === "buy";
  const [[out, fee], reserveYes, reserveNo, priceYes] = await Promise.all([
    isBuy ? contract.quoteBuy(outcome, amount, at) : contract.quoteSell(outcome, amount, at),
    contract.reserveYes(at),
    contract.reserveNo(at),
    contract.priceYes(at),
  ]);

  // aceleasi rezerve ca in MarketTrading, delta = eth net care intra sau eth brut care iese
  const delta = isBuy ? amount - fee : out + fee;
  const [own, other] = outcome === 0 ? [reserveYes, reserveNo] : [reserveNo, reserveYes];
  const newOwn = isBuy ? own + delta - out : own + amount - delta;
  const newOther = isBuy ? other + delta : other - delta;
  const newYes = outcome === 0 ? newOwn : newOther;
  const newNo = outcome === 0 ? newOther : newOwn;

  // fara comision, ca procentul sa arate doar cat misc pretul
  const impact = isBuy
    ? priceImpact(delta, out, priceYes, outcome)
    : sellPriceImpact(amount, delta, priceYes, outcome);
  const [eth, tokens] = isBuy ? [amount, out] : [out, amount];

  return {
    out,
    fee,
    newPriceYes: (newNo * WAD) / (newYes + newNo),
    // pretul mediu pe actiune, cu tot cu comision
    averagePrice: tokens === 0n ? null : (eth * WAD) / tokens,
    impact,
    level: impactLevel(impact),
  };
}

// amount null sau 0 = nu am ce cere, market se schimba la fiecare refresh si cer din nou
export function useQuote({ contract, market, mode, outcome, amount }) {
  const key = contract && amount ? `${market.address}-${mode}-${outcome}-${amount}` : null;
  const [result, setResult] = useState(NO_QUOTE);

  // uit oferta cand se schimba suma, altfel daca o scriu din nou dupa un trade as vedea pretul vechi
  useEffect(() => () => setResult(NO_QUOTE), [key]);

  useEffect(() => {
    if (!key) return;
    let active = true;
    const timer = setTimeout(async () => {
      try {
        const quote = await loadQuote({ contract, mode, outcome, amount });
        if (active) setResult({ key, quote, error: null });
      } catch (error) {
        if (active) setResult({ key, quote: null, error });
      }
    }, DEBOUNCE_MS);
    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [key, contract, market, mode, outcome, amount]);

  // un quote pt alta suma nu il arat niciodata
  const isCurrent = key !== null && result.key === key;
  return {
    quote: isCurrent ? result.quote : null,
    error: isCurrent ? result.error : null,
    loading: key !== null && !isCurrent,
  };
}

// cat costa cel mult gazul, pana la GasInfo (P2-06)
// request = { fn, args, overrides } stabil intre randari (useMemo), null = nu am ce estima
export function useGasEstimate({ provider, request }) {
  const [result, setResult] = useState({ request: null, maxCostWei: null, error: null });

  useEffect(() => {
    if (!request) return;
    let active = true;
    estimateTx(provider, request.fn, request.args, request.overrides).then(
      ({ maxCostWei }) => active && setResult({ request, maxCostWei, error: null }),
      (error) => active && setResult({ request, maxCostWei: null, error }),
    );
    return () => {
      active = false;
    };
  }, [provider, request]);

  return request !== null && result.request === request ? result : { maxCostWei: null, error: null };
}

// soldurile [DA, NU] ale contului, null cat nu le stiu
export function useOutcomeBalances({ token, market, account }) {
  const key = token && account ? `${market.address}-${account}` : null;
  const [result, setResult] = useState({ key: null, balances: null });

  useEffect(() => {
    if (!key) return;
    let active = true;
    const yesId = market.marketId * 2n;
    Promise.all([token.balanceOf(account, yesId), token.balanceOf(account, yesId + 1n)]).then(
      (balances) => active && setResult({ key, balances }),
      () => active && setResult({ key, balances: null }),
    );
    return () => {
      active = false;
    };
  }, [key, token, market, account]);

  return key !== null && result.key === key ? result.balances : null;
}
