import { useEffect, useMemo, useState } from "react";
import { formatUnits } from "ethers";
import { marketStatus } from "../hooks/useMarkets.js";
import { minOut } from "../hooks/useTrade.js";
import { useTx } from "../hooks/useTx.js";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { decodeError } from "../lib/errors.js";
import { formatEth, formatPercent, formatShares } from "../lib/format.js";
import GasInfo from "./GasInfo.jsx";
import TxStatus from "./TxStatus.jsx";
import "./market.css";

const WAD = 10n ** 18n;
const MAX_SLIPPAGE = 50;
const NO_POOL = { key: null, pool: null, error: null };

// gol, "0" sau "0.", adica inca se scrie suma
const isBlank = (text) => /^[0.,\s]*$/.test(text);

// "1" -> 100n, 0 e permis, null daca nu e intre 0 si MAX_SLIPPAGE
function parseSlippage(text) {
  if (/^\s*0+([.,]0*)?\s*$/.test(text)) return 0n;
  const bps = parseAmount(text, 2);
  return bps !== null && bps <= BigInt(MAX_SLIPPAGE * 100) ? bps : null;
}

// la fel ca AMMMath.calcAddLiquidity, ce intra in pool rotunjesc in sus, shares urile in jos
function previewAdd(amount, { reserveYes, reserveNo, totalShares }) {
  const max = reserveYes > reserveNo ? reserveYes : reserveNo;
  const addYes = (amount * reserveYes + max - 1n) / max;
  const addNo = (amount * reserveNo + max - 1n) / max;
  return { shares: (amount * totalShares) / max, yes: amount - addYes, no: amount - addNo };
}

// la fel ca removeLiquidity, perechile DA + NU devin eth doar cat piata nu e rezolvata sau anulata
function previewRemove(shares, { reserveYes, reserveNo, totalShares }, isOpen) {
  const outYes = (reserveYes * shares) / totalShares;
  const outNo = (reserveNo * shares) / totalShares;
  const pairs = outYes < outNo ? outYes : outNo;
  const eth = isOpen ? pairs : 0n;
  return { eth, yes: outYes - eth, no: outNo - eth };
}

// totul de la acelasi bloc, altfel preview ul nu iese exact ca in contract
async function loadPool(contract, account) {
  const at = { blockTag: await contract.runner.provider.getBlockNumber() };
  const [reserveYes, reserveNo, totalShares, shares, fees] = await Promise.all([
    contract.reserveYes(at),
    contract.reserveNo(at),
    contract.totalShares(at),
    account ? contract.shares(account, at) : 0n,
    account ? contract.pendingFees(account, at) : 0n,
  ]);
  return { reserveYes, reserveNo, totalShares, shares, fees };
}

// market e obiect nou la fiecare refresh din useMarket, deci pool ul se reciteste odata cu piata
function usePool({ market, contract, account }) {
  const key = `${market.address}-${account}`;
  const [result, setResult] = useState(NO_POOL);

  useEffect(() => {
    let active = true;
    loadPool(contract, account).then(
      (pool) => active && setResult({ key, pool, error: null }),
      (err) => active && setResult({ key, pool: null, error: decodeError(err) }),
    );
    return () => {
      active = false;
    };
  }, [key, market, contract, account]);

  // shares urile altui cont nu le arat niciodata
  return result.key === key ? result : NO_POOL;
}

