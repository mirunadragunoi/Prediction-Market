import { useEffect, useMemo, useState } from "react";
import { formatUnits } from "ethers";
import { LOCAL_CHAIN_ID } from "../config/networks.js";
import { marketStatus } from "../hooks/useMarkets.js";
import { useTx } from "../hooks/useTx.js";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { getFeed } from "../lib/contracts.js";
import { decodeError, parseRevert } from "../lib/errors.js";
import { formatDate, formatEth, formatShares, formatStrike } from "../lib/format.js";
import { findResolutionRound } from "../lib/oracle.js";
import TxStatus from "./TxStatus.jsx";

const SIDES = ["DA", "NU"];

// cat as primi daca vand tot acum, null daca nu se mai poate vinde
async function sellValue(contract, outcome, balance, at) {
  if (balance === 0n) return 0n;
  try {
    const [ethOut] = await contract.quoteSell(outcome, balance, at);
    return ethOut;
  } catch (err) {
    // dupa ce ies toti lp ii, quoteSell da NoLiquidity
    if (parseRevert(err)?.name === "NoLiquidity") return null;
    throw err;
  }
}

async function loadPosition({ market, contract, token, account }) {
  const at = { blockTag: await contract.runner.provider.getBlockNumber() };
  const yesId = market.marketId * 2n;
  const [yes, no, shares] = await Promise.all([
    token.balanceOf(account, yesId, at),
    token.balanceOf(account, yesId + 1n, at),
    contract.shares(account, at),
  ]);
  const balances = [yes, no];
  const values = await Promise.all(balances.map((balance, i) => sellValue(contract, i, balance, at)));
  return { balances, values, shares };
}

// market e obiect nou la fiecare refresh din useMarket, deci pozitia se reciteste odata cu piata
function usePosition({ market, contract, token, account }) {
  const key = account ? `${market.address}-${account}` : null;
  const [result, setResult] = useState({ key: null, position: null, error: null });

  useEffect(() => {
    if (!key) return;
    let active = true;
    loadPosition({ market, contract, token, account }).then(
      (position) => active && setResult({ key, position, error: null }),
      (err) => active && setResult({ key, position: null, error: decodeError(err) }),
    );
    return () => {
      active = false;
    };
  }, [key, market, contract, token, account]);

  // pozitia altui cont nu o arat niciodata
  return key !== null && result.key === key ? result : { position: null, error: null };
}

