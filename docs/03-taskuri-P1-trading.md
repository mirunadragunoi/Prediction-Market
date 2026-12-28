# 03. Task-uri P1: Trading (AMM)

> **Rol:** inima pieței: interfața și baza comună, stub-urile tuturor modulelor, librăria `AMMMath`, tranzacționarea (buy/sell/split/merge), invariant tests; în frontend, lista și pagina piețelor, panoul de tranzacționare, events live și graficul.
> **Cerința opțională de frontend pe care o deții:** **Events (Observer pattern)**.
> **Fișierele tale:** `src/interfaces/IPredictionMarket.sol`, `src/market/MarketBase.sol`, `src/market/MarketTrading.sol`, `src/PredictionMarket.sol`, `src/libraries/AMMMath.sol`, `test/AMMMath.t.sol`, `test/MarketTrading.t.sol`, `test/invariant/*`; `frontend/src/lib/format.js`, `hooks/useMarkets.js`, `hooks/useMarket.js`, `components/MarketList.jsx`, `MarketCard.jsx`, `MarketPage.jsx`, `TradePanel.jsx`, `ActivityFeed.jsx`, `PriceChart.jsx`; `docs/amm.md`. În Faza 0 creezi și stub-urile `MarketLiquidity.sol` (îl preia P2) și `MarketResolution.sol` (îl preia P3).
> **Referințe:** formulele sunt în `01-descriere-proiect.md` §6, API-ul în §7, ecranele în §8. Organizarea în [`02-organizare-taskuri.md`](02-organizare-taskuri.md).

## Ordinea pe scurt

