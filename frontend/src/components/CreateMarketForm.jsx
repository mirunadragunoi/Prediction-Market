import { useEffect, useMemo, useRef, useState } from "react";
import { useTx } from "../hooks/useTx.js";
import { useWallet } from "../hooks/useWallet.js";
import { parseAmount } from "../lib/amount.js";
import { getFeed } from "../lib/contracts.js";
import { decodeError } from "../lib/errors.js";
import { formatDate, formatEth, formatStrike } from "../lib/format.js";
import { uploadJson } from "../lib/ipfs.js";
import GasInfo from "./GasInfo.jsx";
import TxStatus from "./TxStatus.jsx";
import "./market.css";

const HAS_PINATA = Boolean(import.meta.env.VITE_PINATA_JWT);
// la fel de lung ca un cid v1, ca sa estimez gazul inainte sa urc ceva pe ipfs
const PLACEHOLDER_CID = "b".repeat(59);
const CID_PATTERN = /^(Qm[1-9A-HJ-NP-Za-km-z]{44}|b[a-z2-7]{58,})$/;
const REFRESH_MS = 15_000;
// trec cateva minute pana semnez si intra tx, iar contractul verifica ora de atunci
const EXPIRY_MARGIN = 300;

// ora din lant, nu cea din calculator: dupa un salt in timp pe anvil difera cu zile
// blocul pending are ora la care ar intra tx, dar nu toate rpc urile il dau
async function readChainTime(provider) {
  const pending = await provider.getBlock("pending").catch(() => null);
  return (pending ?? (await provider.getBlock("latest"))).timestamp;
}

async function loadLimits(factory) {
  const [minLiquidity, minDuration, maxDuration] = await Promise.all([
    factory.MIN_LIQUIDITY(),
    factory.MIN_DURATION(),
    factory.MAX_DURATION(),
  ]);
  return { minLiquidity, minDuration: Number(minDuration), maxDuration: Number(maxDuration) };
}

function expiryProblem(expiry, chainTime, { minDuration, maxDuration }) {
  const now = `Acum in lant e ${formatDate(chainTime).utc}.`;
  if (expiry < chainTime + minDuration + EXPIRY_MARGIN)
    return `Expirarea e prea devreme, alege cel putin 65 de minute de acum. ${now}`;
  if (expiry > chainTime + maxDuration) return `Expirarea poate fi la cel mult 365 de zile. ${now}`;
  return null;
}

