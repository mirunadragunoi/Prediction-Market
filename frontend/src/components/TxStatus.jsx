import { explorerLink } from "../config/networks.js";
import { useWallet } from "../hooks/useWallet.js";

const TEXT = {
  estimating: "Se estimeaza gazul...",
  "awaiting-signature": "Confirma tranzactia in MetaMask.",
  pending: "Tranzactia e trimisa, se asteapta confirmarea...",
  confirmed: "Tranzactia e confirmata.",
};

function TxHash({ hash, chainId }) {
  const link = explorerLink(chainId, "tx", hash);
  // la fel ca adresele, dar cu mai multe cifre
  const short = `${hash.slice(0, 10)}…${hash.slice(-6)}`;
  if (!link) return <code title={hash}>{short}</code>;
  return (
    <a href={link} target="_blank" rel="noreferrer">
      {short} pe Etherscan
    </a>
  );
}

// tx = ce intoarce useTx()
export default function TxStatus({ tx }) {
  const { chainId } = useWallet();
  if (tx.status === "idle") return null;
  const isError = tx.status === "failed" || tx.status === "rejected";

  return (
    <div className="tx-status" role={isError ? "alert" : "status"}>
      {tx.isBusy && <span className="spinner" aria-hidden="true" />}
      <span className={isError ? "error" : undefined}>{isError ? tx.error : TEXT[tx.status]}</span>
      {tx.hash && <TxHash hash={tx.hash} chainId={chainId} />}
      {!tx.isBusy && (
        <button type="button" className="link" onClick={tx.reset}>
          Inchide
        </button>
      )}
    </div>
  );
}
