# 04. Task-uri P2: Lichiditate, tokenuri și factory

> **Rol:** tokenul ERC-1155 al acțiunilor, factory-ul cu clone EIP-1167, modulul de lichiditate și comisioane LP (fără bucle), deploy-ul local, analiza de gaz; în frontend, IPFS, formularul de creare a pieței și panoul de lichiditate.
> **Cerința opțională de frontend pe care o deții:** **Analiza gas** (`lib/gas.js` + componenta `GasInfo`, folosită de toți).
> **Fișierele tale:** `src/interfaces/IOutcomeToken.sol`, `src/OutcomeToken.sol`, `src/MarketFactory.sol`, `src/market/MarketLiquidity.sol` (după ce P1 face stub-ul), `test/OutcomeToken.t.sol`, `test/MarketFactory.t.sol`, `test/MarketLiquidity.t.sol`, `test/Gas.t.sol`, `script/DeployLocal.s.sol`, `deployments/31337.json`, `foundry.toml`, `.gas-snapshot`; `frontend/src/lib/gas.js`, `lib/ipfs.js`, `components/GasInfo.jsx`, `CreateMarketForm.jsx`, `LiquidityPanel.jsx`; `docs/gas.md`.
> **Referințe:** `01-descriere-proiect.md` §5-§7 (arhitectură, lichiditate §6.6, comisioane §6.7, API), §9 (IPFS), §10 (deploy). Organizarea în [`02-organizare-taskuri.md`](02-organizare-taskuri.md).

## Ordinea pe scurt

```
Faza 0:  P2-01 (URGENT, P1 te așteaptă)  →  P2-02  →  P2-03 (URGENT, P3 te așteaptă)
Faza 1:  P2-04  →  P2-06 (BLOCANT, toate panourile îl folosesc)  →  P2-05
Faza 2:  P2-08 (P1 și P3 te așteaptă la integrare)  →  P2-09  →  P2-07
Faza 3:  P2-10
Faza 4:  P2-11
```

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P2-01 | ⚠️ `IOutcomeToken` + `OutcomeToken` + teste | (nimic) | P1-03, P1-04, P2-02, P2-04 | [x] |
| P2-02 | ⚠️ `MarketFactory` + teste | P1-01, P2-01 | P2-03, P3-05 | [x] |
| P2-03 | ⚠️ `DeployLocal` v0 + `31337.json` | P2-02, P3-01 | P3-04 | [x] |
| P2-04 | `MarketLiquidity`: lichiditate + comisioane | P1-01, P1-02, P2-01 | P1-10, P2-05, P2-08, P2-09, P3-08 | [x] |
| P2-05 | `MarketLiquidity.t.sol` complet | P2-04, P3-05, P1-03 | M1 | [x] |
| P2-06 | 🔒 `lib/gas.js` + `GasInfo` | P3-03, P3-04 | P1-07, P2-07, P2-09 | [x] |
| P2-07 | `lib/ipfs.js` + `CreateMarketForm` | P2-06, P3-06 | M2 | [x] |
| P2-08 | `DeployLocal` v1 + integrare | P1-03, P1-04, P2-04, P3-07 | P1-09, P3-11 | [x] |
| P2-09 | `LiquidityPanel` | P1-07, P2-04, P2-06, P3-06 | P3-11 | [x] |
| P2-10 | Analiza de gaz pe contracte → `docs/gas.md` | M2 | M3 | [ ] |
| P2-11 | `docs/gas.md` final + slide-uri | M3 | M4 | [ ] |

---

## Faza 0

### P2-01: `IOutcomeToken` și `OutcomeToken` ⚠️ URGENT

**De ce e urgent:** P1 nu poate implementa `buy` (P1-03) fără mint, iar tu ai nevoie de el pentru factory și lichiditate. Țintă: **ziua 2-3**.

**Fișiere:** `src/interfaces/IOutcomeToken.sol` (copiat din `01-descriere-proiect.md` §7.2), `src/OutcomeToken.sol`, `test/OutcomeToken.t.sol`

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC1155} from "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import {ERC1155Supply} from "@openzeppelin/contracts/token/ERC1155/extensions/ERC1155Supply.sol";
import {IOutcomeToken} from "./interfaces/IOutcomeToken.sol";