// contracts vine din getContracts, onCreated(adresa) deschide piata noua
export default function CreateMarketForm({ contracts, onCreated }) {
  const { provider, signer, account, balance } = useWallet();
  const { factory, feeds } = contracts;
  const tx = useTx();
  const [feedAddress, setFeedAddress] = useState(feeds[0].address);
  const [feedData, setFeedData] = useState(null);
  const [limits, setLimits] = useState(null);
  const [chainTime, setChainTime] = useState(null);
  const [loadError, setLoadError] = useState(null);
  const [strikeText, setStrikeText] = useState("");
  const [expiryText, setExpiryText] = useState("");
  const [liquidityText, setLiquidityText] = useState("");
  const [source, setSource] = useState(HAS_PINATA ? "upload" : "none");
  const [name, setName] = useState("");
  const [description, setDescription] = useState("");
  const [cidText, setCidText] = useState("");
  const [uploading, setUploading] = useState(false);
  const [submitError, setSubmitError] = useState(null);
  const [txOverrides, setTxOverrides] = useState(null);
  // ultimul json urcat si cid ul lui, ca sa nu il urc din nou dupa o tx respinsa
  const uploaded = useRef({ key: null, cid: null });
  const mounted = useRef(false);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const load = async () => {
      try {
        const feed = getFeed(feedAddress, provider);
        const [found, time, decimals, [, price]] = await Promise.all([
          loadLimits(factory),
          readChainTime(provider),
          feed.decimals(),
          feed.latestRoundData(),
        ]);
        if (!active) return;
        setLimits(found);
        setChainTime(time);
        setFeedData({ address: feedAddress, decimals: Number(decimals), price });
        setLoadError(null);
      } catch (err) {
        if (active) setLoadError(decodeError(err));
      }
    };
    load();
    const timer = setInterval(load, REFRESH_MS);
    return () => {
      active = false;
      clearInterval(timer);
    };
  }, [factory, provider, feedAddress]);

  const feed = feedData?.address === feedAddress ? feedData : null;
  const strike = feed && parseAmount(strikeText, feed.decimals);
  // campul nu are fus orar, il citesc ca utc
  const expiry = expiryText ? Date.parse(`${expiryText}Z`) / 1000 : null;
  const liquidity = parseAmount(liquidityText);
  const cid = cidText.trim().replace(/^ipfs:\/\//, "");

  let problem = null;
  if (feed && strikeText.trim() && strike === null)
    problem = "Pragul trebuie sa fie un pret mai mare ca zero, de ex. 4000.";
  else if (expiry !== null && limits && expiryProblem(expiry, chainTime, limits))
    problem = expiryProblem(expiry, chainTime, limits);
  else if (liquidityText.trim() && liquidity === null) problem = "Lichiditatea nu e o suma valida, de ex. 0.5";
  else if (limits && liquidity !== null && liquidity < limits.minLiquidity)
    problem = `Lichiditatea trebuie sa fie de cel putin ${formatEth(limits.minLiquidity, 2)}.`;
  else if (balance !== null && liquidity !== null && liquidity > balance) problem = "Nu ai destui ETH.";
  else if (source === "cid" && cid && !CID_PATTERN.test(cid)) problem = "CID-ul nu e valid, incepe cu Qm sau cu b.";

  const isComplete =
    limits !== null &&
    strike !== null &&
    expiry !== null &&
    liquidity !== null &&
    (source !== "upload" || name.trim() !== "") &&
    (source !== "cid" || cid !== "");
  const cidForGas = { none: "", cid, upload: PLACEHOLDER_CID }[source];

  // factory citeste prin provider, pt tx am nevoie de unul legat la signer
  const writer = useMemo(() => (signer ? factory.connect(signer) : null), [factory, signer]);
  const ready = isComplete && !problem;
  const request = useMemo(() => {
    if (!writer || !ready) return null;
    return {
      fn: writer.createMarket,
      args: [feedAddress, strike, expiry, cidForGas],
      overrides: { value: liquidity },
    };
  }, [writer, ready, feedAddress, strike, expiry, cidForGas, liquidity]);

  const upload = async () => {
    const metadata = {
      name: name.trim(),
      ...(description.trim() && { description: description.trim() }),
      properties: {
        asset: feeds.find(({ address }) => address === feedAddress).label,
        strike: strikeText.trim().replace(",", "."),
        expiry,
      },
    };
    const key = JSON.stringify(metadata);
    if (uploaded.current.key !== key) uploaded.current = { key, cid: await uploadJson(metadata) };
    return uploaded.current.cid;
  };

  const submit = async (e) => {
    e.preventDefault();
    setSubmitError(null);
    setUploading(true);
    let finalCid = cidForGas;
    try {
      // verific din nou ora chiar acum, ca sa nu urc degeaba pe ipfs
      const time = await readChainTime(provider);
      setChainTime(time);
      if (expiryProblem(expiry, time, limits)) return;
      if (source === "upload") finalCid = await upload();
    } catch (err) {
      setSubmitError(decodeError(err));
      return;
    } finally {
      setUploading(false);
    }
    // a plecat de pe pagina cat se urca, deci nu ii mai deschid metamask
    if (!mounted.current) return;

    const [feedArg, strikeArg, expiryArg] = request.args;
    tx.run(() => request.fn(feedArg, strikeArg, expiryArg, finalCid, { ...request.overrides, ...txOverrides }), {
      onSuccess: async (receipt) => {
        const created = receipt.logs
          .map((log) => factory.interface.parseLog(log))
          .find((log) => log?.name === "MarketCreated");
        // ethers tine putin in cache ultimul bloc, iar in cel vechi piata inca nu exista si panourile ar da eroare
        while (mounted.current && (await provider.getBlockNumber().catch(() => 0)) < receipt.blockNumber) {
          await new Promise((resolve) => setTimeout(resolve, 250));
        }
        if (mounted.current) onCreated(created.args.market);
      },
    });
  };

  return (
    <form className="trade-panel" style={{ maxWidth: 480 }} onSubmit={submit}>
      {loadError && (
        <p className="error" role="alert">
          {loadError}
        </p>
      )}
      <label className="trade-field">
        Activ
        <select value={feedAddress} onChange={(e) => setFeedAddress(e.target.value)}>
          {feeds.map(({ address, label }) => (
            <option key={address} value={address}>
              {label}
            </option>
          ))}
        </select>
      </label>
      <label className="trade-field">
        Prag pentru DA, cel putin ($)
        <input
          inputMode="decimal"
          autoComplete="off"
          placeholder="4000"
          value={strikeText}
          onChange={(e) => setStrikeText(e.target.value)}
        />
      </label>
      {feed && <p>Pretul acum: {formatStrike(feed.price, feed.decimals)}</p>}
      <label className="trade-field">
        Expira la (UTC)
        <input type="datetime-local" value={expiryText} onChange={(e) => setExpiryText(e.target.value)} />
      </label>
      {expiry !== null && <p>Ora ta: {formatDate(expiry).local}</p>}
      <label className="trade-field">
        Lichiditate initiala (ETH)
        <input
          inputMode="decimal"
          autoComplete="off"
          placeholder="0.0"
          value={liquidityText}
          onChange={(e) => setLiquidityText(e.target.value)}
        />
      </label>

      <label className="trade-field">
        Descriere pe IPFS
        <select value={source} onChange={(e) => setSource(e.target.value)}>
          <option value="none">Fara descriere</option>
          {HAS_PINATA && <option value="upload">Scriu una noua</option>}
          <option value="cid">Am deja un CID</option>
        </select>
      </label>
      {source === "upload" && (
        <>
          <label className="trade-field">
            Titlu
            <input value={name} onChange={(e) => setName(e.target.value)} />
          </label>
          <label className="trade-field">
            Descriere (optional)
            <textarea rows={3} value={description} onChange={(e) => setDescription(e.target.value)} />
          </label>
        </>
      )}
      {source === "cid" && (
        <label className="trade-field">
          CID
          <input autoComplete="off" value={cidText} onChange={(e) => setCidText(e.target.value)} />
        </label>
      )}

      {problem && (
        <p className="error" role="alert">
          {problem}
        </p>
      )}
      <p>Piata porneste de la 50% si nu se mai poate modifica dupa creare.</p>
      <GasInfo request={request} onReady={setTxOverrides} />
      {submitError && (
        <p className="error" role="alert">
          {submitError}
        </p>
      )}
      <button type="submit" className="trade-submit" disabled={!txOverrides || uploading || tx.isBusy}>
        {uploading ? "Se pregateste..." : "Creeaza piata"}
      </button>
      {!account && <p>Conecteaza portofelul ca sa creezi o piata.</p>}
      <TxStatus tx={tx} />
    </form>
  );
}
