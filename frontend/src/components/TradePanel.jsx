import { useMemo, useState } from "react";
import { formatUnits } from "ethers";
import { marketStatus } from "../hooks/useMarkets.js";
import { minOut, useGasEstimate, useOutcomeBalances, useQuote } from "../hooks/useTrade.js";
import { useTx } from "../hooks/useTx.js";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { decodeError } from "../lib/errors.js";
import { formatEth, formatPercent, formatShares } from "../lib/format.js";
import TxStatus from "./TxStatus.jsx";
import "./market.css";

const SIDES = ["DA", "NU"];
const MAX_SLIPPAGE = 50;

// gol, "0" sau "0.", adica inca se scrie suma
const isBlank = (text) => /^[0.,\s]*$/.test(text);

// "1" -> 100n, 0 e permis, null daca nu e intre 0 si MAX_SLIPPAGE
function parseSlippage(text) {
  if (/^\s*0+([.,]0*)?\s*$/.test(text)) return 0n;
  const bps = parseAmount(text, 2);
  return bps !== null && bps <= BigInt(MAX_SLIPPAGE * 100) ? bps : null;
}

function closedMessage(status) {
  if (status === "expired") return "Piata a expirat, nu se mai poate tranzactiona.";
  if (status === "cancelled") return "Piata a fost anulata.";
  return "Piata e rezolvata.";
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

// market, contract, now si refresh vin din useMarket, account din useWallet
export default function TradePanel({ market, contract, token, account, now, refresh }) {
  const { provider, signer, balance: ethBalance } = useWallet();
  const tx = useTx();
  const [mode, setMode] = useState("buy");
  const [outcome, setOutcome] = useState(0);
  const [amountText, setAmountText] = useState("");
  const [slippageText, setSlippageText] = useState("1");

  const isBuy = mode === "buy";
  const status = marketStatus(market, now);
  const isOpen = status === "active";
  const amount = parseAmount(amountText);
  const slippageBps = parseSlippage(slippageText);

  const balances = useOutcomeBalances({ token, market, account });
  const balance = balances?.[outcome];
  const { quote, error, loading } = useQuote({ contract, market, mode, outcome, amount: isOpen ? amount : null });

  const switchMode = (next) => {
    setMode(next);
    // suma era in alta unitate
    setAmountText("");
  };

  let problem = null;
  if (!isBlank(amountText) && amount === null) problem = "Scrie o suma valida, de ex. 0.5";
  else if (slippageBps === null) problem = `Toleranta trebuie sa fie intre 0 si ${MAX_SLIPPAGE}%.`;
  else if (isBuy && ethBalance !== null && amount > ethBalance) problem = "Nu ai destui ETH.";
  else if (!isBuy && balance !== undefined && amount > balance) problem = "Nu ai atatea actiuni.";
  else if (error) problem = decodeError(error);
  else if (quote?.out === 0n) problem = "Suma e prea mica, nu ai primi nimic.";

  // contract citeste prin provider, pt tx am nevoie de unul legat la signer
  const writer = useMemo(() => (signer ? contract.connect(signer) : null), [contract, signer]);
  const min = quote && !problem ? minOut(quote.out, slippageBps) : null;
  const request = useMemo(() => {
    if (!writer || min === null) return null;
    return isBuy
      ? { fn: writer.buy, args: [outcome, min], overrides: { value: amount } }
      : { fn: writer.sell, args: [outcome, amount, min], overrides: {} };
  }, [writer, isBuy, outcome, amount, min]);
  const gas = useGasEstimate({ provider, request });
  const gasError = gas.error && decodeError(gas.error);

  const submit = (e) => {
    e.preventDefault();
    if (!request) return;
    tx.send(request.fn, request.args, {
      overrides: request.overrides,
      onSuccess: () => {
        // poate a scris deja alta suma cat astepta confirmarea
        setAmountText((text) => (text === amountText ? "" : text));
        refresh();
      },
    });
  };

  if (!isOpen) {
    return (
      <>
        <p>{closedMessage(status)}</p>
        <TxStatus tx={tx} />
      </>
    );
  }

  return (
    <form className="trade-panel" onSubmit={submit}>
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

      {/* GasInfo, P2-06 */}
      {gas.maxCostWei !== null && <p>Gaz: cel mult {formatEth(gas.maxCostWei, 6)}</p>}
      {gasError && !tx.isBusy && gasError !== tx.error && (
        <p className="market-error" role="alert">
          {gasError}
        </p>
      )}
      <button type="submit" className="trade-submit" disabled={!request || tx.isBusy}>
        {isBuy ? "Cumpara" : "Vinde"} {SIDES[outcome]}
      </button>
      {!account && <p>Conecteaza portofelul ca sa tranzactionezi.</p>}
      <TxStatus tx={tx} />
    </form>
  );
}