// actiunile DA si NU ale tuturor pietelor, id = marketId * 2 + outcome
contract OutcomeToken is ERC1155Supply, IOutcomeToken {
    address public immutable factory;
    mapping(uint256 => address) public marketOf;
    mapping(uint256 => string) public metadataCid;

    constructor(address _factory) ERC1155("") {
        factory = _factory;
    }

    modifier onlyFactory() {
        if (msg.sender != factory) revert NotFactory();
        _;
    }

    // doar piata care detine id ul poate face mint si burn pe el
    modifier onlyMarketOf(uint256 id) {
        if (marketOf[id / 2] != msg.sender) revert NotMarketOwner();
        _;
    }

    function registerMarket(uint256 marketId, address market, string calldata cid) external onlyFactory {
        if (marketOf[marketId] != address(0)) revert AlreadyRegistered();
        marketOf[marketId] = market;
        metadataCid[marketId] = cid;
        emit MarketRegistered(marketId, market, cid);
    }

    function mint(address to, uint256 id, uint256 amount) external onlyMarketOf(id) {
        _mint(to, id, amount, "");
    }

    function burn(address from, uint256 id, uint256 amount) external onlyMarketOf(id) {
        _burn(from, id, amount);
    }

    function tokenId(uint256 marketId, uint8 outcome) external pure returns (uint256) {
        return marketId * 2 + outcome;
    }

    // metadata pietei pe ipfs, aceeasi pt DA si NU
    function uri(uint256 id) public view override returns (string memory) {
        return string.concat("ipfs://", metadataCid[id / 2]);
    }
}
```

**Teste:** în teste, contractul de test e chiar „factory”: `new OutcomeToken(address(this))`.
- `registerMarket` apelat din altă adresă → `NotFactory`; a doua oară pe același id → `AlreadyRegistered`;
- piața 0 nu poate face mint pe id-ul 2 (piața 1) → `NotMarketOwner`;
- `uri(0) == uri(1) == "ipfs://<cid>"`;
- `totalSupply(id)` corect după mint/burn.

**Gata când:** testele trec, PR aprobat. **Anunță-l pe P1 imediat.**

---

### P2-02: `MarketFactory` ⚠️

**Depinde de:** P1-01 (`initialize` în interfață) și P2-01.

**Fișiere:** `src/MarketFactory.sol`, `test/MarketFactory.t.sol`

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {OutcomeToken} from "./OutcomeToken.sol";
import {IPredictionMarket} from "./interfaces/IPredictionMarket.sol";

// creeaza pietele ca clone eip 1167 ale unei implementari
contract MarketFactory is Ownable {
    uint16 public constant FEE_BPS = 200;
    uint256 public constant MIN_LIQUIDITY = 0.01 ether;
    uint256 public constant MIN_DURATION = 1 hours;
    uint256 public constant MAX_DURATION = 365 days;

    address public immutable implementation;
    OutcomeToken public immutable outcomeToken;

    address[] internal markets;
    mapping(address => bool) public allowedFeeds;
    mapping(address => bool) public isMarket;

    // events si errors din 01-descriere-proiect.md 7.3

    constructor(address _implementation) Ownable(msg.sender) {
        implementation = _implementation;
        // factory ul creeaza tokenul, deci e singurul care poate inregistra piete
        outcomeToken = new OutcomeToken(address(this));
    }

    function createMarket(address feed, int256 strike, uint64 expiry, string calldata cid)
        external
        payable
        returns (uint256 marketId, address market)
    {
        // checks
        // feed permis, strike > 0, expiry intre now + MIN_DURATION si now + MAX_DURATION, msg.value >= MIN_LIQUIDITY

        // effects
        marketId = markets.length;
        market = Clones.clone(implementation);
        markets.push(market);
        isMarket[market] = true;

        // interactions, clonez si initializez in aceeasi tx ca nimeni sa nu apuce sa o initializeze
        outcomeToken.registerMarket(marketId, market, cid);
        IPredictionMarket(market).initialize{value: msg.value}(
            marketId, address(outcomeToken), feed, strike, expiry, FEE_BPS, msg.sender
        );

        emit MarketCreated(marketId, market, msg.sender, feed, strike, expiry, cid);
    }

    // TODO setFeedAllowed onlyOwner + event
    // TODO marketCount, getMarkets(offset, limit) cu limita ca sa nu fie bucla nemarginita
}
```

