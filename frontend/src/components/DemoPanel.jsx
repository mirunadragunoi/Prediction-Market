import { useCallback, useEffect, useMemo, useState } from "react";
import { ethers } from "ethers";
import { LOCAL_CHAIN_ID, NETWORKS } from "../config/networks.js";
import { useTx } from "../hooks/useTx.js";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { getFeed } from "../lib/contracts.js";
import { decodeError } from "../lib/errors.js";
import { formatDate, formatStrike } from "../lib/format.js";
import TxStatus from "./TxStatus.jsx";

// feed urile chainlink in usd au 8 zecimale, si mock ul la fel
const FEED_DECIMALS = 8;
const HOUR = 3600;
const JUMPS = [
  { label: "+1 ora", seconds: HOUR },
  { label: "+1 zi", seconds: 24 * HOUR },
  { label: "+3 zile", seconds: 3 * 24 * HOUR },
  { label: "+7 zile", seconds: 7 * 24 * HOUR },
];

// metamask nu trimite metode evm_*, deci vorbesc direct cu anvil
const anvil = new ethers.JsonRpcProvider(NETWORKS[LOCAL_CHAIN_ID].rpcUrl, LOCAL_CHAIN_ID, { staticNetwork: true });

// doar pe anvil: pretul din MockPriceFeed si salt in timp
// feeds vine din getContracts
export default function DemoPanel({ feeds }) {
  const { signer } = useWallet();
  const tx = useTx();
  const [address, setAddress] = useState(feeds[0].address);
  const [data, setData] = useState(null);
  const [priceText, setPriceText] = useState("");
  const [jumping, setJumping] = useState(false);
  const [error, setError] = useState(null);
  const price = parseAmount(priceText, FEED_DECIMALS);

  const reader = useMemo(() => getFeed(address, anvil), [address]);

  const load = useCallback(async () => {
    const [[roundId, answer, , updatedAt], block] = await Promise.all([
      reader.latestRoundData(),
      anvil.getBlock("latest"),
    ]);
    return { address, roundId, answer, updatedAt, timestamp: block.timestamp };
  }, [reader, address]);

  const refresh = useCallback(
    () =>
      load().then(
        (loaded) => {
          setData(loaded);
          setError(null);
        },
        (err) => setError(decodeError(err)),
      ),
    [load],
  );

  useEffect(() => {
    refresh();
  }, [refresh]);

  const jump = async (seconds) => {
    setJumping(true);
    try {
      await anvil.send("evm_increaseTime", [seconds]);
      await anvil.send("evm_mine", []);
      await refresh();
    } catch (err) {
      setError(decodeError(err));
    } finally {
      setJumping(false);
    }
  };

  const publish = (e) => {
    e.preventDefault();
    tx.send(getFeed(address, signer).updateAnswer, [price], {
      onSuccess: () => {
        setPriceText("");
        refresh();
      },
    });
  };

  // datele altui feed raman ascunse pana vin cele noi
  const current = data?.address === address ? data : null;

  return (
    <section className="page">
      <h1>Demo</h1>
      <p>
        Merge doar pe Anvil. Ca sa rezolvi o piata: sari in timp peste expirare, publica un pret nou, apoi deschide
        piata si apasa Rezolva.
      </p>
      {error && (
        <p className="error" role="alert">
          {error}
        </p>
      )}

      <h2>Pretul din oracol</h2>
      {feeds.length > 1 && (
        <label>
          Feed
          <select value={address} onChange={(e) => setAddress(e.target.value)}>
            {feeds.map((feed) => (
              <option key={feed.address} value={feed.address}>
                {feed.label}
              </option>
            ))}
          </select>
        </label>
      )}
      {current && (
        <p>
          {feeds.find((feed) => feed.address === address).label}: <strong>{formatStrike(current.answer)}</strong>, round{" "}
          {current.roundId.toString()}, publicat la {formatDate(current.updatedAt).local}
        </p>
      )}
      <form onSubmit={publish}>
        <label>
          Pret nou in dolari
          <input
            inputMode="decimal"
            autoComplete="off"
            placeholder="4000"
            value={priceText}
            onChange={(e) => setPriceText(e.target.value)}
          />
        </label>
        <button type="submit" className="primary" disabled={!signer || price === null || tx.isBusy}>
          Publica pretul
        </button>
      </form>
      {!signer && <p>Conecteaza portofelul ca sa publici un pret.</p>}
      <TxStatus tx={tx} />

      <h2>Timpul din lant</h2>
      {current && (
        <p>
          Ultimul bloc: <strong>{formatDate(current.timestamp).local}</strong> ({formatDate(current.timestamp).utc})
        </p>
      )}
      <div className="actions">
        {JUMPS.map(({ label, seconds }) => (
          <button key={label} type="button" disabled={jumping} onClick={() => jump(seconds)}>
            {label}
          </button>
        ))}
      </div>
    </section>
  );
}