function Holdings({ position, market, status }) {
  const isActive = status === "active";
  const winner = market.winningOutcome;
  const payouts = {
    active: "Daca iese",
    expired: "Daca iese",
    resolved: "Primesti",
    cancelled: "Primesti",
  };
  const payout = (outcome, balance) => {
    if (status === "cancelled") return balance / 2n;
    return status === "resolved" && outcome !== winner ? 0n : balance;
  };

  return (
    <table>
      <thead>
        <tr>
          <th scope="col">Actiuni</th>
          <th scope="col">Ai</th>
          {isActive && <th scope="col">Daca vinzi acum</th>}
          <th scope="col">{payouts[status]}</th>
        </tr>
      </thead>
      <tbody>
        {SIDES.map((label, i) => (
          <tr key={label}>
            <th scope="row">{label}</th>
            <td>{formatShares(position.balances[i])}</td>
            {isActive && <td>{position.values[i] === null ? "fara lichiditate" : formatEth(position.values[i])}</td>}
            <td>{formatEth(payout(i, position.balances[i]))}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

function Redeem({ position, market, status, writer, tx, onSuccess }) {
  const [yes, no] = position.balances;
  const payout = status === "cancelled" ? (yes + no) / 2n : position.balances[market.winningOutcome];
  const hasTokens = yes + no > 0n;

  return (
    <>
      {status === "cancelled" && <p>Piata a fost anulata, fiecare actiune valoreaza 0.5 ETH.</p>}
      {position.shares > 0n && (
        <p>Ai si lichiditate in piata. Retrage-o intai, primesti actiuni pe care le rascumperi tot de aici.</p>
      )}
      {!hasTokens && <p>Nu ai actiuni de rascumparat.</p>}
      {hasTokens && payout === 0n && <p>Actiunile tale nu au castigat, deci nu ai nimic de primit.</p>}
      {payout > 0n && (
        <button
          type="button"
          className="primary"
          disabled={tx.isBusy}
          onClick={() => tx.send(writer.redeem, [], { onSuccess })}
        >
          Rascumpara {formatEth(payout)}
        </button>
      )}
    </>
  );
}

// limitele de timp din contract + round ul cu care se poate rezolva piata
function useResolution({ market, contract, provider }) {
  const [attempt, setAttempt] = useState(0);
  const [result, setResult] = useState({ status: "loading" });

  useEffect(() => {
    let active = true;
    const load = async () => {
      const [maxDelay, window] = await Promise.all([contract.MAX_ORACLE_DELAY(), contract.RESOLVE_WINDOW()]);
      const round = await findResolutionRound(getFeed(market.feed, provider), market.expiry, maxDelay);
      return { ...round, cancelAt: market.expiry + window };
    };
    load().then(
      (found) => active && setResult(found),
      (err) => active && setResult({ status: "error", error: decodeError(err) }),
    );
    return () => {
      active = false;
    };
  }, [market, contract, provider, attempt]);

  return { ...result, retry: () => setAttempt((n) => n + 1) };
}

function Resolve({ market, contract, now, writer, tx, onSuccess }) {
  const { provider, chainId } = useWallet();
  const resolution = useResolution({ market, contract, provider });
  const { status, cancelAt } = resolution;
  const canCancel = cancelAt !== undefined && BigInt(now) >= cancelAt;

  return (
    <>
      {status === "loading" && <p>Se cauta pretul de la expirare...</p>}
      {status === "error" && (
        <p className="error" role="alert">
          {resolution.error}
        </p>
      )}
      {status === "waiting" && (
        <p>
          Se asteapta primul pret Chainlink dupa expirare.
          {chainId === LOCAL_CHAIN_ID && " Pe Anvil il publici din pagina Demo."}
        </p>
      )}
      {status === "unavailable" && <p>Nu exista un pret Chainlink valid pentru expirare, piata se poate doar anula.</p>}
      {status === "ready" && (
        <p>
          Pretul care decide: {formatStrike(resolution.price)}, publicat la {formatDate(resolution.updatedAt).local}.
          Castiga {resolution.price >= market.strike ? "DA" : "NU"}.
        </p>
      )}
      {cancelAt !== undefined && !canCancel && status !== "ready" && (
        <p>Daca nu se rezolva, piata se poate anula din {formatDate(cancelAt).local}.</p>
      )}

      <div className="actions">
        {status === "ready" && (
          <button
            type="button"
            className="primary"
            disabled={!writer || tx.isBusy}
            onClick={() => tx.send(writer.resolve, [resolution.roundId], { onSuccess })}
          >
            Rezolva piata
          </button>
        )}
        {canCancel && (
          <button
            type="button"
            disabled={!writer || tx.isBusy}
            onClick={() => tx.send(writer.cancel, [], { onSuccess })}
          >
            Anuleaza piata
          </button>
        )}
        {status !== "loading" && status !== "ready" && (
          <button type="button" onClick={resolution.retry}>
            Verifica din nou
          </button>
        )}
      </div>
    </>
  );
}

function SplitMerge({ position, canSplit, writer, tx, onSuccess }) {
  const { balance } = useWallet();
  const [splitText, setSplitText] = useState("");
  const [mergeText, setMergeText] = useState("");
  const [yes, no] = position.balances;
  const pairs = yes < no ? yes : no;
  const splitAmount = parseAmount(splitText);
  const mergeAmount = parseAmount(mergeText);
  // balance e null cat nu il stiu, atunci las estimarea de gaz sa decida
  const tooMuchEth = balance !== null && splitAmount !== null && splitAmount > balance;

  const done = (clear) => () => {
    clear("");
    onSuccess();
  };

  return (
    <details>
      <summary>Avansat: imparte sau uneste</summary>
      {canSplit && (
        <form
          onSubmit={(e) => {
            e.preventDefault();
            tx.send(writer.split, [], { overrides: { value: splitAmount }, onSuccess: done(setSplitText) });
          }}
        >
          <label>
            ETH de impartit in DA + NU
            <input
              inputMode="decimal"
              autoComplete="off"
              placeholder="0.0"
              value={splitText}
              onChange={(e) => setSplitText(e.target.value)}
            />
          </label>
          <button type="submit" disabled={splitAmount === null || tooMuchEth || tx.isBusy}>
            Imparte
          </button>
          {tooMuchEth && (
            <p className="error" role="alert">
              Nu ai destui ETH.
            </p>
          )}
        </form>
      )}
      <form
        onSubmit={(e) => {
          e.preventDefault();
          tx.send(writer.merge, [mergeAmount], { onSuccess: done(setMergeText) });
        }}
      >
        <label>
          Perechi DA + NU de unit in ETH
          <input
            inputMode="decimal"
            autoComplete="off"
            placeholder="0.0"
            value={mergeText}
            onChange={(e) => setMergeText(e.target.value)}
          />
        </label>
        <button type="submit" disabled={mergeAmount === null || mergeAmount > pairs || tx.isBusy}>
          Uneste
        </button>
      </form>
      <p>
        Ai {formatShares(pairs)} perechi.{" "}
        <button type="button" className="link" disabled={pairs === 0n} onClick={() => setMergeText(formatUnits(pairs))}>
          Foloseste tot
        </button>
      </p>
    </details>
  );
}

// props urile vin din MarketPage, signer ul din useWallet
export default function PositionPanel({ market, contract, token, account, now, refresh }) {
  const { signer } = useWallet();
  const tx = useTx();
  const { position, error } = usePosition({ market, contract, token, account });
  // contract citeste prin provider, pt tx am nevoie de unul legat la signer
  const writer = useMemo(() => (signer ? contract.connect(signer) : null), [contract, signer]);

  const status = marketStatus(market, now);
  const isOpen = status === "active" || status === "expired";
  const shared = { market, status, writer, tx, onSuccess: refresh };

  return (
    <div className="position-panel">
      {!account && <p>Conecteaza portofelul ca sa vezi pozitia ta.</p>}
      {account && !position && !error && <p>Se incarca pozitia...</p>}
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}
      {position && <Holdings position={position} market={market} status={status} />}
      {position && isOpen && position.shares > 0n && (
        <p>Shares de lichiditate: {formatShares(position.shares)}</p>
      )}

      {status === "expired" && <Resolve {...shared} contract={contract} now={now} />}
      {position && !isOpen && <Redeem {...shared} position={position} />}
      {position && writer && isOpen && <SplitMerge {...shared} position={position} canSplit={status === "active"} />}

      <TxStatus tx={tx} />
    </div>
  );
}