**Teste:** până e gata `MockPriceFeed` (P3-01), folosești ca feed orice adresă (factory-ul doar o verifică în whitelist).
- `createMarket` cu feed nepermis, expiry prea apropiat sau prea îndepărtat, strike 0, lichiditate sub minim → erorile corespunzătoare;
- după creare: `isMarket`, `marketCount`, `getMarkets` corecte; piața are `reserveYes == reserveNo == msg.value`; creatorul are shares;
- `setFeedAllowed` apelat de altcineva decât owner-ul → `OwnableUnauthorizedAccount`;
- **implementarea nu poate fi inițializată** (`InvalidInitialization`), iar **clona nu poate fi inițializată a doua oară**.

**Gata când:** testele trec, PR aprobat. **Anunță-l pe P3** (poate face `BaseTest`, P3-05).

---

### P2-03: `DeployLocal` v0 ⚠️ URGENT

**Depinde de:** P2-02 și P3-01 (`MockPriceFeed`). **De ce e urgent:** e pe drumul critic: P3 are nevoie de adrese reale pe anvil ca să conecteze frontend-ul (P3-04). Țintă: **finalul săptămânii 1** (milestone M0).

**1. Permisiuni de scriere** pentru scripturi, adăugate în `foundry.toml`, la `[profile.default]`:

```toml
fs_permissions = [{ access = "read-write", path = "./deployments" }]
```

Apoi `mkdir contracts/deployments && touch contracts/deployments/.gitkeep`.

**2. `script/DeployLocal.s.sol`:**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {MockPriceFeed} from "../test/mocks/MockPriceFeed.sol";
import {PredictionMarket} from "../src/PredictionMarket.sol";
import {MarketFactory} from "../src/MarketFactory.sol";

// deploy complet pe anvil si scriu adresele in deployments/31337.json
contract DeployLocal is Script {
    function run() external {
        vm.startBroadcast();

        MockPriceFeed ethUsd = new MockPriceFeed(8, 3000e8);
        PredictionMarket impl = new PredictionMarket();
        MarketFactory factory = new MarketFactory(address(impl));
        factory.setFeedAllowed(address(ethUsd), true);

        // o piata demo, ETH >= 3500 peste 7 zile
        factory.createMarket{value: 10 ether}(address(ethUsd), 3500e8, uint64(block.timestamp + 7 days), "");

        vm.stopBroadcast();

        string memory obj = "deploy";
        vm.serializeAddress(obj, "factory", address(factory));
        vm.serializeAddress(obj, "outcomeToken", address(factory.outcomeToken()));
        vm.serializeAddress(obj, "implementation", address(impl));
        string memory json = vm.serializeAddress(obj, "ethUsdFeed", address(ethUsd));
        vm.writeJson(json, "./deployments/31337.json");
    }
}
```

Rulare (anvil pornit în alt terminal):

```bash
cd contracts
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

Formatul JSON-ului (cheile `factory`, `outcomeToken`, `implementation`, `ethUsdFeed`) e cel pe care îl citește `lib/contracts.js` al lui P3. Dacă adaugi chei, îl anunți. Copierea în frontend o face `scripts/sync-frontend.sh` (P3-04).

**Gata când:** pe un anvil proaspăt, comanda de deploy produce `contracts/deployments/31337.json`, iar `./scripts/sync-frontend.sh` (al lui P3) îl copiază în frontend. Adaugă comanda în `README.md` (secțiunea 5) și **anunță-l pe P3**.

---

## Faza 1

### P2-04: `MarketLiquidity`: lichiditate și comisioane

**Depinde de:** P1-01 (stub-ul și `MarketBase`), P1-02 (`calcAddLiquidity` / `calcRemoveLiquidity` din `AMMMath`) și P2-01 (mint pentru tokenurile trimise LP-ului). Cât aștepți după P1-02, scrii partea de comisioane, care nu depinde de `AMMMath`.

**Fișier:** `src/market/MarketLiquidity.sol`. Variabilele (`totalShares`, `shares`, `accFeePerShare`, `feeDebt`, `claimable`) sunt în `MarketBase`; nu adaugi storage în modul.

**Acumulatorul de comisioane** (`01` §6.7), fără bucle peste LP-uri:

```solidity
// fiecare trade din MarketTrading imi trimite comisionul aici
function _distributeFee(uint256 fee) internal override {
    if (totalShares == 0) return;
    accFeePerShare += fee * 1e18 / totalShares;
}

// comisioanele stranse de la ultima actualizare, feeDebt tine accFeePerShare de atunci
function _newFees(address provider) private view returns (uint256) {
    return shares[provider] * (accFeePerShare - feeDebt[provider]) / 1e18;
}

// inainte de orice schimbare de shares, altfel comisioanele vechi s ar calcula pe shares noi
function _settleFees(address provider) private {
    claimable[provider] += _newFees(provider);
    feeDebt[provider] = accFeePerShare;
}
```

`_settleFees` se apelează **înainte de orice schimbare** a `shares[provider]`.

`feeDebt` ține valoarea lui `accFeePerShare` de la ultima actualizare, nu o sumă în wei. Cu suma rotunjită în jos, la trade-uri de câțiva wei contractul putea datora cu câțiva wei mai mult decât avea. Acum se rotunjește o singură dată, în jos.

**`_addLiquidity(provider, amount)`**, care înlocuiește stub-ul (e `internal` și o folosește și `initialize`):
- dacă `totalShares == 0`: `amount <= LOCKED_SHARES` → `InsufficientShares`; rezervele devin `amount / amount`, `LOCKED_SHARES` merg pe `address(0)`, iar provider-ul primește `amount - LOCKED_SHARES`. Constanta e în `MarketBase`;
- altfel: `AMMMath.calcAddLiquidity` (§6.6, `addYes` / `addNo` rotunjite în sus, `shares` în jos). Dacă ies 0 shares → `InsufficientShares`;
- `_settleFees`, actualizare shares, rezerve, `collateral += amount`, `emit LiquidityAdded`;
- la final, mint pentru `amount - addYes` / `amount - addNo` către provider, dacă sunt > 0.

**`addLiquidity(minShares)`** payable: `nonReentrant inState(Open) beforeExpiry nonZero(msg.value)` → `_addLiquidity(msg.sender, msg.value)`; dacă shares primite < `minShares` → `SlippageExceeded(shares, minShares)`.

**`removeLiquidity(sharesToBurn, minEthOut)`**, `nonReentrant`, în orice stare:
- `if (sharesToBurn > shares[msg.sender]) revert InsufficientShares();`
- `outYes`, `outNo` cu `AMMMath.calcRemoveLiquidity`;
- dacă `state == Open`: `ethOut = min(outYes, outNo)`; altfel `ethOut = 0` și LP-ul primește doar tokenuri (face apoi `redeem`, din modulul lui P3), deci `minEthOut` se pune 0;
- dacă `ethOut < minEthOut` → `SlippageExceeded(ethOut, minEthOut)`;
- `_settleFees`, scazi shares, actualizezi rezervele și `collateral -= ethOut`, `emit LiquidityRemoved`;
- la final, mint pentru `outYes - ethOut` / `outNo - ethOut`, apoi `_sendEth(ethOut)`.

**`claimFees()`**, `nonReentrant`: `_settleFees`, `amount = claimable[u]`, `claimable[u] = 0`, `emit FeesClaimed`, `_sendEth`. Merge în orice stare (**withdrawal pattern**).

**`pendingFees(u)`** view: `claimable[u] + shares[u] * (accFeePerShare - feeDebt[u]) / 1e18`.

**Teste minime** (în `MarketLiquidity.t.sol`, cu un `setUp` propriu până e gata `BaseTest`):
- adăugarea de lichiditate nu schimbă prețul (în afară de rotunjire);
- `minShares` și `minEthOut` nerespectate → `SlippageExceeded`; după rezolvare se primesc doar tokenuri;
- un LP rămas singur nu poate lua depunerea unuia care intră după el;
- comisioane din `buy` și `sell` reale; `claimFees` de două ori → a doua oară 0;
- fuzz cu acțiuni aleatoare: `reserveYes + supply(DA) == collateral`, la fel pentru NU, și `balance >= collateral + comisioane neretrase`;
- fuzz cu trade-uri de câțiva wei și 10 LP: aceeași verificare, înainte și după `claimFees`.

**Gata când:** nicio funcție de lichiditate nu mai dă `NotImplemented`, toată suita trece. Anunță-i pe P1 (invariant) și pe P3 (reentrancy pe `claimFees` / `removeLiquidity`).

---

### P2-05: `MarketLiquidity.t.sol` complet

