# 05. Task-uri P3: Frontend

> **Rol:** aplicația web prin care utilizatorii folosesc platforma: wallet, lista și pagina piețelor, tranzacții, gestionarea erorilor, estimarea gazului, events live.
> **Fișierele tale:** tot `frontend/`, cu excepția `LiquidityPanel.jsx`, `PriceChart.jsx` (P1, din Faza 3) și `lib/ipfs.js`, `CreateMarketForm.jsx`, `DemoPanel.jsx` (P2, din Faza 3).
> **Referințe:** `01-descriere-proiect.md` §7 (API) și §8 (ecrane și cerințe).

## Ordinea pe scurt

```
Faza 0:  P3-01  →  P3-02  →  P3-03 (așteaptă adresele de la P2-03, dar poți începe cu adrese fictive)
Faza 1:  P3-04  →  P3-05  →  P3-06  →  P3-07  →  P3-08
Faza 2:  P3-09  →  P3-10
Faza 3:  P3-11
Faza 4:  P3-12
```

**Nu ești blocat aproape niciodată:** în Faza 0 și 1 contractele au stub-uri. View-urile întorc valori de probă, iar funcțiile care modifică ceva dau `revert NotImplemented()`, ceea ce e perfect ca să testezi decodarea erorilor. Când P1 / P2 termină o funcție, ea începe să meargă în UI fără nicio schimbare din partea ta, pentru că API-ul e fixat.

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P3-01 | Structura + config rețele | (nimic) | P3-02, P3-03 | [ ] |
| P3-02 | `useWallet` + `Header` | P3-01 | P3-04 | [ ] |
| P3-03 | `lib/contracts.js` | P3-01, P1-01, P2-03 | P3-06, P3-07, P2-10 | [ ] |
| P3-04 | `useTx` + `errors.js` + `TxStatus` | P3-02 | P3-05, P3-07, P3-09, P2-10 | [ ] |
| P3-05 | `lib/gas.js` | P3-04 | P3-07 | [ ] |
| P3-06 | `MarketList` + `useMarkets` | P3-03 | P3-07 | [ ] |
| P3-07 | `MarketPage` + `TradePanel` | P3-04, P3-05, P3-06 | P3-08, P1-09 | [ ] |
| P3-08 | Events live + istoric | P3-07 | P1-09 | [ ] |
| P3-09 | `PositionPanel` + `resolve` + `redeem` | P3-04, P2-05 | P3-10 | [ ] |
| P3-10 | Testarea fluxului complet din UI | P2-07, P3-09 | M2 | [ ] |
| P3-11 | Sepolia + finisare UI | P2-08 | M3 | [ ] |
| P3-12 | Scenariu de demo + capturi + slide-uri | M3 | M4 | [ ] |

---

## Faza 0

### P3-01: Structura frontend-ului și configurarea rețelelor

Creezi folderele din `01-descriere-proiect.md` §8.3 (`abi/`, `config/`, `lib/`, `hooks/`, `components/`) și ștergi conținutul demo din `App.jsx`.

**Navigarea** poate fi simplă, fără router: în `App.jsx` ții o stare `{ page: "list" | "market" | "create" | "demo", marketAddress }`. Dacă preferi URL-uri, folosește `react-router-dom`, dar anunță echipa înainte să adaugi dependința.

**`src/config/networks.js`:**

```js
// retelele suportate
export const NETWORKS = {
  31337: {
    name: "Anvil",
    hexChainId: "0x7a69",
    rpcUrl: "http://127.0.0.1:8545",
    explorer: null,
  },
  11155111: {
    name: "Sepolia",
    hexChainId: "0xaa36a7",
    rpcUrl: "https://ethereum-sepolia-rpc.publicnode.com",
    explorer: "https://sepolia.etherscan.io",
  },
};
export const DEFAULT_CHAIN_ID = 31337;
```

**Gata când:** `npm run dev` pornește, pagina goală are navigarea între ecrane și `npm run build` trece.

---

### P3-02: Wallet: `useWallet` și `Header` (cerință obligatorie)

**Fișiere:** `hooks/useWallet.js`, `components/Header.jsx`

Hook-ul expune `{ provider, signer, account, chainId, balance, connect, switchNetwork, isSupported }`.