```
Faza 0:  P1-01 (URGENT, blochează pe toți)  →  P1-02 (în paralel cu P2-01)
Faza 1:  P1-03  →  P1-04  →  P1-05  →  P1-06
Faza 2:  P1-07 (primul, P2 și P3 își montează panourile în pagină)  →  P1-08  →  P1-09
Faza 3:  P1-10  →  P1-11
Faza 4:  P1-12
```

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P1-01 | ⚠️ Interfață + `MarketBase` + stub-uri pentru cele 3 module + `PredictionMarket` | (nimic) | P1-04, P2-02, P2-04, P3-04, P3-07 | [x] |
| P1-02 | `AMMMath` + teste unit și fuzz | (nimic) | P1-03, P2-04 | [x] |
| P1-03 | `buy` / `sell` / quote / preț | P1-02, P2-01 | P1-10, P2-05, P2-08, P3-08 | [[x] |
| P1-04 | `split` / `merge` | P1-01, P2-01 | P1-10, P2-08 | [[x] |
| P1-05 | `MarketTrading.t.sol` complet | P3-05 | M1 | partial: mutarea pe `BaseTest` (P3-05) și `WrongState` prin `resolve` (P3-07) |
| P1-06 | `MarketList` + `MarketCard` + `useMarkets` + `format.js` | P3-04 | P1-07 | partial: legarea la `contracts.js` (P3-04) și montarea în `App.jsx` (P3-02) |
| P1-07 | `MarketPage` + `TradePanel` | P1-06, P3-06, P2-06 | P1-08, P2-09, P3-09 | partial: butoanele de tx (`useTx` P3-06, `GasInfo` P2-06) și legarea la `contracts.js` (P3-04) |
| P1-08 | Events: `useMarket` + `ActivityFeed` | P1-07 | P1-11 | partial: legarea la `contracts.js` (P3-04) și verificarea în aplicație cu MetaMask (P3-03) |
| P1-09 | Integrare + review | P2-08 | M2 | [ ] |
| P1-10 | Invariant tests | P1-03, P1-04, P2-04, P3-07 | M3 | partial: `resolve` și `redeem` în handler (P3-07), mutarea pe `BaseTest` (P3-05) |
| P1-11 | `PriceChart` | P1-08 | M3 | [ ] |
| P1-12 | `docs/amm.md` + slide-uri AMM | M3 | M4 | partial: rezolvarea și invariant tests după P3-07, slide-uri |

---

## Faza 0

### P1-01: Interfața, `MarketBase` și stub-uri ⚠️ URGENT

**De ce e urgent:** P2 nu poate face factory-ul fără `initialize`, P2 și P3 nu au fișierele de modul în care să lucreze, iar frontend-ul nu are ABI fără interfață. Țintă: **PR deschis în ziua 2**, aprobat la API review.

**Fișiere:**
- `src/interfaces/IPredictionMarket.sol`: copiat din `01-descriere-proiect.md` §7.1
- `src/market/MarketBase.sol`
- `src/market/MarketTrading.sol` (stub, al tău)
- `src/market/MarketLiquidity.sol` (stub, pe care apoi îl preia P2)
- `src/market/MarketResolution.sol` (stub, pe care apoi îl preia P3)
- `src/PredictionMarket.sol`

`MarketBase` importă `IOutcomeToken` (P2-01) și `IPriceFeed` (P3-01). Dacă nu sunt încă pe `main`, le creezi temporar (din `01` §7.2, respectiv funcțiile `decimals`, `latestRoundData`, `getRoundData` ale Chainlink), iar proprietarii le preiau.

**`MarketBase.sol`**, punct de plecare:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {IPredictionMarket} from "../interfaces/IPredictionMarket.sol";
import {IOutcomeToken} from "../interfaces/IOutcomeToken.sol";
import {IPriceFeed} from "../interfaces/IPriceFeed.sol";

// storage si modifiers comune pt trading, lichiditate si rezolvare
abstract contract MarketBase is Initializable, ReentrancyGuardTransient, IPredictionMarket {
    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;

    // shares blocate la prima depunere pe address(0), ca pool ul sa nu ajunga niciodata gol
    uint256 internal constant LOCKED_SHARES = 1000;

    // slot 0 pachetat 20 + 8 + 1 + 1 + 2 bytes
    IPriceFeed public feed;
    uint64 public expiry;
    State public state;
    uint8 public winningOutcome;
    uint16 public feeBps;

    IOutcomeToken public outcomeToken;
    uint256 public marketId;
    int256 public strike;

    // amm
    uint256 public reserveYes;
    uint256 public reserveNo;
    uint256 public collateral;

    // lp si comisioane, folosite de MarketLiquidity
    uint256 public totalShares;
    mapping(address => uint256) public shares;
    uint256 public accFeePerShare;
    mapping(address => uint256) internal feeDebt;
    mapping(address => uint256) internal claimable;

    // modifiers
    modifier beforeExpiry() {
        if (block.timestamp >= expiry) revert TradingClosed();
        _;
    }

    modifier inState(State s) {
        if (state != s) revert WrongState(state);
        _;
    }

    modifier validOutcome(uint8 outcome) {
        if (outcome > NO) revert InvalidOutcome();
        _;
    }

    modifier nonZero(uint256 amount) {
        if (amount == 0) revert ZeroAmount();
        _;
    }

    // init apelat din PredictionMarket.initialize
    function _initBase(
        uint256 _marketId,
        address _outcomeToken,
        address _feed,
        int256 _strike,
        uint64 _expiry,
        uint16 _feeBps
    ) internal onlyInitializing {
        marketId = _marketId;
        outcomeToken = IOutcomeToken(_outcomeToken);
        feed = IPriceFeed(_feed);
        strike = _strike;
        expiry = _expiry;
        feeBps = _feeBps;
        state = State.Open;
    }

    // implementate in MarketLiquidity
    // _addLiquidity e folosita si la init, _distributeFee la fiecare trade
    function _addLiquidity(address provider, uint256 amount) internal virtual returns (uint256);
    function _distributeFee(uint256 fee) internal virtual;

    // id ul de token pt outcome
    function _tokenId(uint8 outcome) internal view returns (uint256) {
        return marketId * 2 + outcome;
    }

    // trimit eth cu call, revert daca nu merge
    function _sendEth(address to, uint256 amount) internal {
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}
```

**Stub-urile.** Fiecare funcție din interfață care ține de un modul:
- funcțiile care modifică ceva fac `revert NotImplemented()`;
- view-urile întorc valori plauzibile, ca frontend-ul să aibă ce afișa;
- `_addLiquidity` e implementată simplu încă de acum (ca la prima depunere, cu `LOCKED_SHARES` blocate pe `address(0)`), ca `createMarket` să meargă din prima zi;
- în comentariile stub-urilor `buy` / `sell` / `quoteBuy` / `quoteSell` notezi regula `NoLiquidity` când `totalShares <= LOCKED_SHARES`, pentru P1-03;
- `_distributeFee` e goală: comisionul rămâne în contract până îl distribuie P2, deci tu poți face `buy` fără să aștepți lichiditatea.

**`MarketTrading.sol`** (al tău):

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// amm buy sell split merge, stub uri pana la P1-03 si P1-04
abstract contract MarketTrading is MarketBase {
    function buy(uint8, uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    function sell(uint8, uint256, uint256) external returns (uint256) {
        revert NotImplemented();
    }

    function split() external payable {
        revert NotImplemented();
    }

    function merge(uint256) external {
        revert NotImplemented();
    }

    // valori de proba pt frontend
    function quoteBuy(uint8, uint256 ethIn) external pure returns (uint256, uint256) {
        return (ethIn * 2, ethIn / 50);
    }

    function quoteSell(uint8, uint256 tokensIn) external pure returns (uint256, uint256) {
        return (tokensIn / 2, tokensIn / 100);
    }

    function priceYes() public pure returns (uint256) {
        return 5e17;
    }
}
```

**`MarketLiquidity.sol`** (stub, îl preia P2 în P2-04):

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// lichiditate si comisioane lp, stub uri pana la P2-04
abstract contract MarketLiquidity is MarketBase {
    // P2-04: revert SlippageExceeded daca shares primite < minShares
    function addLiquidity(uint256) external payable returns (uint256) {
        revert NotImplemented();
    }

    // P2-04: revert SlippageExceeded daca eth primit < minEthOut, dupa rezolvare minEthOut e 0
    function removeLiquidity(uint256, uint256) external {
        revert NotImplemented();
    }

    function claimFees() external returns (uint256) {
        revert NotImplemented();
    }

    function pendingFees(address) external pure returns (uint256) {
        return 0;
    }

    // stub bun pt prima depunere
    // blochez LOCKED_SHARES pe address(0), creatorul primeste restul
    function _addLiquidity(address provider, uint256 amount) internal override returns (uint256) {
        if (amount <= LOCKED_SHARES) revert InsufficientShares();
        uint256 minted = amount - LOCKED_SHARES;
        reserveYes += amount;
        reserveNo += amount;
        collateral += amount;
        totalShares += amount;
        shares[address(0)] += LOCKED_SHARES;
        shares[provider] += minted;
        emit LiquidityAdded(provider, amount, minted);
        return minted;
    }

    // stub, comisionul ramane in contract pana la P2-04
    function _distributeFee(uint256) internal override {}
}
```

**`MarketResolution.sol`** (stub, îl preia P3 în P3-07): `resolve`, `cancel`, `redeem` cu `revert NotImplemented()`, la fel ca mai sus. Le spui lui P2 și P3 când stub-urile sunt pe `main`, ca să le preia.

**`PredictionMarket.sol`:**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketTrading} from "./market/MarketTrading.sol";
import {MarketLiquidity} from "./market/MarketLiquidity.sol";
import {MarketResolution} from "./market/MarketResolution.sol";

// contractul final, implementarea clonata de factory
contract PredictionMarket is MarketTrading, MarketLiquidity, MarketResolution {
    // blochez implementarea, doar clonele se initializeaza
    constructor() {
        _disableInitializers();
    }

    function initialize(
        uint256 _marketId,
        address _outcomeToken,
        address _feed,
        int256 _strike,
        uint64 _expiry,
        uint16 _feeBps,
        address creator
    ) external payable initializer {
        if (msg.value == 0) revert ZeroAmount();
        _initBase(_marketId, _outcomeToken, _feed, _strike, _expiry, _feeBps);
        _addLiquidity(creator, msg.value);
    }
}
```

`_addLiquidity` și `_distributeFee` sunt declarate în `MarketBase` și implementate doar în `MarketLiquidity`, deci `PredictionMarket` nu trebuie să le facă `override`. Ordinea de moștenire (`MarketTrading, MarketLiquidity, MarketResolution`) dă liniarizarea C3; o explici la prezentare.

**Gata când:**
- [x] `forge build` trece cu toate cele trei module stub;
- [x] `forge inspect PredictionMarket storageLayout` arată că `feed`, `expiry`, `state`, `winningOutcome`, `feeBps` sunt în slot 0;
- [x] PR-ul `[API] P1-01` e aprobat de P2 și P3. **Din acest moment API-ul e fixat.**

---

### P1-02: Librăria `AMMMath` + teste

Nu depinde de nimic, deci o începi în paralel cu P1-01 sau imediat după. Conține și calculele de lichiditate, pe care P2 le folosește în `MarketLiquidity` (P2-04), deci fă-le întâi pe acelea dacă P2 te întreabă.

**Fișiere:** `src/libraries/AMMMath.sol`, `test/AMMMath.t.sol`

Toate funcțiile sunt `internal pure`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

// formulele amm cu produs constant, toate rotunjirile in favoarea pool ului
library AMMMath {
    uint256 internal constant BPS = 10_000;

    // comisionul dintr o suma, rotunjit in sus ca sa nu pierd praf la LP uri
    function fee(uint256 amount, uint16 feeBps) internal pure returns (uint256) {
        return Math.mulDiv(amount, feeBps, BPS, Math.Rounding.Ceil);
    }

    // cate actiuni primeste cumparatorul pt x eth net
    // rezerva noua rotunjita in sus, deci out rotunjit in jos
    function calcBuy(uint256 x, uint256 rBuy, uint256 rOther) internal pure returns (uint256) {
        uint256 newRBuy = Math.mulDiv(rBuy, rOther, rOther + x, Math.Rounding.Ceil);
        return rBuy + x - newRBuy;
    }

    // cat eth brut primeste vanzatorul pt a actiuni
    // r^2 - r(rSell + rOther + a) + a*rOther = 0, iau radacina mica
    // d >= (rOther - a)^2 >= 0, deci nu fac underflow
    function calcSell(uint256 a, uint256 rSell, uint256 rOther) internal pure returns (uint256) {
        uint256 b = rSell + rOther + a;
        uint256 d = b * b - 4 * a * rOther;
        // sqrt rotunjit in sus ca r sa iasa rotunjit in jos
        return (b - Math.sqrt(d, Math.Rounding.Ceil)) / 2;
    }

    // pretul DA scalat 1e18
    function priceYes(uint256 rYes, uint256 rNo) internal pure returns (uint256) {
        return Math.mulDiv(rNo, 1e18, rYes + rNo);
    }

    // adaug x eth fara sa schimb pretul, 01 sectiunea 6.6
    // ce intra in pool rotunjesc in sus, shares urile in jos
    function calcAddLiquidity(uint256 x, uint256 rYes, uint256 rNo, uint256 total)
        internal
        pure
        returns (uint256 addYes, uint256 addNo, uint256 minted)
    {
        uint256 max = rYes > rNo ? rYes : rNo;
        addYes = Math.mulDiv(x, rYes, max, Math.Rounding.Ceil);
        addNo = Math.mulDiv(x, rNo, max, Math.Rounding.Ceil);
        minted = Math.mulDiv(x, total, max);
    }

    // partea din rezerve pt s shares, rotunjita in jos
    function calcRemoveLiquidity(uint256 s, uint256 rYes, uint256 rNo, uint256 total)
        internal
        pure
        returns (uint256 outYes, uint256 outNo)
    {
        outYes = Math.mulDiv(rYes, s, total);
        outNo = Math.mulDiv(rNo, s, total);
    }
}
```

**Teste (`AMMMath.t.sol`):**

Testele trebuie să apeleze funcțiile `internal` ale librăriei, deci faci un mic contract „harness” în test, care le expune ca `external`.

Unit tests, pe exemplul din `01-descriere-proiect.md` §4:
- `calcBuy(0.98e18, 10e18, 10e18)` ≈ `1.8725e18` (toleranță cu `assertApproxEqAbs`);
- `calcSell(1.872531876138435e18, 9.107468123861565e18, 10.98e18)` ≈ `0.98e18`;
- `priceYes(10e18, 10e18) == 0.5e18`;
- `calcAddLiquidity` pe rezervele (9.1075, 10.98) cu 2 ETH → `addYes ≈ 1.6589`, `addNo = 2`, shares ≈ 1.8215;
- `calcRemoveLiquidity` cu toate shares-urile → exact rezervele.

Fuzz tests (`bound()` pe intrări între `1e15` și `1e24`):
- `calcBuy(x, r1, r2) < r1 + x` și produsul nou ≥ produsul vechi;
- `calcSell(a, r1, r2) < r2` (pool-ul poate plăti mereu);
- **buy apoi sell nu aduce profit:** `calcSell(calcBuy(x, r1, r2), r1 + x - out, r2 + x) <= x`;
- `priceYes` e mereu între 0 și 1e18;
- `calcAddLiquidity` nu schimbă prețul (în limita rotunjirii) și `addYes, addNo <= x`.

**Gata când:** toate testele trec, inclusiv cu `forge test --match-path test/AMMMath.t.sol --fuzz-runs 10000`. **Anunță-l pe P2** (are nevoie de calculele de lichiditate).

---

## Faza 1

### P1-03: `buy`, `sell`, `quoteBuy`, `quoteSell`, `priceYes`

**Depinde de:** P1-02 și P2-01 (ai nevoie de `OutcomeToken` real pentru mint/burn).

**Fișier:** `src/market/MarketTrading.sol`

Algoritmul pentru `buy(outcome, minTokensOut)`, cu modifiers `nonReentrant inState(State.Open) beforeExpiry validOutcome(outcome) nonZero(msg.value)`:
1. `if (totalShares <= LOCKED_SHARES) revert NoLiquidity();` (rămân doar shares-urile blocate, `01` §6.6). La fel în `sell`, `quoteBuy`, `quoteSell`.
2. `f = AMMMath.fee(msg.value, feeBps)`, `x = msg.value - f`.
3. `(rO, rA)` = rezerva outcome-ului cumpărat și cealaltă.
4. `out = AMMMath.calcBuy(x, rO, rA)`, apoi `if (out < minTokensOut) revert SlippageExceeded(out, minTokensOut);`
5. **Effects:** actualizezi rezervele (`rO + x - out`, `rA + x`), `collateral += x`, `_distributeFee(f)`.
6. **Interactions:** `outcomeToken.mint(msg.sender, _tokenId(outcome), out)`. Mint-ul apelează `onERC1155Received` dacă destinatarul e contract, deci starea trebuie actualizată **înainte**.
7. `emit Bought(msg.sender, outcome, msg.value, f, out, priceYes())`.

Algoritmul pentru `sell(outcome, tokensIn, minEthOut)`:
1. `r = AMMMath.calcSell(tokensIn, rO, rA)`, `f = fee(r)`, `ethOut = r - f`, apoi verificarea de slippage.
2. **Effects:** `rO + tokensIn - r`, `rA - r`, `collateral -= r`, `_distributeFee(f)`.
3. **Interactions:** `outcomeToken.burn(msg.sender, id, tokensIn)`, apoi `_sendEth(msg.sender, ethOut)`.
4. `emit Sold(...)`.

`quoteBuy` / `quoteSell` fac aceleași calcule, dar `view`, fără să modifice nimic. Frontend-ul (`TradePanel`, P1-07) le folosește pentru preview și pentru calculul de slippage.

`_distributeFee(f)` e implementată de P2 în `MarketLiquidity` (`accFeePerShare += f * 1e18 / totalShares`). Tu doar o apelezi. Până o face P2, stub-ul e gol și comisionul rămâne în contract, deci testele tale merg oricum.

**Teste minime** (în `MarketTrading.t.sol`, cu un `setUp` propriu până e gata `BaseTest`):
- buy cu 1 ETH pe pool 10/10 → ~1.8725 DA, event emis, preț ~54.7%;
- buy după `expiry` → `TradingClosed`; outcome 2 → `InvalidOutcome`; `minTokensOut` prea mare → `SlippageExceeded`;
- sell imediat după buy → primești ~0.9604 ETH;
- balanța ETH a contractului == `collateral` + comisioane.

**Gata când:** testele trec, PR aprobat. Anunță-i pe P2 (poate testa comisioanele din trade-uri reale) și pe P3 (poate scrie testele de reentrancy pe `buy`).

---

### P1-04: `split` și `merge`

**Fișier:** `MarketTrading.sol`

- `split()` payable, `nonZero(msg.value)`, `inState(Open)`, `beforeExpiry`: `collateral += v`, apoi mint `v` DA și `v` NU, apoi `emit Split`.
- `merge(amount)`, `inState(Open)`: burn `amount` DA și `amount` NU, `collateral -= amount`, `_sendEth`, `emit Merged`.

**Teste:** split + merge întorc exact suma; merge fără tokenuri → revert (OZ `ERC1155InsufficientBalance`); merge după rezolvare → `WrongState` (după P3-07; până atunci setezi starea cu `vm.store` sau lași testul pentru P1-05).

---

### P1-05: Teste complete pentru trading

**Depinde de:** P3-05 (`BaseTest.sol`). După ce e gata, muți testele tale pe `BaseTest`.

**De verificat:**
- [ ] fiecare event din trading e emis cu argumentele corecte (`vm.expectEmit`);
- [ ] fiecare eroare custom din trading e atinsă cel puțin o dată;
- [ ] cazuri limită: sume foarte mici (1 wei), foarte mari, pool foarte dezechilibrat (preț 99%);
- [ ] după `_resolveWith` din `BaseTest`, `buy`, `sell`, `split` dau `WrongState`;
- [ ] `forge coverage --match-path "test/MarketTrading*"` peste 90% pe `MarketTrading.sol` și `AMMMath.sol`.

`.gas-snapshot` e al lui P2 (P2-10); nu îl comiți din PR-urile tale, ca să nu apară conflicte.

---

### P1-06: Lista piețelor: `MarketList`, `MarketCard`, `useMarkets`, `format.js`

**Depinde de:** P3-04 (`lib/contracts.js`). Până atunci, poți face componentele cu date fictive.

**Fișiere:** `hooks/useMarkets.js`, `components/MarketList.jsx`, `components/MarketCard.jsx`, `lib/format.js`

**Date pentru fiecare piață:**
- adresele: `factory.marketCount()`, apoi `factory.getMarkets(0, count)`;
- de pe fiecare piață: `feed()`, `strike()`, `expiry()`, `state()`, `priceYes()`, `reserveYes()`, `reserveNo()`, `collateral()`, `marketId()`;
- metadata: `token.metadataCid(marketId)` → `fetchMetadata(cid)` din `lib/ipfs.js` (până face P2 fișierul în P2-07, afișezi un titlu generat: „ETH/USD ≥ 3500 $”).

**Citiri consistente**, ca la lab 7:
- iei un `blockNumber` o dată;
- apoi toate citirile cu `{ blockTag: blockNumber }`, în paralel cu `Promise.all`.

**Card:**
- titlu, activ, strike (convertit cu `ethers.formatUnits(strike, 8)`);
- timp rămas (sau „Expirată” / „Rezolvată: DA”);
- bară de probabilitate DA/NU, lichiditatea totală (`collateral`).

**Filtre:** Active / Expirate (de rezolvat) / Rezolvate.

**`lib/format.js`**: funcțiile de formatare folosite de toată lumea: ETH cu 4 zecimale, procente cu o zecimală, adresă scurtată (`0x1234…abcd`), date locale + UTC, timp rămas. Anunță echipa când e pe `main`.

---

## Faza 2

### P1-07: Pagina pieței și `TradePanel`

**Depinde de:** P1-06, P3-06 (`useTx`) și P2-06 (`GasInfo`). Folosești `useTx`, `GasInfo` și `lib/contracts.js`, nu scrii altele. Fă **întâi layout-ul `MarketPage`** și pune-l pe `main`: P2 și P3 își montează panourile în el.

**`MarketPage`:**
- antet cu întrebarea, descrierea, strike-ul, expirarea (data locală + UTC) și starea;
- probabilitatea DA/NU mare, vizibil;
- coloane cu `TradePanel` (al tău), `PositionPanel` (P3-09), `LiquidityPanel` (P2-09), `ActivityFeed` (P1-08), `PriceChart` (P1-11). Panourile încă nefăcute le pui ca placeholder, cu props-urile stabilite cu P2 și P3 (de ex. `{ market, account, refresh }`).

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

### P1-08: Events: live și istoric (cerință opțională: Observer)

**Fișiere:** `hooks/useMarket.js`, `components/ActivityFeed.jsx`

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
- [ ] events `MarketResolved` / `MarketCancelled` → actualizezi starea pieței imediat (le folosește și `PositionPanel` al lui P3);
- [ ] expui din hook lista de puncte `{ blockNumber, timestamp, priceYes }`, pentru `PriceChart` (P1-11).

---

### P1-09: Integrare

**Depinde de:** P2-08 (`DeployLocal` v1 cu piețe demo).

- Rulezi împreună cu P2 și P3 fluxul complet din frontend (P3-11 conduce testarea).
- Rezolvi bug-urile din contractele și componentele tale, prioritar față de orice altceva.
- Faci review la PR-urile P2-09 și P3-09: verifici că panourile se integrează corect în `MarketPage` și că `LiquidityPanel` nu schimbă prețul afișat.

---

## Faza 3

### P1-10: Invariant tests

**Depinde de:** P1-03, P1-04, P2-04 și P3-07 (sistemul complet: trading, lichiditate, rezolvare).

**Fișiere:** `test/invariant/Handler.sol`, `test/invariant/Invariant.t.sol`

- **Handler-ul** expune acțiuni cu intrări mărginite (`bound`): `buy`, `sell`, `split`, `merge`, `addLiquidity`, `removeLiquidity`, `claimFees`, `warpAndResolve`, `redeem`. Fiecare acțiune alege un utilizator dintr-o listă fixă (`vm.prank`). Acțiunile pe lichiditate și rezolvare sunt pe modulele lui P2 și P3, deci cere-le review.
- Ține „ghost variables”: ETH total depus, ETH total retras.
- În `setUp` (pe `BaseTest`): `targetContract(address(handler))`.

**Invarianții** (din `01-descriere-proiect.md` §6.2):

```solidity
// fiecare outcome e garantat complet de collateral
function invariant_CollateralBacksYes() public view {
    assertEq(market.reserveYes() + token.totalSupply(yesId), market.collateral());
}
function invariant_CollateralBacksNo() public view { /* la fel pt NU */ }

// contractul are mereu destui bani
function invariant_Solvent() public view {
    assertGe(address(market).balance, market.collateral());
}
```

Invarianții `CollateralBacksYes` / `CollateralBacksNo` sunt valabili amândoi doar cât piața e `Open`. După rezolvare, `redeem` arde și tokenurile pierzătoare fără plată, deci rămâne valabil doar invariantul pentru outcome-ul câștigător. Verifică-i condiționat de `market.state()`. `invariant_Solvent` e valabil mereu. Ca invariant suplimentar: `ETH depus - ETH retras == balanța contractului`.

**Gata când:** `forge test --match-path "test/invariant/*"` trece cu `runs = 256`, `depth = 50` (setările din `foundry.toml`).

---

### P1-11: `PriceChart`

**Depinde de:** P1-08 (punctele de preț din `useMarket`).

- probabilitatea DA în timp, din câmpul `newPriceYes` al events `Bought` / `Sold` (`queryFilter`) și live;
- poți folosi `recharts` (`npm install recharts`). Anunță-l pe P3 înainte să adaugi dependința (`package.json` e al lui);
- linie la 50% ca referință și tooltip cu prețul și ora.

---

## Faza 4

### P1-12: Documentație și prezentare

- `docs/amm.md`:
  - formulele de cumpărare și vânzare explicate pe exemplul din `01` §4;
  - de ce rotunjirile sunt în favoarea pool-ului;
  - cum interacționează trading-ul cu modulele de lichiditate și rezolvare (moștenirea pe 3 module, liniarizarea C3);
  - rezultatele invariant tests și ale fuzz tests.
- 2-3 slide-uri despre AMM și despre events în frontend.
- Bifezi task-urile din tabelul de sus.

---

## Comenzi utile

```bash
forge test --match-path test/AMMMath.t.sol -vv
forge test --match-test test_BuyYes -vvvv          # trace complet pt debug
forge test --match-path test/AMMMath.t.sol --fuzz-runs 10000
forge test --match-path "test/invariant/*" -vv
forge coverage --report summary
forge inspect PredictionMarket storageLayout
cd ../frontend && npm run dev                       # http://localhost:5173
```
