// formatare pt ui, fct pure fara dependinte
// valorile din contract vin ca bigint, le accept si ca string sau number intreg

const WAD = 10n ** 18n;

// convertesc orice valoare din contract la bigint, null / undefined devin 0
export function toBigInt(v) {
  if (v === null || v === undefined || v === "") return 0n;
  if (typeof v === "bigint") return v;
  if (typeof v === "number") return BigInt(Math.trunc(v));
  return BigInt(v);
}

// bigint cu `decimals` zecimale -> string cu `shown` zecimale
// trunchiez in jos, ca sa nu arat niciodata mai mult decat are userul
export function formatUnits(value, decimals = 18, shown = 4) {
  const v = toBigInt(value);
  const neg = v < 0n;
  const abs = neg ? -v : v;
  const base = 10n ** BigInt(decimals);
  const whole = abs / base;
  let out = whole.toString();
  if (shown > 0) {
    const frac = ((abs % base) * 10n ** BigInt(shown)) / base;
    out += "." + frac.toString().padStart(shown, "0");
  }
  return (neg ? "-" : "") + out;
}

// "1.8725 ETH", sumele pozitive prea mici pt afisare devin "<0.0001 ETH"
export function formatEth(wei, decimals = 4) {
  return formatSmall(wei, decimals) + " ETH";
}

// actiunile DA / NU au 18 zecimale ca eth, le arat fara unitate
export function formatShares(amount) {
  return formatSmall(amount, 4);
}

function formatSmall(value, decimals) {
  const v = toBigInt(value);
  const s = formatUnits(v, 18, decimals);
  if (v > 0n && /^0\.?0*$/.test(s)) return "<" + formatUnits(10n ** BigInt(18 - decimals), 18, decimals);
  return s;
}

// pret scalat 1e18 -> "54.7%", rotunjit la cea mai apropiata valoare
export function formatPercent(price1e18, decimals = 1) {
  const p = toBigInt(price1e18);
  const scale = 10n ** BigInt(decimals);
  const scaled = (p * 100n * scale + WAD / 2n) / WAD;
  return formatUnits(scaled, decimals, decimals) + "%";
}

// "0x1234…abcd", adresele invalide devin ""
export function shortAddress(addr) {
  if (typeof addr !== "string" || !/^0x[0-9a-fA-F]{40}$/.test(addr)) return "";
  return addr.slice(0, 6) + "…" + addr.slice(-4);
}

// strike din chainlink (int256 cu feedDecimals) -> "3500 $" sau "3500.25 $"
export function formatStrike(strike, feedDecimals = 8) {
  const s = formatUnits(strike, feedDecimals, 2);
  return s.replace(/\.00$/, "") + " $";
}

// cat a ramas pana la expiry: "2z 3h", "3h 15m", "12m", "<1m", "expirat"
export function formatTimeLeft(expirySeconds, nowSeconds = Math.floor(Date.now() / 1000)) {
  const left = Number(toBigInt(expirySeconds) - toBigInt(nowSeconds));
  if (left <= 0) return "expirat";
  const d = Math.floor(left / 86400);
  const h = Math.floor((left % 86400) / 3600);
  const m = Math.floor((left % 3600) / 60);
  if (d > 0) return `${d}z ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  if (m > 0) return `${m}m`;
  return "<1m";
}

// de cand s a intamplat ceva: "acum 2 min", "acum 3h", "chiar acum"
export function formatTimeAgo(seconds, nowSeconds = Math.floor(Date.now() / 1000)) {
  const passed = Number(toBigInt(nowSeconds) - toBigInt(seconds));
  if (passed < 60) return "chiar acum";
  if (passed < 3600) return `acum ${Math.floor(passed / 60)} min`;
  if (passed < 86400) return `acum ${Math.floor(passed / 3600)}h`;
  return `acum ${Math.floor(passed / 86400)}z`;
}

// data expirarii, local si in utc: { local: "31.01.2027, 14:00", utc: "31.01.2027 12:00 UTC" }
export function formatDate(seconds) {
  const date = new Date(Number(toBigInt(seconds)) * 1000);
  const pad = (n) => String(n).padStart(2, "0");
  const utc =
    `${pad(date.getUTCDate())}.${pad(date.getUTCMonth() + 1)}.${date.getUTCFullYear()} ` +
    `${pad(date.getUTCHours())}:${pad(date.getUTCMinutes())} UTC`;
  const local = date.toLocaleString("ro-RO", {
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
  });
  return { local, utc };
}

// pretul curent al outcome ului, pt NU e 1e18 - priceYes
export function outcomePrice(priceYes1e18, outcome) {
  const p = toBigInt(priceYes1e18);
  return Number(outcome) === 0 ? p : WAD - p;
}

// (a - b) / ref in procente, cu 4 zecimale de precizie, ref = b sau a
function relDiff(a, b, refIsA = false) {
  const ref = refIsA ? a : b;
  if (ref === 0n) return Infinity;
  return Number(((a - b) * 1_000_000n) / ref) / 10_000;
}

// la cumparare: pretul mediu platit (ethIn / tokensOut) fata de pretul curent, in procente
// cu ethIn brut impactul include si comisionul, cu ethIn net doar miscarea pretului
export function priceImpact(ethIn, tokensOut, priceYes1e18, outcome) {
  const eth = toBigInt(ethIn);
  const out = toBigInt(tokensOut);
  if (eth === 0n) return 0;
  if (out === 0n) return Infinity;
  const avg = (eth * WAD) / out;
  return relDiff(avg, outcomePrice(priceYes1e18, outcome));
}

// la vanzare: cu cat e mai mic pretul mediu primit (ethOut / tokensIn) decat pretul curent, in procente
// pozitiv = primesc mai putin decat pretul afisat
export function sellPriceImpact(tokensIn, ethOut, priceYes1e18, outcome) {
  const tin = toBigInt(tokensIn);
  if (tin === 0n) return 0;
  const avg = (toBigInt(ethOut) * WAD) / tin;
  return relDiff(outcomePrice(priceYes1e18, outcome), avg, true);
}

// "ok" sub 5%, "warning" intre 5% si 20%, "danger" peste 20% (si NaN)
export function impactLevel(impactPercent) {
  if (Number.isNaN(impactPercent) || impactPercent > 20) return "danger";
  if (impactPercent >= 5) return "warning";
  return "ok";
}
