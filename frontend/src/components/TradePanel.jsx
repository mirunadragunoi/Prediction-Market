import { useState } from "react";
import { formatUnits, parseUnits } from "ethers";
import { marketStatus } from "../hooks/useMarkets.js";
import { minOut, useOutcomeBalances, useQuote } from "../hooks/useTrade.js";
import { formatEth, formatPercent, formatShares } from "../lib/format.js";
import "./market.css";

const SIDES = ["DA", "NU"];
const MAX_SLIPPAGE = 50;

// "1,5" sau "1.5" -> bigint cu atatea zecimale, null daca nu e un numar pozitiv
function parseAmount(text, decimals = 18) {
  const clean = text.trim().replace(",", ".");
  if (!/^(\d+\.?\d*|\.\d+)$/.test(clean)) return null;
  try {
    return parseUnits(clean, decimals);
  } catch {
    return null;
  }
}

function closedMessage(status) {
  if (status === "expired") return "Piata a expirat, nu se mai poate tranzactiona.";
  if (status === "cancelled") return "Piata a fost anulata.";
  return "Piata e rezolvata.";
}

function quoteErrorText(error) {
  if (error.revert?.name === "NoLiquidity") return "Piata nu mai are lichiditate.";
  return "Nu am putut calcula oferta. Incearca din nou.";
}

function impactText(impact) {
  return Number.isFinite(impact) ? `${Math.max(0, impact).toFixed(2)}%` : "foarte mare";
}

function Preview({ quote, isBuy, outcome, amount, slippageBps }) {
  const format = isBuy ? formatShares : formatEth;
  return (
    <>
      <dl className="trade-preview">
        <dt>Primesti</dt>
        <dd>
          {format(quote.out)} {isBuy && SIDES[outcome]}
        </dd>
        {slippageBps !== null && (
          <>
            <dt>Minim acceptat</dt>
            <dd>{format(minOut(quote.out, slippageBps))}</dd>
          </>
        )}
        <dt>Comision</dt>
        <dd>{formatEth(quote.fee)}</dd>
        <dt>Pret mediu pe actiune</dt>
        <dd>{formatEth(quote.averagePrice)}</dd>
        <dt>Probabilitate DA dupa</dt>
        <dd>{formatPercent(quote.newPriceYes)}</dd>
        <dt>Impact asupra pretului</dt>
        <dd className={`impact-${quote.level}`}>{impactText(quote.impact)}</dd>
        {isBuy && (
          <>
            <dt>Profit daca iese {SIDES[outcome]}</dt>
            <dd>{formatEth(quote.out - amount)}</dd>
          </>
        )}
      </dl>
      {quote.level !== "ok" && (
        <p className={`impact-${quote.level}`} role="alert">
          {quote.level === "danger"
            ? "Suma e foarte mare pt lichiditatea pietei, primesti un pret mult mai slab."
            : "Suma misca vizibil pretul. Poti incerca o suma mai mica."}
        </p>
      )}
    </>
  );
}

// market, contract si now vin din useMarket, account din useWallet
export default function TradePanel({ market, contract, token, account, now }) {
  const [mode, setMode] = useState("buy");
  const [outcome, setOutcome] = useState(0);
  const [amountText, setAmountText] = useState("");
  const [slippageText, setSlippageText] = useState("1");

  const isBuy = mode === "buy";
  const status = marketStatus(market, now);
  const isOpen = status === "active";
  const amount = parseAmount(amountText);
  const slippage = parseAmount(slippageText, 2);
  const slippageBps = slippage !== null && slippage <= BigInt(MAX_SLIPPAGE * 100) ? slippage : null;

  const balances = useOutcomeBalances({ token, market, account });
  const balance = balances?.[outcome];
  const { quote, error, loading } = useQuote({ contract, market, mode, outcome, amount: isOpen ? amount : null });

  const switchMode = (next) => {
    setMode(next);
    // suma era in alta unitate
    setAmountText("");
  };

  let problem = null;
  if (amountText.trim() && amount === null) problem = "Scrie o suma valida, de ex. 0.5";
  else if (slippageBps === null) problem = `Toleranta trebuie sa fie intre 0 si ${MAX_SLIPPAGE}%.`;
  else if (!isBuy && balance !== undefined && amount > balance) problem = "Nu ai atatea actiuni.";
  else if (error) problem = quoteErrorText(error);
  else if (quote?.out === 0n) problem = "Suma e prea mica, nu ai primi nimic.";

  if (!isOpen) return <p>{closedMessage(status)}</p>;

  return (
    <div className="trade-panel">
      <div className="market-toolbar">
        <button type="button" className="market-chip" aria-pressed={isBuy} onClick={() => switchMode("buy")}>
          Cumpara
        </button>
        <button type="button" className="market-chip" aria-pressed={!isBuy} onClick={() => switchMode("sell")}>
          Vinde
        </button>
      </div>
      <div className="market-toolbar">
        {SIDES.map((label, i) => (
          <button
            key={label}
            type="button"
            className="market-chip"
            aria-pressed={outcome === i}
            onClick={() => setOutcome(i)}
          >
            {label}
          </button>
        ))}
      </div>

      <label className="trade-field">
        {isBuy ? "Suma in ETH" : `Actiuni ${SIDES[outcome]} de vandut`}
        <input
          inputMode="decimal"
          autoComplete="off"
          placeholder="0.0"
          value={amountText}
          onChange={(e) => setAmountText(e.target.value)}
        />
      </label>
      {!isBuy && balance !== undefined && (
        <p className="trade-balance">
          Ai {formatShares(balance)} {SIDES[outcome]}{" "}
          <button
            type="button"
            className="market-chip"
            disabled={balance === 0n}
            onClick={() => setAmountText(formatUnits(balance, 18))}
          >
            Max
          </button>
        </p>
      )}
      <label className="trade-field">
        Toleranta de pret (%)
        <input
          inputMode="decimal"
          autoComplete="off"
          value={slippageText}
          onChange={(e) => setSlippageText(e.target.value)}
        />
      </label>

      {problem && (
        <p className="market-error" role="alert">
          {problem}
        </p>
      )}
      {loading && !problem && <p>Se calculeaza...</p>}
      {quote && quote.out > 0n && (
        <Preview quote={quote} isBuy={isBuy} outcome={outcome} amount={amount} slippageBps={slippageBps} />
      )}

      {/* placeholder pana la useTx (P3-06) si GasInfo (P2-06)
          tx: contract.buy(outcome, minOut, { value }) sau contract.sell(outcome, amount, minOut) */}
      <button type="button" className="trade-submit" disabled>
        {isBuy ? "Cumpara" : "Vinde"} {SIDES[outcome]}
      </button>
      <p>Trimiterea tranzactiilor nu e inca disponibila.</p>
    </div>
  );
}