**Depinde de:** P2-04, P3-05 (`BaseTest`) și P1-03 (trade-urile care generează comisioane).

**De verificat:**
- [x] adăugarea de lichiditate nu schimbă `priceYes()` (după un buy, pe pool dezechilibrat);
- [x] exemplul din `01` §4: Bob adaugă 2 ETH pe (9.1075, 10.98) → primește ~0.341 DA și ~1.82 shares;
- [x] doi LP cu 50/50 shares primesc comisioane egale; un LP intrat după un trade nu primește nimic din comisionul acelui trade;
- [x] `removeLiquidity` totală → LP-ul primește ETH + tokenuri, iar suma lor e consistentă cu ce a depus ± câștig/pierdere din trade-uri;
- [x] `removeLiquidity` după `Resolved` → doar tokenuri, apoi `redeem` (după P3-07);
- [x] `removeLiquidity` cu mai multe shares decât ai → `InsufficientShares`;
- [x] fiecare event (`LiquidityAdded`, `LiquidityRemoved`, `FeesClaimed`) emis cu argumentele corecte;
- [x] `forge coverage` peste 90% pe `MarketLiquidity.sol` (100% linii, 92.86% ramuri, doar din `MarketLiquidity.t.sol`).

---

### P2-06: Analiza de gaz în frontend: `lib/gas.js` + `GasInfo` 🔒 BLOCANT (cerință opțională)

**Depinde de:** P3-03 (`useWallet`, pentru provider) și P3-04 (`lib/contracts.js`, pentru feed-ul ETH/USD). **De ce e blocant:** toate panourile de tranzacții (`TradePanel`, `LiquidityPanel`, `PositionPanel`, `CreateMarketForm`) afișează `GasInfo` înainte de confirmare. Fă-l **primul** dintre task-urile tale de frontend, imediat după P2-04.

Înainte de fiecare tranzacție, utilizatorul vede costul estimat și poate seta o limită.

**`lib/gas.js`:**

```js
import { ethers } from "ethers";

// estimez gazul si costul unei tx inainte de trimitere
// fn = contract.buy, args = [outcome, minOut], overrides = { value }
// erorile din estimateGas trec mai departe, le decodeaza GasInfo
export async function estimateTx(provider, fn, args, overrides = {}) {
  const gas = await fn.estimateGas(...args, overrides);
  const feeData = await provider.getFeeData();
  const price = feeData.maxFeePerGas ?? feeData.gasPrice;
  if (price == null) throw new Error("Reteaua nu a dat un pret pentru gaz");
  const priceKey = feeData.maxFeePerGas != null ? "maxFeePerGas" : "gasPrice";

  const gasLimit = (gas * 120n) / 100n; // 20% marja, starea se poate schimba pana intra tx
  const maxCostWei = gasLimit * price;
  // panoul trimite tx cu { value, ...txOverrides }, ca sa nu coste mai mult de maxCostWei
  const txOverrides = { gasLimit, [priceKey]: price };
  return { gas, gasLimit, price, maxCostWei, txOverrides };
}

// cost in usd cu feed ul eth/usd (8 zecimale)
export async function toUsd(costWei, ethUsdFeed) {
  const [, answer] = await ethUsdFeed.latestRoundData();
  return Number(ethers.formatEther(costWei)) * Number(answer) / 1e8;
}
```

**`components/GasInfo.jsx`**, refolosită în toate panourile:
- [x] gaz estimat, preț gaz în gwei, cost maxim în ETH și în USD;
- [x] expune `txOverrides` (`gasLimit` + `maxFeePerGas`, sau `gasPrice` pe rețelele fără EIP-1559), iar panoul trimite tranzacția cu ele. Așa costul nu trece de `maxCostWei`, decât dacă utilizatorul schimbă comisionul în MetaMask;
- [x] câmp opțional „cost maxim acceptat”: dacă estimarea îl depășește, butonul se dezactivează cu un mesaj;
- [x] dacă `estimateGas` dă eroare, tranzacția ar eșua oricum: afișează eroarea decodată (`decodeError` din `lib/errors.js`, P3-06) **fără** să mai deschidă MetaMask;
- [x] re-estimare cu debounce (300 ms) când se schimbă cererea, apoi la fiecare 15 secunde, pentru că prețul gazului se schimbă.

**Cum o folosești** (`TradePanel`, `PositionPanel`):