```js
import { ethers } from "ethers";

// conectare la metamask
const provider = new ethers.BrowserProvider(window.ethereum);
await provider.send("eth_requestAccounts", []);
const signer = await provider.getSigner();
const account = await signer.getAddress();
const { chainId } = await provider.getNetwork();          // bigint
const balance = await provider.getBalance(account);         // bigint, afisat cu ethers.formatEther

// schimbare de retea, daca nu exista o adaug
try {
  await window.ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: "0x7a69" }] });
} catch (e) {
  if (e.code === 4902) {
    // wallet_addEthereumChain cu datele din NETWORKS
  }
}
```

**De tratat:**
- [ ] MetaMask lipsă → mesaj cu link de instalare;
- [ ] `accountsChanged` → actualizezi contul și balanța; `chainChanged` → reîncarci starea (sau `window.location.reload()`);
- [ ] rețea nesuportată → banner cu buton de schimbare;
- [ ] balanța se actualizează după fiecare tranzacție (apelezi un `refreshBalance` din `useTx`);
- [ ] cleanup pentru listeners (`removeListener`) în `useEffect`.

**`Header`:** buton Connect, adresa scurtată (`0x1234…abcd`, cu copiere la click), balanța în ETH cu 4 zecimale, numele rețelei.

---

### P3-03: `lib/contracts.js`: ABI-uri și adrese

**Depinde de:** P1-01 (ABI) și P2-03 (adrese, prin `scripts/sync-frontend.sh`). Până atunci, creezi `config/addresses.31337.json` cu adrese fictive și același format:

```json
{ "factory": "0x...", "outcomeToken": "0x...", "implementation": "0x...", "ethUsdFeed": "0x..." }
```

```js
import { ethers } from "ethers";
import FactoryAbi from "../abi/MarketFactory.json";
import MarketAbi from "../abi/PredictionMarket.json";
import TokenAbi from "../abi/OutcomeToken.json";
import FeedAbi from "../abi/MockPriceFeed.json";
import local from "../config/addresses.31337.json";
// import sepolia from "../config/addresses.11155111.json"; // dupa P2-08

const ADDRESSES = { 31337: local };

// runner = provider pt citiri sau signer pt tx
export function getContracts(chainId, runner) {
  const a = ADDRESSES[Number(chainId)];
  if (!a) return null;
  return {
    factory: new ethers.Contract(a.factory, FactoryAbi, runner),
    token: new ethers.Contract(a.outcomeToken, TokenAbi, runner),
    ethUsdFeed: new ethers.Contract(a.ethUsdFeed, FeedAbi, runner),
  };
}

export function getMarket(address, runner) {
  return new ethers.Contract(address, MarketAbi, runner);
}
```

`MockPriceFeed` are aceleași funcții de citire ca un feed Chainlink real, deci ABI-ul lui merge și pe Sepolia pentru `latestRoundData`, `getRoundData` și `decimals`.

**Gata când (milestone M0):** după deploy-ul lui P2 pe anvil, frontend-ul afișează `marketCount()` din factory.

---

## Faza 1

### P3-04: Starea tranzacțiilor: `useTx`, `errors.js`, `TxStatus` (cerință opțională)

Faci asta **înaintea** panourilor de tranzacționare. Toate tranzacțiile din aplicație, inclusiv cele scrise de P1 și P2, trec prin acest hook.

**Stările unei tranzacții:**

```
idle → estimating → awaiting-signature → pending(hash) → confirmed(receipt)
                                     ↘ rejected       ↘ failed(eroare decodată)
```

**`hooks/useTx.js`**, schematic:

```js
// rulez o tx si urmaresc starea ei
async function run(sendFn, { onSuccess } = {}) {
  try {
    setState({ status: "awaiting-signature" });
    const tx = await sendFn();
    setState({ status: "pending", hash: tx.hash });
    const receipt = await tx.wait();
    if (receipt.status !== 1) throw new Error("tranzactia a esuat");
    setState({ status: "confirmed", hash: tx.hash, receipt });
    onSuccess?.(receipt);
  } catch (err) {
    setState({ status: err.code === "ACTION_REJECTED" ? "rejected" : "failed", error: decodeError(err) });
  }
}
```

**`lib/errors.js`**: transformă orice eroare într-un mesaj pe înțeles:

