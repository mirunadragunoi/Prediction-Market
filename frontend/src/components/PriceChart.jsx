import { useState } from "react";
import { formatDate, formatPercent } from "../lib/format.js";
import "./market.css";

const TICKS = [100, 50, 0];
const KEY_STEPS = { ArrowLeft: -1, ArrowRight: 1 };

// 1e18 = 100%, in svg y creste in jos
const toY = (priceYes) => 100 - Number((priceYes * 10_000n) / 10n ** 18n) / 100;

// points = pricePoints din useMarket, now si expiry in secunde
export default function PriceChart({ points, now, expiry }) {
  const [selected, setSelected] = useState(null);
  if (points.length === 0) return <p>Inca nu am istoricul pretului.</p>;

  const lastIndex = points.length - 1;
  const last = points[lastIndex];
  const start = points[0].timestamp;
  // dupa expiry pretul nu se mai misca, deci graficul se opreste acolo
  const end = Math.max(last.timestamp, Math.min(now, Number(expiry)));
  const toX = (timestamp) => ((timestamp - start) / Math.max(1, end - start)) * 100;

  // linie in trepte, pretul sta pe loc intre doua tranzactii
  const path =
    `M0 ${toY(points[0].priceYes)}` +
    points.slice(1).map((p) => `H${toX(p.timestamp)}V${toY(p.priceYes)}`).join("") +
    "H100";

  const selectNearest = (event) => {
    const box = event.currentTarget.getBoundingClientRect();
    const x = ((event.clientX - box.left) / box.width) * 100;
    const distance = (i) => Math.abs(toX(points[i].timestamp) - x);
    let nearest = 0;
    // la distanta egala il iau pe ultimul, adica pretul de dupa toate tx din bloc
    for (let i = 1; i <= lastIndex; i++) if (distance(i) <= distance(nearest)) nearest = i;
    setSelected(nearest);
  };

  const onKeyDown = (event) => {
    const step = KEY_STEPS[event.key];
    if (!step) return;
    event.preventDefault();
    setSelected((old) => Math.min(lastIndex, Math.max(0, (old ?? lastIndex) + step)));
  };

  const active = selected === null ? null : points[Math.min(selected, lastIndex)];
  const activeX = active && toX(active.timestamp);

  return (
    <div className="price-chart">
      <div className="price-chart-axis" aria-hidden="true">
        {TICKS.map((tick) => (
          <span key={tick} style={{ top: `${100 - tick}%` }}>
            {tick}%
          </span>
        ))}
      </div>
      <div
        className="price-chart-plot"
        role="img"
        tabIndex={0}
        aria-label={`Probabilitatea DA in timp: de la ${formatPercent(points[0].priceYes)} la ${formatPercent(last.priceYes)}, ${lastIndex} tranzactii. Sageti stanga si dreapta pt fiecare pret.`}
        onPointerMove={selectNearest}
        onPointerDown={selectNearest}
        onPointerLeave={() => setSelected(null)}
        onFocus={() => setSelected((old) => old ?? lastIndex)}
        onBlur={() => setSelected(null)}
        onKeyDown={onKeyDown}
      >
        <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
          <path className="price-chart-grid" d="M0 0H100M0 100H100" />
          <path className="price-chart-half" d="M0 50H100" />
          {active && <path className="price-chart-grid" d={`M${activeX} 0V100`} />}
          <path className="price-chart-line" d={path} />
        </svg>
        <span
          className="price-chart-dot"
          style={{ left: `${active ? activeX : 100}%`, top: `${toY((active ?? last).priceYes)}%` }}
        />
      </div>
      {active && (
        <div className="price-chart-tooltip-area">
          <div
            className="price-chart-tooltip"
            role="status"
            style={activeX > 50 ? { right: `${100 - activeX}%` } : { left: `${activeX}%` }}
          >
            <strong>DA {formatPercent(active.priceYes)}</strong>
            <span>{formatDate(active.timestamp).local}</span>
          </div>
        </div>
      )}
      <div className="price-chart-times">
        <span>{formatDate(start).local}</span>
        <span>{formatDate(end).local}</span>
      </div>
    </div>
  );
}