```jsx
const tx = useTx();
const [txOverrides, setTxOverrides] = useState(null);

// acelasi format ca in TradePanel, din useMemo, altfel reestimez la fiecare randare
const request = useMemo(
  () => (writer && min !== null ? { fn: writer.buy, args: [outcome, min], overrides: { value: amount } } : null),
  [writer, outcome, min, amount],
);

const submit = (e) => {
  e.preventDefault();
  tx.run(() => request.fn(...request.args, { ...request.overrides, ...txOverrides }), { onSuccess: refresh });
};

<GasInfo request={request} onReady={setTxOverrides} />
<button type="submit" className="trade-submit" disabled={!txOverrides || tx.isBusy}>Cumpara</button>
```

- `onReady` primește `txOverrides` când tranzacția se poate trimite și `null` în rest: cât se schimbă cererea, la o eroare de estimare sau peste limita de cost. Trebuie să fie o funcție stabilă, deci direct `setState`.
- Folosești `tx.run`, nu `tx.send`: gazul e deja estimat, iar `send` l-ar estima din nou, fără limita de cost.
- `GasInfo` afișează singură erorile de estimare. În `TradePanel` înlocuiește `useGasEstimate`, rândul „Gaz: cel mult” și mesajul `gasError`.
- În `PositionPanel`, pentru butoanele fără sumă (`redeem`, `cancel`), cererea e `{ fn: writer.redeem, args: [], overrides: {} }`, tot din `useMemo`.

**Gata când:** `GasInfo` e pe `main` cu un exemplu folosit pe un apel stub (estimarea dă `NotImplemented`, decodat corect). **Anunță toată echipa.**

---

## Faza 2

### P2-07: IPFS și formularul de creare a pieței

**Depinde de:** P2-06 și P3-06 (`useTx`). Folosești `useTx`, `GasInfo` și `lib/contracts.js`.

**`frontend/src/lib/ipfs.js`** (Pinata, cont gratuit; verificați în documentația Pinata că endpoint-ul e încă cel actual):

```js
// urc json ul pe ipfs prin pinata si intorc cid ul
export async function uploadJson(obj) {
  const res = await fetch("https://api.pinata.cloud/pinning/pinJSONToIPFS", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${import.meta.env.VITE_PINATA_JWT}`,
    },
    body: JSON.stringify({ pinataContent: obj }),
  });
  if (!res.ok) throw new Error("upload ipfs esuat");
  const data = await res.json();
  return data.IpfsHash;
}