```js
import { ethers } from "ethers";
import MarketAbi from "../abi/PredictionMarket.json";
import FactoryAbi from "../abi/MarketFactory.json";
import TokenAbi from "../abi/OutcomeToken.json";

const ifaces = [MarketAbi, FactoryAbi, TokenAbi].map((abi) => new ethers.Interface(abi));

// mesaje prietenoase pt erorile custom
const MESSAGES = {
  SlippageExceeded: "Pretul s-a miscat prea mult. Mareste toleranta sau incearca din nou.",
  TradingClosed: "Piata a expirat, nu se mai poate tranzactiona.",
  WrongState: "Actiunea nu e permisa in starea curenta a pietei.",
  TooEarly: "Inca nu se poate, mai asteapta.",
  InvalidRound: "Round-ul Chainlink nu e valid pt rezolvare.",
  NotImplemented: "Functia nu e implementata inca (stub).",
  // ... restul din IPredictionMarket, IOutcomeToken, MarketFactory
};

export function decodeError(err) {
  if (err?.code === "ACTION_REJECTED") return "Ai respins tranzactia in MetaMask.";
  if (err?.code === "INSUFFICIENT_FUNDS") return "Fonduri insuficiente pt valoare + gaz.";

  // ethers v6 decodeaza singur cand eroarea e in abi ul contractului
  let name = err?.revert?.name;
  let args = err?.revert?.args;

  // altfel incerc manual cu toate abi urile
  const data = err?.data ?? err?.info?.error?.data ?? err?.error?.data;
  if (!name && data) {
    for (const iface of ifaces) {
      try {
        const parsed = iface.parseError(data);
        if (parsed) { name = parsed.name; args = parsed.args; break; }
      } catch {}
    }
  }

  if (name === "Panic") return `Eroare Panic (cod ${args?.[0]}), de ex. 0x11 = overflow/underflow`;
  if (name) return MESSAGES[name] ?? `${name}(${args?.join(", ") ?? ""})`;
  return err?.shortMessage ?? err?.message ?? "Eroare necunoscuta";
}
```

**`components/TxStatus.jsx`:** arată starea curentă cu spinner, hash-ul (cu link Etherscan pe Sepolia) și mesajul de eroare.

**Test:** apasă orice buton de tranzacție cât contractele au stub-uri. Trebuie să apară „Funcția nu e implementată încă”. Respinge apoi o tranzacție din MetaMask și verifică mesajul.

---

### P3-05: Analiza de gaz: `lib/gas.js` (cerință opțională)

Înainte de fiecare tranzacție, utilizatorul vede costul estimat și poate seta o limită.

```js
import { ethers } from "ethers";

// estimez gazul si costul unei tx inainte de trimitere
// fn = contract.buy, args = [outcome, minOut], overrides = { value }
export async function estimateTx(provider, fn, args, overrides = {}) {
  const gas = await fn.estimateGas(...args, overrides);
  const feeData = await provider.getFeeData();
  const price = feeData.maxFeePerGas ?? feeData.gasPrice;
  const gasLimit = (gas * 120n) / 100n;          // 20% marja
  const maxCostWei = gasLimit * price;
  return { gas, gasLimit, price, maxCostWei };
}

// cost in usd cu feed ul eth/usd (8 zecimale)
export async function toUsd(costWei, ethUsdFeed) {
  const [, answer] = await ethUsdFeed.latestRoundData();
  return Number(ethers.formatEther(costWei)) * Number(answer) / 1e8;
}
```

**În UI** (o componentă `GasInfo` refolosită în toate panourile):
- [ ] gaz estimat, preț gaz în gwei, cost maxim în ETH și în USD;
- [ ] tranzacția se trimite cu `gasLimit` fixat: `market.buy(outcome, minOut, { value, gasLimit })`;
- [ ] câmp opțional „cost maxim acceptat”: dacă estimarea îl depășește, butonul se dezactivează cu un mesaj;
- [ ] dacă `estimateGas` dă eroare, tranzacția ar eșua oricum: afișezi eroarea decodată (`decodeError`) **fără** să mai deschizi MetaMask.

---

### P3-06: Lista piețelor: `MarketList`, `MarketCard`, `useMarkets`

