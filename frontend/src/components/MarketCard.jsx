import { assetLabel, marketStatus, marketTitle } from "../hooks/useMarkets.js";
import { formatDate, formatEth, formatPercent, formatStrike, formatTimeLeft, outcomePrice } from "../lib/format.js";
import "./market.css";

function statusText(market, status, now) {
  if (status === "active") return `Mai sunt ${formatTimeLeft(market.expiry, now)}`;
  if (status === "expired") return "Expirata, de rezolvat";
  if (status === "cancelled") return "Anulata";
  return `Rezolvata: ${market.winningOutcome === 0 ? "DA" : "NU"}`;
}

export default function MarketCard({ market, metadata, now, feedLabels, onSelect }) {
  const status = marketStatus(market, now);
  const yes = formatPercent(market.priceYes);
  const no = formatPercent(outcomePrice(market.priceYes, 1));

  return (
    <button type="button" className="market-card" onClick={() => onSelect?.(market.address)}>
      <span className="market-card-top">
        <span>{assetLabel(market, feedLabels)}</span>
        <span className={`market-status market-status-${status}`}>{statusText(market, status, now)}</span>
      </span>
      <strong className="market-card-title">{marketTitle(market, metadata, feedLabels)}</strong>

      <span className="market-odds">
        <span>DA {yes}</span>
        <span>NU {no}</span>
      </span>
      <span className="market-bar" aria-hidden="true">
        <span className="market-bar-yes" style={{ width: yes }} />
      </span>

      <span className="market-card-facts">
        <span>Prag: {formatStrike(market.strike)}</span>
        <span>Lichiditate: {formatEth(market.collateral)}</span>
        <span>Expira: {formatDate(market.expiry).local}</span>
      </span>
    </button>
  );
}
