import { useEffect, useState } from "react";
import { DEFAULT_CHAIN_ID, NETWORKS } from "../config/networks.js";
import { useWallet } from "../hooks/useWallet.js";
import { formatEth, shortAddress } from "../lib/format.js";

function CopyAddress({ account }) {
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    if (!copied) return;
    const timer = setTimeout(() => setCopied(false), 1500);
    return () => clearTimeout(timer);
  }, [copied]);

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(account);
      setCopied(true);
    } catch {
      // browserul nu da voie la clipboard, adresa se vede oricum in title
    }
  };
  return (
    <button type="button" title={`${account} (click pentru copiere)`} onClick={copy}>
      {copied ? "Copiat" : shortAddress(account)}
    </button>
  );
}

function NetworkSelect({ chainId, isSupported, switchNetwork }) {
  return (
    <select
      aria-label="Reteaua"
      value={isSupported ? chainId : ""}
      onChange={(e) => switchNetwork(Number(e.target.value))}
    >
      {!isSupported && <option value="">Retea nesuportata</option>}
      {Object.entries(NETWORKS).map(([id, { name }]) => (
        <option key={id} value={id}>
          {name}
        </option>
      ))}
    </select>
  );
}

// pages = [{ id, label }], current = pagina deschisa
export default function Header({ pages, current, onNavigate }) {
  const { account, balance, chainId, isSupported, hasWallet, connecting, error, connect, switchNetwork } = useWallet();

  return (
    <>
      <header className="app-header">
        <strong>Prediction Market</strong>
        <nav aria-label="Pagini">
          {pages.map(({ id, label }) => (
            <button
              key={id}
              type="button"
              className="link"
              aria-current={id === current ? "page" : undefined}
              onClick={() => onNavigate(id)}
            >
              {label}
            </button>
          ))}
        </nav>
        {hasWallet && (
          <div className="app-wallet">
            {chainId !== null && (
              <NetworkSelect chainId={chainId} isSupported={isSupported} switchNetwork={switchNetwork} />
            )}
            {account ? (
              <>
                {balance !== null && <span>{formatEth(balance)}</span>}
                <CopyAddress account={account} />
              </>
            ) : (
              <button type="button" className="primary" onClick={connect} disabled={connecting}>
                {connecting ? "Se conecteaza..." : "Conecteaza portofelul"}
              </button>
            )}
          </div>
        )}
      </header>

      {!hasWallet && (
        <p className="banner">
          Ai nevoie de MetaMask ca sa folosesti aplicatia.{" "}
          <a href="https://metamask.io/download/" target="_blank" rel="noreferrer">
            Instaleaza MetaMask
          </a>{" "}
          si reincarca pagina.
        </p>
      )}
      {chainId !== null && !isSupported && (
        <p className="banner">
          Reteaua din MetaMask nu e suportata.{" "}
          <button type="button" onClick={() => switchNetwork()}>
            Treci pe {NETWORKS[DEFAULT_CHAIN_ID].name}
          </button>
        </p>
      )}
      {error && (
        <p className="banner error" role="alert">
          {error}
        </p>
      )}
    </>
  );
}