// citesc metadata prin gateway, cu cache in memorie
const cache = new Map();
export async function fetchMetadata(cid) {
  if (!cid) return null;
  if (cache.has(cid)) return cache.get(cid);
  const res = await fetch(`https://gateway.pinata.cloud/ipfs/${cid}`);
  const data = res.ok ? await res.json() : null;
  cache.set(cid, data);
  return data;
}
```

`VITE_PINATA_JWT` stă în `frontend/.env`, care e în `.gitignore`. Atenție: orice variabilă `VITE_` ajunge în codul din browser, deci varianta asta e acceptabilă doar pentru demo. Plan B: urci JSON-ul manual din interfața Pinata și lipești CID-ul în formular. `fetchMetadata` o folosește și `useMarkets` al lui P1, deci pune `lib/ipfs.js` pe `main` devreme.

**`CreateMarketForm.jsx`:**
- câmpuri: feed (din cele permise), strike, data expirării (UTC), lichiditate inițială, titlu, descriere;
- strike convertit cu zecimalele feed-ului: `ethers.parseUnits(strike, await feed.decimals())`;
- upload pe IPFS (JSON-ul din `01` §9) → `createMarket` cu `GasInfo`, prin `useTx`;
- validare în UI pentru aceleași condiții ca în contract (minimul de lichiditate, durata);
- după confirmare: navighezi la pagina noii piețe (adresa din event-ul `MarketCreated`).

**Cum funcționează:**
- gazul se estimează cu un CID fals de 59 de caractere, lungimea unui CID v1 (`uploadJson` cere explicit `cidVersion: 1`). Pe IPFS se urcă abia la submit;
- dacă portofelul respinge tranzacția, CID-ul se refolosește. Se urcă din nou doar dacă s-a schimbat textul;
- fără `VITE_PINATA_JWT` piața se creează fără descriere sau cu un CID lipit;
- expirarea se compară cu ora din lanț (blocul `pending`), cu 5 minute în plus față de minimul de 1 oră, cât durează semnarea.

---

### P2-08: `DeployLocal` v1 și integrare

**Depinde de:** P1-03, P1-04, P2-04 și P3-07 (contractele complete).

`DeployLocal` lasă pe un anvil proaspăt patru piețe. Prima e cea din `docs/demo.md` și rămâne neschimbată, deci tot ce e nou se adaugă după ea:

| Piață | Lichiditate | Expiră în | La ce folosește |
|---|---|---|---|
| ETH/USD ≥ 3500 $ | 10 ETH | 7 zile | scenariul din `docs/demo.md` |
| ETH/USD ≥ 3200 $ | 5 ETH + 2 ETH de la contul 3 | 14 zile | activă, cu trade-uri făcute de conturile anvil 1-3 |
| ETH/USD ≥ 2900 $ | 2 ETH | 65 de minute | de rezolvat după un „salt în timp”; 1 oră fix e minimul din contract și ar da `InvalidExpiry` |
| BTC/USD ≥ 100000 $ | 3 ETH | 30 de zile | al doilea feed mock (95000 $), scris în JSON ca `btcUsdFeed` |

Apoi rulezi cu P1 și P3 fluxul complet (milestone M2, testarea o conduce P3 în P3-11) și notezi bug-urile ca Issues.

---

### P2-09: `LiquidityPanel`

**Depinde de:** P1-07 (`MarketPage`), P2-04, P2-06 și P3-06. Până e gata `MarketPage`, dezvolți panoul separat, montat temporar în `App.jsx` cu adresa unei piețe din deploy.

- adăugare de lichiditate: suma în ETH, preview cu `AMMMath` replicat în JS (shares primite, tokenurile trimise înapoi), `GasInfo`, `useTx`;
- retragere: număr de shares (cu „Max”), preview cu ETH + tokenuri primite; după `Resolved` explici că primești tokenuri și apoi faci `redeem`;
- shares-urile tale și procentul din pool (`shares(account) / totalShares()`);
- `pendingFees(account)`, plus buton `claimFees`;
- refresh la `LiquidityAdded` / `LiquidityRemoved` / `FeesClaimed` (prin hook-ul de events al lui P1, `useMarket`).

---

## Faza 3

### P2-10: Analiza de gaz pe contracte → `docs/gas.md`

- **Clonă vs. contract nou:** test care măsoară cu `gasleft()` costul `Clones.clone(impl)` față de `new PredictionMarket()`.
- **Packing:** captura din `forge inspect PredictionMarket storageLayout` (slot 0 pachetat) și explicația.
- **Comisioane fără bucle:** costul `claimFees` nu crește cu numărul de LP-uri (test cu 1 vs. 20 de LP-uri).
- **Cost per operație:** `forge test --gas-report`, cu tabel pentru `createMarket`, `buy`, `sell`, `addLiquidity`, `removeLiquidity`, `claimFees`, `resolve`, `redeem`.
- **Cost real pe Sepolia** (după P3-12): `cast receipt <txHash> --rpc-url sepolia`, apoi `gasUsed × effectiveGasPrice` în ETH, ca la lab 4.
- `.gas-snapshot` actualizat și comis (e al tău), doar din `test/Gas.t.sol`: testele fuzz dau alt gaz la fiecare rulare.

**Stare:** totul e gata în afară de costul real pe Sepolia, care așteaptă deploy-ul (P3-12).

---

## Faza 4

### P2-11: Documentație și prezentare

- `docs/gas.md` finalizat (din P2-10), cu legătura spre `GasInfo` din frontend;
- 2-3 slide-uri: factory + clone EIP-1167, ERC-1155, lichiditatea și acumulatorul de comisioane, gazul;
- bifezi task-urile din tabelul de sus.

---

## Comenzi utile

```bash
anvil                                                 # terminal separat
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <cheia anvil 0>
../scripts/sync-frontend.sh                           # al lui P3, copiaza adresele si abi urile
cast call <factory> "marketCount()(uint256)" --rpc-url http://127.0.0.1:8545
cast call <market> "pendingFees(address)(uint256)" <lp> --rpc-url http://127.0.0.1:8545
forge test --match-path test/MarketLiquidity.t.sol -vv
forge test --gas-report
forge snapshot
forge inspect PredictionMarket storageLayout
```
