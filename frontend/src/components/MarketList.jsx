import { useState } from "react";
import { marketStatus, useMarkets } from "../hooks/useMarkets.js";
import MarketCard from "./MarketCard.jsx";
import "./market.css";

const FILTERS = [
  { id: "active", label: "Active", statuses: ["active"] },
  { id: "expired", label: "Expirate", statuses: ["expired"] },
  { id: "resolved", label: "Rezolvate", statuses: ["resolved", "cancelled"] },
];

// factory, token si getMarket vin din lib/contracts.js, provider din useWallet
export default function MarketList({ factory, token, provider, getMarket, feedLabels, onSelect }) {
  const { markets, metadata, now, ready, loading, error, refresh } = useMarkets({
    factory,
    token,
    provider,
    getMarket,
  });
  const [filterId, setFilterId] = useState("active");

  const inFilter = (filter) => markets.filter((m) => filter.statuses.includes(marketStatus(m, now)));
  // cele mai noi primele
  const visible = inFilter(FILTERS.find((f) => f.id === filterId)).reverse();

  return (
    <section className="market-list">
      <div className="market-toolbar">
        {FILTERS.map((filter) => (
          <button
            key={filter.id}
            type="button"
            className="market-chip"
            aria-pressed={filter.id === filterId}
            onClick={() => setFilterId(filter.id)}
          >
            {filter.label} ({inFilter(filter).length})
          </button>
        ))}
        <button type="button" className="market-chip" onClick={refresh} disabled={!ready || loading}>
          {loading ? "Se incarca..." : "Reincarca"}
        </button>
      </div>

      {!ready && <p>Conecteaza-te la o retea suportata ca sa vezi pietele.</p>}
      {error && (
        <p className="market-error" role="alert">
          Nu am putut citi pietele. Verifica reteaua si apasa Reincarca.
        </p>
      )}
      {ready && !loading && !error && visible.length === 0 && <p>Nu e nicio piata aici.</p>}

      <div className="market-grid">
        {visible.map((market) => (
          <MarketCard
            key={market.address}
            market={market}
            metadata={metadata[market.cid]}
            now={now}
            feedLabels={feedLabels}
            onSelect={onSelect}
          />
        ))}
      </div>
    </section>
  );
}
