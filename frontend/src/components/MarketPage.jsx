import { useMarket } from "../hooks/useMarket.js";
import { assetLabel, marketStatus, marketTitle } from "../hooks/useMarkets.js";
import { formatDate, formatEth, formatPercent, formatStrike, formatTimeLeft, outcomePrice } from "../lib/format.js";
import ActivityFeed from "./ActivityFeed.jsx";
import LiquidityPanel from "./LiquidityPanel.jsx";
import PositionPanel from "./PositionPanel.jsx";
import PriceChart from "./PriceChart.jsx";
import TradePanel from "./TradePanel.jsx";
import "./market.css";

const STATUS_TEXT = {
  active: "Deschisa",
  expired: "Expirata, de rezolvat",
  resolved: "Rezolvata",
  cancelled: "Anulata",
};

function Panel({ title, children }) {
  return (
    <section className="market-panel">
      <h2>{title}</h2>
      {children}
    </section>
  );
}

function MarketHeader({ market, metadata, now, feedLabels }) {
  const status = marketStatus(market, now);
  const expiry = formatDate(market.expiry);
  const yes = formatPercent(market.priceYes);
  const winner = market.winningOutcome === 0 ? "DA" : "NU";

  return (
    <header>
      <h1>{marketTitle(market, metadata, feedLabels)}</h1>
      {typeof metadata?.description === "string" && <p>{metadata.description}</p>}
      <div className="market-page-odds">
        <span className="market-yes">DA {yes}</span>
        <span className="market-no">NU {formatPercent(outcomePrice(market.priceYes, 1))}</span>
      </div>
      <span className="market-bar" aria-hidden="true">
        <span className="market-bar-yes" style={{ width: yes }} />
      </span>
      <dl className="market-facts">
        <div>
          <dt>Stare</dt>
          <dd>
            {STATUS_TEXT[status]}
            {status === "resolved" && `: ${winner}`}
          </dd>
        </div>
        <div>
          <dt>Castiga DA daca</dt>
          <dd>
            {assetLabel(market, feedLabels)} ≥ {formatStrike(market.strike)}
          </dd>
        </div>
        <div>
          <dt>Expira</dt>
          <dd>
            {expiry.local} ({expiry.utc})
            {status === "active" && `, mai sunt ${formatTimeLeft(market.expiry, now)}`}
          </dd>
        </div>
        <div>
          <dt>Lichiditate</dt>
          <dd>{formatEth(market.collateral)}</dd>
        </div>
      </dl>
    </header>
  );
}

// factory, token si getMarket vin din lib/contracts.js, provider si account din useWallet
// panourile lui P2 si P3 primesc { market, contract, token, account, now, refresh }
export default function MarketPage({
  address,
  factory,
  token,
  provider,
  getMarket,
  deployBlock,
  feedLabels,
  account,
  onBack,
}) {
  const { market, contract, metadata, activity, pricePoints, now, error, historyError, refresh } = useMarket({
    address,
    factory,
    token,
    provider,
    getMarket,
    deployBlock,
  });

  return (
    <article className="market-page">
      {onBack && (
        <button type="button" className="market-chip" onClick={onBack}>
          Inapoi la piete
        </button>
      )}
      {error && (
        <p className="market-error" role="alert">
          Nu am putut citi piata.{" "}
          <button type="button" className="market-chip" onClick={refresh}>
            Reincearca
          </button>
        </p>
      )}
      {!market && !error && <p>Se incarca piata...</p>}
      {market && (
        <>
          <MarketHeader market={market} metadata={metadata} now={now} feedLabels={feedLabels} />
          <div className="market-columns">
            <div>
              <Panel title="Probabilitatea DA in timp">
                <PriceChart points={pricePoints} now={now} expiry={market.expiry} />
              </Panel>
              <Panel title="Activitate">
                {historyError && (
                  <p className="market-error" role="alert">
                    Istoricul poate fi incomplet, reteaua nu a raspuns.
                  </p>
                )}
                <ActivityFeed activity={activity} now={now} account={account} />
              </Panel>
            </div>
            <div>
              <Panel title="Tranzactioneaza">
                <TradePanel
                  market={market}
                  contract={contract}
                  token={token}
                  account={account}
                  now={now}
                  refresh={refresh}
                />
              </Panel>
              <Panel title="Pozitia mea">
                <PositionPanel
                  market={market}
                  contract={contract}
                  token={token}
                  account={account}
                  now={now}
                  refresh={refresh}
                />
              </Panel>
              <Panel title="Lichiditate">
                <LiquidityPanel
                  market={market}
                  contract={contract}
                  token={token}
                  account={account}
                  now={now}
                  refresh={refresh}
                />
              </Panel>
            </div>
          </div>
        </>
      )}
    </article>
  );
}