**Date pentru fiecare piață:**
- adresele: `factory.marketCount()`, apoi `factory.getMarkets(0, count)`;
- de pe fiecare piață: `feed()`, `strike()`, `expiry()`, `state()`, `priceYes()`, `reserveYes()`, `reserveNo()`, `collateral()`, `marketId()`;
- metadata: `token.metadataCid(marketId)` → `fetchMetadata(cid)` din `lib/ipfs.js` (până face P2 fișierul, afișezi un titlu generat: „ETH/USD ≥ 3500 $”).

**Citiri consistente**, ca la lab 7:
- iei un `blockNumber` o dată;
- apoi toate citirile cu `{ blockTag: blockNumber }`, în paralel cu `Promise.all`.

**Card:**
- titlu, activ, strike (convertit cu `ethers.formatUnits(strike, 8)`);
- timp rămas (sau „Expirată” / „Rezolvată: DA”);
- bară de probabilitate DA/NU, lichiditatea totală (`collateral`).

**Filtre:** Active / Expirate (de rezolvat) / Rezolvate.

---

### P3-07: Pagina pieței și `TradePanel`

**Depinde de:** P3-04, P3-05, P3-06.

**`MarketPage`:**
- antet cu întrebarea, descrierea, strike-ul, expirarea (data locală + UTC) și starea;
- probabilitatea DA/NU mare, vizibil;
- coloane cu `TradePanel`, `PositionPanel` (P3-09), `LiquidityPanel` (P1-09), `ActivityFeed` (P3-08), `PriceChart` (P1-09). Panourile încă nefăcute le pui ca placeholder.

**`TradePanel`:**
- tab-uri Cumpără / Vinde și selector DA / NU;
- input: suma în ETH (la cumpărare) sau numărul de acțiuni (la vânzare, cu buton „Max” din balanța ERC-1155);
- **preview live** (cu debounce de ~300 ms):
  - `quoteBuy` / `quoteSell` → acțiuni primite / ETH primit, comision;
  - prețul mediu per acțiune;
  - noua probabilitate;
  - câștigul potențial dacă outcome-ul câștigă;
- **toleranță de slippage** (implicit 1%): `minOut = quote * (10000n - slippageBps) / 10000n`;
- `GasInfo` + buton, totul prin `useTx`;
- după confirmare: refresh la datele pieței și la balanță.

Tranzacționarea e dezactivată (cu mesaj) dacă piața a expirat sau nu e `Open`.

---

### P3-08: Events: live și istoric (cerință opțională: Observer)

**Fișiere:** `hooks/useMarket.js` (sau un `useMarketEvents.js` separat), `components/ActivityFeed.jsx`

**Istoric la deschiderea paginii:**

```js
// toate events de tranzactionare de la crearea pietei
const [bought, sold, added, removed] = await Promise.all([
  market.queryFilter(market.filters.Bought(), fromBlock),
  market.queryFilter(market.filters.Sold(), fromBlock),
  market.queryFilter(market.filters.LiquidityAdded(), fromBlock),
  market.queryFilter(market.filters.LiquidityRemoved(), fromBlock),
]);
```

- `fromBlock`: blocul event-ului `MarketCreated` din factory (`factory.queryFilter(factory.filters.MarketCreated(marketId))`).
- Pe Sepolia, unele RPC-uri limitează intervalul de blocuri la `eth_getLogs`. Dacă primești eroare, citești în bucăți (de ex. câte 5000 de blocuri).

**Live:**

```js
// ma abonez la events si actualizez ui ul
const onBought = (buyer, outcome, ethIn, fee, tokensOut, newPriceYes, ev) => {
  addActivity({ type: "buy", buyer, outcome, ethIn, tokensOut, newPriceYes, key: ev.log.transactionHash + ev.log.index });
  refreshMarket();
};
market.on("Bought", onBought);
return () => market.off("Bought", onBought);   // cleanup in useEffect
```

**De tratat:**
- [ ] **deduplicare** după `transactionHash + logIndex`: același event poate veni și din istoric, și live;
- [ ] **sortare** după `blockNumber`, apoi după `logIndex`;
- [ ] `ActivityFeed`: „0x12…ab a cumpărat 1.87 DA pentru 1 ETH · acum 2 min”, cu evidențiere pentru tranzacțiile tale;
- [ ] events `MarketResolved` / `MarketCancelled` → actualizezi starea pieței imediat;
- [ ] expui din hook lista de puncte `{ blockNumber, timestamp, priceYes }`, pentru graficul lui P1.

---

