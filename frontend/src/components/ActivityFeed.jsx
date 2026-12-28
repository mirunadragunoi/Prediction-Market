import { formatEth, formatPercent, formatShares, formatTimeAgo, shortAddress } from "../lib/format.js";
import "./market.css";

const side = (outcome) => (outcome === 0 ? "DA" : "NU");

function describe(entry) {
  switch (entry.type) {
    case "buy":
      return `a cumparat ${formatShares(entry.tokens)} ${side(entry.outcome)} pt ${formatEth(entry.eth)}`;
    case "sell":
      return `a vandut ${formatShares(entry.tokens)} ${side(entry.outcome)} pt ${formatEth(entry.eth)}`;
    case "add":
      return `a adaugat ${formatEth(entry.eth)} lichiditate`;
    default: {
      // retragerea poate da si actiuni, nu doar eth
      const parts = [formatEth(entry.eth)];
      if (entry.yesOut > 0n) parts.push(`${formatShares(entry.yesOut)} DA`);
      if (entry.noOut > 0n) parts.push(`${formatShares(entry.noOut)} NU`);
      return `a retras lichiditate: ${parts.join(" + ")}`;
    }
  }
}

// activity si now vin din useMarket
export default function ActivityFeed({ activity, now, account, limit = 50 }) {
  if (activity.length === 0) return <p>Nicio tranzactie inca.</p>;
  const mine = account?.toLowerCase();

  return (
    <ul className="activity-feed">
      {activity
        .slice(-limit)
        .reverse()
        .map((entry) => {
          const isMine = entry.user.toLowerCase() === mine;
          return (
            <li key={entry.key} className={isMine ? "activity-mine" : undefined}>
              <span>
                {isMine ? "Tu:" : shortAddress(entry.user)} {describe(entry)}
              </span>
              <span>
                {entry.priceYes !== undefined && `DA ${formatPercent(entry.priceYes)} · `}
                {formatTimeAgo(entry.timestamp, now)}
              </span>
            </li>
          );
        })}
    </ul>
  );
}