// props urile vin din MarketPage, signer ul din useWallet
// token nu imi trebuie, actiunile le arata PositionPanel
export default function LiquidityPanel({ market, contract, account, now, refresh }) {
  const { signer, balance } = useWallet();
  const tx = useTx();
  const { pool, error } = usePool({ market, contract, account });
  const [mode, setMode] = useState("add");
  const [amountText, setAmountText] = useState("");
  const [slippageText, setSlippageText] = useState("1");
  const [txOverrides, setTxOverrides] = useState(null);
  const [claimOverrides, setClaimOverrides] = useState(null);

  const status = marketStatus(market, now);
  const canAdd = status === "active";
  // dupa expirare piata ramane open in contract pana la resolve sau cancel, deci retragerea da inca eth
  const isOpen = canAdd || status === "expired";
  const isAdd = canAdd && mode === "add";
  const amount = parseAmount(amountText);
  const slippageBps = parseSlippage(slippageText);

  let preview = null;
  if (pool && amount !== null) preview = isAdd ? previewAdd(amount, pool) : previewRemove(amount, pool, isOpen);

  let problem = null;
  if (!isBlank(amountText) && amount === null) problem = "Scrie o suma valida, de ex. 0.5";
  else if (isOpen && slippageBps === null) problem = `Toleranta trebuie sa fie intre 0 si ${MAX_SLIPPAGE}%.`;
  else if (isAdd && balance !== null && amount > balance) problem = "Nu ai destui ETH.";
  else if (!isAdd && account && pool && amount > pool.shares) problem = "Nu ai atatea shares.";
  else if (isAdd && preview?.shares === 0n) problem = "Suma e prea mica, nu ai primi shares.";
  else if (!isAdd && preview && preview.eth + preview.yes + preview.no === 0n)
    problem = "Suma e prea mica, nu ai primi nimic.";

  // contract citeste prin provider, pt tx am nevoie de unul legat la signer
  const writer = useMemo(() => (signer ? contract.connect(signer) : null), [contract, signer]);
  const expected = isAdd ? preview?.shares : preview?.eth;
  let min = null;
  // dupa rezolvare sau anulare nu primesc eth, deci minEthOut e 0
  if (preview && !problem) min = isOpen ? minOut(expected, slippageBps) : 0n;
  const request = useMemo(() => {
    if (!writer || min === null) return null;
    return isAdd
      ? { fn: writer.addLiquidity, args: [min], overrides: { value: amount } }
      : { fn: writer.removeLiquidity, args: [amount, min], overrides: {} };
  }, [writer, isAdd, amount, min]);

  const hasFees = pool !== null && pool.fees > 0n;
  const claimRequest = useMemo(
    () => (writer && hasFees ? { fn: writer.claimFees, args: [], overrides: {} } : null),
    [writer, hasFees],
  );

  const switchMode = (next) => {
    setMode(next);
    // suma era in alta unitate
    setAmountText("");
  };

  const submit = (e) => {
    e.preventDefault();
    tx.run(() => request.fn(...request.args, { ...request.overrides, ...txOverrides }), {
      onSuccess: () => {
        // poate a scris deja alta suma cat astepta confirmarea
        setAmountText((text) => (text === amountText ? "" : text));
        refresh();
      },
    });
  };

  const claim = () => tx.run(() => claimRequest.fn(claimOverrides), { onSuccess: refresh });

  return (
    <>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      {!pool && !error && <p>Se incarca lichiditatea...</p>}
      {!account && <p>Conecteaza portofelul ca sa adaugi sau sa retragi lichiditate.</p>}
      {account && pool && (
        <dl className="trade-preview">
          <dt>Shares</dt>
          <dd>{formatShares(pool.shares)}</dd>
          <dt>Partea ta din pool</dt>
          <dd>{formatPercent((pool.shares * WAD) / pool.totalShares, 2)}</dd>
        </dl>
      )}

      {canAdd && (
        <div className="market-toolbar">
          <button type="button" className="market-chip" aria-pressed={isAdd} onClick={() => switchMode("add")}>
            Adauga
          </button>
          <button type="button" className="market-chip" aria-pressed={!isAdd} onClick={() => switchMode("remove")}>
            Retrage
          </button>
        </div>
      )}
      {status === "expired" && <p>Piata a expirat, lichiditatea se mai poate doar retrage.</p>}
      {!isOpen && (
        <p>
          Piata e {status === "resolved" ? "rezolvata" : "anulata"}, la retragere primesti doar actiuni, nu ETH. Le
          rascumperi apoi din Pozitia mea.
        </p>
      )}

      {account && pool && !isAdd && pool.shares === 0n && <p>Nu ai lichiditate in piata asta.</p>}
      {account && pool && (isAdd || pool.shares > 0n) && (
        <form className="trade-panel" onSubmit={submit}>
          <label className="trade-field">
            {isAdd ? "Suma (ETH)" : "Shares de retras"}
            <input
              inputMode="decimal"
              autoComplete="off"
              placeholder="0.0"
              value={amountText}
              onChange={(e) => setAmountText(e.target.value)}
            />
          </label>
          {!isAdd && (
            <p className="trade-balance">
              Ai {formatShares(pool.shares)}{" "}
              <button type="button" className="market-chip" onClick={() => setAmountText(formatUnits(pool.shares))}>
                Max
              </button>
            </p>
          )}
          {isOpen && (
            <label className="trade-field">
              Toleranta de pret (%)
              <input
                inputMode="decimal"
                autoComplete="off"
                value={slippageText}
                onChange={(e) => setSlippageText(e.target.value)}
              />
            </label>
          )}

          {problem && (
            <p className="error" role="alert">
              {problem}
            </p>
          )}
          {preview && !problem && (
            <dl className="trade-preview">
              {isAdd && (
                <>
                  <dt>Primesti shares</dt>
                  <dd>{formatShares(preview.shares)}</dd>
                  <dt>Minim acceptat</dt>
                  <dd>{formatShares(min)}</dd>
                </>
              )}
              {!isAdd && isOpen && (
                <>
                  <dt>Primesti</dt>
                  <dd>{formatEth(preview.eth)}</dd>
                  <dt>Minim acceptat</dt>
                  <dd>{formatEth(min)}</dd>
                </>
              )}
              {preview.yes > 0n && (
                <>
                  <dt>Actiuni DA primite</dt>
                  <dd>{formatShares(preview.yes)}</dd>
                </>
              )}
              {preview.no > 0n && (
                <>
                  <dt>Actiuni NU primite</dt>
                  <dd>{formatShares(preview.no)}</dd>
                </>
              )}
            </dl>
          )}
          {isAdd && <p>Daca probabilitatea se schimba mult, poti retrage mai putin decat ai pus.</p>}

          <GasInfo request={request} onReady={setTxOverrides} />
          <button type="submit" className="trade-submit" disabled={!txOverrides || tx.isBusy}>
            {isAdd ? "Adauga lichiditate" : "Retrage lichiditate"}
          </button>
        </form>
      )}
      {account && pool && (
        <div style={{ marginTop: 24 }}>
          <dl className="trade-preview">
            <dt>Comisioane de incasat</dt>
            <dd>{formatEth(pool.fees, 6)}</dd>
          </dl>
          {claimRequest && (
            <>
              <GasInfo request={claimRequest} onReady={setClaimOverrides} />
              <button type="button" disabled={!claimOverrides || tx.isBusy} onClick={claim}>
                Incaseaza comisioanele
              </button>
            </>
          )}
        </div>
      )}
      <TxStatus tx={tx} />
    </>
  );
}