## Faza 2

### P3-09: `PositionPanel`: poziții, rezolvare, răscumpărare

**Depinde de:** P2-05 (rezolvarea implementată).

**Afișează:**
- balanțele DA și NU ale utilizatorului (`token.balanceOf(account, marketId * 2 + outcome)`);
- valoarea curentă estimată (prin `quoteSell`) și valoarea dacă câștigă;
- shares de LP (detaliile sunt în `LiquidityPanel` al lui P1).

**Acțiuni, în funcție de stare:**

| Stare | Butoane |
|---|---|
| `Open`, înainte de expiry | `split`, `merge` (secțiune „avansat”) |
| `Open`, după expiry | **„Rezolvă piața”**, iar după `expiry + 3 zile`, și **„Anulează”** |
| `Resolved` / `Cancelled` | **„Răscumpără”** (`redeem`), cu suma care se va primi |

**`lib/oracle.js`**: găsește round-ul pentru `resolve`:

```js
// caut primul round chainlink publicat dupa expiry
export async function findResolutionRound(feed, expiry, maxSteps = 500) {
  const latest = await feed.latestRoundData();
  let roundId = latest[0];
  if (latest[3] < expiry) return null; // inca nu exista pret dupa expiry
  for (let i = 0; i < maxSteps; i++) {
    const prev = await feed.getRoundData(roundId - 1n);
    if (prev[3] < expiry) return roundId;
    roundId -= 1n;
  }
  throw new Error("round negasit");
}
```

`expiry` trebuie să fie `bigint`, așa cum vine din `market.expiry()`. Dacă funcția întoarce `null`, afișezi „Se așteaptă primul preț Chainlink după expirare”. Pe anvil, asta înseamnă că trebuie actualizat prețul din mock (din `DemoPanel`).

---

### P3-10: Testarea fluxului complet din UI

**Depinde de:** P2-07 (piețe demo) și P3-09.

Pe un anvil proaspăt, cu deploy + `sync-frontend.sh`, treci prin **tot** fluxul cu 2-3 conturi MetaMask:
1. conectare, schimbare de cont, schimbare de rețea;
2. creare piață (după P2-10; până atunci, cu piețele din deploy);
3. cumpărare DA cu un cont și NU cu altul, apoi vânzare parțială;
4. adăugare și retragere de lichiditate, claim fees;
5. schimbare preț mock + salt în timp → rezolvare → răscumpărare de către câștigător;
6. o piață lăsată să treacă de 3 zile → anulare → răscumpărare;
7. erori: slippage prea mic, tranzacție respinsă, buton după expirare.

Fiecare problemă devine un Issue pe GitHub, atribuit proprietarului fișierului.

---

## Faza 3

### P3-11: Sepolia și finisarea UI

**Depinde de:** P2-08 (adresele de pe Sepolia).

- Adaugi `addresses.11155111.json` în `ADDRESSES` din `lib/contracts.js`.
- Link-uri Etherscan pentru tranzacții, piețe și adrese.
- Ascunzi `DemoPanel` pe Sepolia.
- Stări de **loading** (skeleton) peste tot unde se citesc date, plus **empty states** („Nu există piețe încă. Creează prima!”).
- Layout responsive (măcar să nu se strice pe un laptop mic).
- Formatare consistentă: ETH cu 4 zecimale, procente cu o zecimală, date locale + UTC.
- `npm run build` trece fără warning-uri importante.

---

## Faza 4

### P3-12: Scenariul de demo și prezentarea

- `docs/demo.md`: scenariul de prezentare **pas cu pas** (ce conturi, ce sume, ce butoane, ce se vede), ca oricine din echipă să-l poată rula. Includeți și comenzile de pornire (anvil, deploy, sync, `npm run dev`).
- Capturi de ecran ale fiecărui ecran în `docs/img/`.
- 2-3 slide-uri despre frontend: arhitectura, events, gaz, erori.
- Repetiția demo-ului cu toată echipa, de cel puțin două ori.

---

## Comenzi utile

```bash
cd frontend
npm run dev                         # http://localhost:5173
npm run build                       # verificare inainte de PR
../scripts/sync-frontend.sh         # dupa orice modificare de contracte / deploy nou
```

**MetaMask după repornirea anvil:** Settings → Advanced → Clear activity tab data. Altfel apar erori de nonce.