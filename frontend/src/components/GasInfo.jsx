import { useEffect, useLayoutEffect, useState } from "react";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { getContracts } from "../lib/contracts.js";
import { decodeError } from "../lib/errors.js";
import { formatEth, formatUnits } from "../lib/format.js";
import { estimateTx, toUsd } from "../lib/gas.js";
import "./market.css";

const DEBOUNCE_MS = 300;
// pretul gazului se schimba la fiecare bloc, deci nu las o estimare veche
const REFRESH_MS = 15_000;
const NO_RESULT = { request: null, estimate: null, usd: null, error: null };

// request = { fn, args, overrides } stabil intre randari (useMemo), null = nu am ce estima
// onReady primeste txOverrides, sau null cat tx nu se poate trimite, deci trebuie sa fie stabil (setState)
export default function GasInfo({ request, onReady }) {
  const { provider, chainId } = useWallet();
  const [limitText, setLimitText] = useState("");
  const [result, setResult] = useState(NO_RESULT);

  useEffect(() => {
    if (!request) return;
    let active = true;
    const load = async () => {
      try {
        const estimate = await estimateTx(provider, request.fn, request.args, request.overrides);
        // fara pretul in dolari tx se poate trimite oricum
        const usd = await toUsd(estimate.maxCostWei, getContracts(chainId, provider).ethUsdFeed).catch(() => null);
        if (active) setResult({ request, estimate, usd, error: null });
      } catch (err) {
        if (active) setResult({ request, estimate: null, usd: null, error: decodeError(err) });
      }
    };
    const debounce = setTimeout(load, DEBOUNCE_MS);
    const timer = setInterval(load, REFRESH_MS);
    return () => {
      active = false;
      clearTimeout(debounce);
      clearInterval(timer);
    };
  }, [provider, chainId, request]);

  // estimarea altei cereri nu o arat si nu o trimit niciodata
  const { estimate, usd, error } = request !== null && result.request === request ? result : NO_RESULT;
  const loading = request !== null && !estimate && !error;

  const limit = parseAmount(limitText);
  let limitError = null;
  if (limitText.trim() && limit === null) limitError = "Limita de cost nu e o suma valida.";
  else if (estimate && limit !== null && estimate.maxCostWei > limit)
    limitError = "Gazul poate costa mai mult decat limita ta.";

  const txOverrides = estimate && !limitError ? estimate.txOverrides : null;
  // layout effect, ca butonul sa nu ramana activ nicio clipa cu gazul cererii vechi
  useLayoutEffect(() => {
    onReady(txOverrides);
    return () => onReady(null);
  }, [onReady, txOverrides]);

  return (
    <>
      {loading && <p>Se estimeaza gazul...</p>}
      {estimate && (
        <dl className="trade-preview">
          <dt>Gaz estimat</dt>
          <dd>{estimate.gas.toString()}</dd>
          <dt>Pret maxim gaz</dt>
          <dd>{formatUnits(estimate.price, 9, 4)} gwei</dd>
          <dt>Cost maxim gaz</dt>
          <dd>
            {formatEth(estimate.maxCostWei, 6)}
            {usd !== null && ` (${usd < 0.01 ? "<0.01" : usd.toFixed(2)} $)`}
          </dd>
        </dl>
      )}
      {(error ?? limitError) && (
        <p className="error" role="alert">
          {error ?? limitError}
        </p>
      )}
      <details>
        <summary>Limita de cost pentru gaz</summary>
        <label className="trade-field">
          Cost maxim acceptat (ETH)
          <input
            inputMode="decimal"
            autoComplete="off"
            placeholder="fara limita"
            value={limitText}
            onChange={(e) => setLimitText(e.target.value)}
          />
        </label>
      </details>
    </>
  );
}
