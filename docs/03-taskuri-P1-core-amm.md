# 03. Task-uri P1: Core AMM

> **Rol:** inima pieței: interfața și baza comună, librăria `AMMMath`, tranzacționarea, lichiditatea și comisioanele, invariant tests.
> **Fișierele tale:** `IPredictionMarket.sol`, `MarketBase.sol`, `MarketTrading.sol`, `PredictionMarket.sol`, `AMMMath.sol`, `test/AMMMath.t.sol`, `test/MarketTrading.t.sol`, `test/invariant/*`; din Faza 3, `frontend/src/components/LiquidityPanel.jsx` și `PriceChart.jsx`.
> **Referințe:** formulele sunt în `01-descriere-proiect.md` §6, API-ul în §7.

## Ordinea pe scurt

```
Faza 0:  P1-01 (URGENT, blochează pe toți)  →  P1-02 (în paralel cu P2-01)
Faza 1:  P1-03  →  P1-04  →  P1-05  →  P1-06
Faza 2:  P1-07
Faza 3:  P1-08  →  P1-09
Faza 4:  P1-10
```

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P1-01 | Interfață + `MarketBase` + stub-uri | (nimic) | P2-02, P2-03, P2-05, P3-03 | [ ] |
| P1-02 | `AMMMath` + teste | (nimic) | P1-03, P1-05 | [ ] |
| P1-03 | `buy` / `sell` / quote / preț | P1-02, P2-01 | P1-05, P2-07, P3-07 | [ ] |
| P1-04 | `split` / `merge` | P1-01, P2-01 | P2-07 | [ ] |
| P1-05 | Lichiditate + comisioane | P1-03 | P2-07, P1-08 | [ ] |
| P1-06 | Teste complete pentru trading | P2-04 | M1 | [ ] |
| P1-07 | Integrare + review | P2-07 | M2 | [ ] |
| P1-08 | Invariant tests | P1-05, P2-05 | M3 | [ ] |
| P1-09 | Frontend: lichiditate + grafic | P3-07, P3-08 | M3 | [ ] |
| P1-10 | Documentație AMM + slide-uri | M3 | M4 | [ ] |

---

## Faza 0

### P1-01: Interfața, `MarketBase` și stub-uri ⚠️ URGENT

**De ce e urgent:** P2 nu poate face factory-ul fără `initialize`, iar P3 nu are ABI fără interfață. Țintă: **PR deschis în ziua 2**, aprobat la API review.

**Fișiere:**
- `src/interfaces/IPredictionMarket.sol`: copiat din `01-descriere-proiect.md` §7.1
- `src/market/MarketBase.sol`
- `src/market/MarketTrading.sol` (stub)
- `src/market/MarketResolution.sol` (stub, pe care apoi îl preia P2)
- `src/PredictionMarket.sol`

**`MarketBase.sol`**, punct de plecare:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Initializable} from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {IPredictionMarket} from "../interfaces/IPredictionMarket.sol";
import {IOutcomeToken} from "../interfaces/IOutcomeToken.sol";
import {IPriceFeed} from "../interfaces/IPriceFeed.sol";

// storage si modifiers comune pt trading si rezolvare
abstract contract MarketBase is Initializable, ReentrancyGuardTransient, IPredictionMarket {
    uint8 internal constant YES = 0;
    uint8 internal constant NO = 1;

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

    // lp si comisioane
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

    // implementata in MarketTrading, folosita si la init
    function _addLiquidity(address provider, uint256 amount) internal virtual returns (uint256);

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

**`MarketTrading.sol`**, cu stub-uri. Fiecare funcție din interfață care ține de trading:
- funcțiile care modifică ceva fac `revert NotImplemented()`;
- view-urile întorc valori plauzibile, ca frontend-ul să aibă ce afișa;
- `_addLiquidity` e implementată simplu încă de acum (ca la prima depunere), ca `createMarket` să meargă din prima zi.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// amm buy sell lichiditate, stub uri pana la P1-03..05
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

    function addLiquidity() external payable returns (uint256) {
        revert NotImplemented();
    }

    function removeLiquidity(uint256) external {
        revert NotImplemented();
    }

    function claimFees() external returns (uint256) {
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

    function pendingFees(address) external pure returns (uint256) {
        return 0;
    }

    // stub bun pt prima depunere
    function _addLiquidity(address provider, uint256 amount) internal override returns (uint256) {
        reserveYes += amount;
        reserveNo += amount;
        collateral += amount;
        totalShares += amount;
        shares[provider] += amount;
        emit LiquidityAdded(provider, amount, amount);
        return amount;
    }
}
```

`MarketResolution.sol` se face la fel: `resolve`, `cancel`, `redeem` cu `revert NotImplemented()`. Îi spui lui P2 când e pe `main`, ca să-l preia.

**`PredictionMarket.sol`:**

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketTrading} from "./market/MarketTrading.sol";
import {MarketResolution} from "./market/MarketResolution.sol";

// contractul final, implementarea clonata de factory
contract PredictionMarket is MarketTrading, MarketResolution {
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

**Gata când:**
- [ ] `forge build` trece (cu `IOutcomeToken` de la P2-01; dacă nu e gata, creezi temporar interfața din §7.2, pe care P2 o preia);
- [ ] `forge inspect PredictionMarket storageLayout` arată că `feed`, `expiry`, `state`, `winningOutcome`, `feeBps` sunt în slot 0;
- [ ] PR-ul `[API] P1-01` e aprobat de P2 și P3. **Din acest moment API-ul e fixat.**

---

### P1-02: Librăria `AMMMath` + teste

Nu depinde de nimic, deci o începi în paralel cu P1-01 sau imediat după.

**Fișiere:** `src/libraries/AMMMath.sol`, `test/AMMMath.t.sol`

Toate funcțiile sunt `internal pure`:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

// formulele amm cu produs constant, toate rotunjirile in favoarea pool ului
library AMMMath {
    uint256 internal constant BPS = 10_000;

    // comisionul dintr o suma
    function fee(uint256 amount, uint16 feeBps) internal pure returns (uint256) {
        return amount * feeBps / BPS;
    }

    // cate actiuni primeste cumparatorul pt x eth net
    function calcBuy(uint256 x, uint256 rBuy, uint256 rOther) internal pure returns (uint256) {
        uint256 newRBuy = Math.ceilDiv(rBuy * rOther, rOther + x);
        return rBuy + x - newRBuy;
    }

    // cat eth brut primeste vanzatorul pt a actiuni
    // r^2 - r(rSell + rOther + a) + a*rOther = 0, iau radacina mica
    function calcSell(uint256 a, uint256 rSell, uint256 rOther) internal pure returns (uint256) {
        uint256 b = rSell + rOther + a;
        uint256 d = b * b - 4 * a * rOther;
        // sqrt rotunjit in sus ca r sa iasa rotunjit in jos
        return (b - Math.sqrt(d, Math.Rounding.Ceil)) / 2;
    }

    // pretul DA scalat 1e18
    function priceYes(uint256 rYes, uint256 rNo) internal pure returns (uint256) {
        return rNo * 1e18 / (rYes + rNo);
    }

    // TODO calcAddLiquidity(x, rYes, rNo, totalShares) -> (addYes, addNo, sharesMinted)
    // TODO calcRemoveLiquidity(s, rYes, rNo, totalShares) -> (outYes, outNo)
}
```

**Teste (`AMMMath.t.sol`):**

Testele trebuie să apeleze funcțiile `internal` ale librăriei, deci faci un mic contract „harness” în test, care le expune ca `external`.

Unit tests, pe exemplul din `01-descriere-proiect.md` §4:
- `calcBuy(0.98e18, 10e18, 10e18)` ≈ `1.8725e18` (toleranță cu `assertApproxEqAbs`);
- `calcSell(1.872531876138435e18, 9.107468123861565e18, 10.98e18)` ≈ `0.98e18`;
- `priceYes(10e18, 10e18) == 0.5e18`;
- adăugare de lichiditate pe rezervele (9.1075, 10.98) cu 2 ETH → `addYes ≈ 1.6589`, `addNo = 2`, shares ≈ 1.8215.

Fuzz tests (`bound()` pe intrări între `1e15` și `1e24`):
- `calcBuy(x, r1, r2) < r1 + x` și produsul nou ≥ produsul vechi;
- `calcSell(a, r1, r2) < r2` (pool-ul poate plăti mereu);
- **buy apoi sell nu aduce profit:** `calcSell(calcBuy(x, r1, r2), r1 + x - out, r2 + x) <= x`;
- `priceYes` e mereu între 0 și 1e18.

**Gata când:** toate testele trec, inclusiv cu `forge test --match-path test/AMMMath.t.sol --fuzz-runs 10000`.

---

## Faza 1

### P1-03: `buy`, `sell`, `quoteBuy`, `quoteSell`, `priceYes`

**Depinde de:** P1-02 și P2-01 (ai nevoie de `OutcomeToken` real pentru mint/burn).

**Fișier:** `src/market/MarketTrading.sol`

Algoritmul pentru `buy(outcome, minTokensOut)`, cu modifiers `nonReentrant inState(State.Open) beforeExpiry validOutcome(outcome) nonZero(msg.value)`:
1. `if (totalShares == 0) revert NoLiquidity();`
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

`quoteBuy` / `quoteSell` fac aceleași calcule, dar `view`, fără să modifice nimic. Frontend-ul le folosește pentru preview și pentru calculul de slippage.

`_distributeFee(f)` e funcția `private`: `accFeePerShare += f * 1e18 / totalShares`.

**Teste minime** (în `MarketTrading.t.sol`, cu un `setUp` propriu până e gata `BaseTest`):
- buy cu 1 ETH pe pool 10/10 → ~1.8725 DA, event emis, preț ~54.7%;
- buy după `expiry` → `TradingClosed`; outcome 2 → `InvalidOutcome`; `minTokensOut` prea mare → `SlippageExceeded`;
- sell imediat după buy → primești ~0.9604 ETH;
- balanța ETH a contractului == `collateral` + comisioane.

**Gata când:** testele trec, PR aprobat. Anunță-i pe P3 (are date reale în `TradePanel`) și pe P2.

---

### P1-04: `split` și `merge`

**Fișier:** `MarketTrading.sol`

- `split()` payable, `nonZero(msg.value)`, `inState(Open)`, `beforeExpiry`: `collateral += v`, apoi mint `v` DA și `v` NU, apoi `emit Split`.
- `merge(amount)`, `inState(Open)`: burn `amount` DA și `amount` NU, `collateral -= amount`, `_sendEth`, `emit Merged`.

**Teste:** split + merge întorc exact suma; merge fără tokenuri → revert (OZ `ERC1155InsufficientBalance`); merge după rezolvare → `WrongState`.

---

### P1-05: Lichiditate și comisioane

**Depinde de:** P1-03 (comisioanele vin din trade-uri).

**Fișier:** `MarketTrading.sol`, plus `calcAddLiquidity` / `calcRemoveLiquidity` în `AMMMath`.

**`_settleFees(address u)`** (`private`), apelată **înainte de orice schimbare** a `shares[u]`:

```solidity
// mut comisioanele acumulate in claimable
function _settleFees(address u) private {
    uint256 accrued = shares[u] * accFeePerShare / 1e18;
    claimable[u] += accrued - feeDebt[u];
}
// dupa ce schimbi shares[u]:
// feeDebt[u] = shares[u] * accFeePerShare / 1e18;
```

**`_addLiquidity(provider, x)`**, care înlocuiește stub-ul:
- dacă `totalShares == 0`: rezervele devin `x / x`, iar `shares = x`;
- altfel: `calcAddLiquidity` (§6.6), mint pentru `sendYes` / `sendNo` către provider dacă sunt > 0;
- `collateral += x`, `_settleFees`, actualizare shares și `feeDebt`, `emit LiquidityAdded`.

**`addLiquidity()`** payable: `nonReentrant inState(Open) beforeExpiry nonZero(msg.value)` → `_addLiquidity(msg.sender, msg.value)`.

**`removeLiquidity(s)`**, `nonReentrant`:
- `if (s > shares[msg.sender]) revert InsufficientShares();`
- `_settleFees`, scazi shares, actualizezi `feeDebt`;
- `outYes`, `outNo` proporțional, apoi scazi din rezerve;
- dacă `state == Open`: `m = min(outYes, outNo)`, `collateral -= m`, mint pentru `outYes - m` / `outNo - m`, `_sendEth(m)`;
- altfel: mint `outYes` și `outNo` (LP-ul face apoi `redeem`);
- `emit LiquidityRemoved`.

**`claimFees()`**, `nonReentrant`: `_settleFees`, `amount = claimable[u]`, `claimable[u] = 0`, actualizezi `feeDebt`, `_sendEth`, `emit FeesClaimed`. Merge în orice stare.

**`pendingFees(u)`** view: `claimable[u] + shares[u] * accFeePerShare / 1e18 - feeDebt[u]`.

**Teste:**
- adăugarea de lichiditate nu schimbă `priceYes()`;
- doi LP cu 50/50 shares primesc comisioane egale; un LP intrat după un trade nu primește nimic din comisionul acelui trade;
- `removeLiquidity` totală → LP-ul primește ETH + tokenuri, iar suma lor e consistentă cu ce a depus ± câștig/pierdere din trade-uri;
- `claimFees` de două ori → a doua oară 0.

---

### P1-06: Teste complete pentru trading

**Depinde de:** P2-04 (`BaseTest.sol`). După ce e gata, muți testele tale pe `BaseTest`.

**De verificat:**
- [ ] fiecare event e emis cu argumentele corecte (`vm.expectEmit`);
- [ ] fiecare eroare custom e atinsă cel puțin o dată;
- [ ] cazuri limită: sume foarte mici (1 wei), foarte mari, pool foarte dezechilibrat (preț 99%);
- [ ] `forge coverage --match-path "test/MarketTrading*"` peste 90% pe `MarketTrading.sol` și `AMMMath.sol`;
- [ ] `forge snapshot`, cu `.gas-snapshot` comis.

---

## Faza 2

### P1-07: Integrare

**Depinde de:** P2-07 (`DeployLocal` v1 cu piețe demo).

- Rulezi împreună cu P2 și P3 fluxul complet din frontend.
- Rezolvi bug-urile din contractele tale, prioritar față de orice altceva.
- Faci review la PR-urile P2-05 și P3-07 / P3-09: verifici că frontend-ul calculează slippage-ul corect din `quoteBuy` / `quoteSell`.

---

## Faza 3

### P1-08: Invariant tests

**Depinde de:** P1-05 și P2-05 (sistemul complet, inclusiv rezolvarea).

**Fișiere:** `test/invariant/Handler.sol`, `test/invariant/Invariant.t.sol`

- **Handler-ul** expune acțiuni cu intrări mărginite (`bound`): `buy`, `sell`, `split`, `merge`, `addLiquidity`, `removeLiquidity`, `claimFees`, `warpAndResolve`, `redeem`. Fiecare acțiune alege un utilizator dintr-o listă fixă (`vm.prank`).
- Ține „ghost variables”: ETH total depus, ETH total retras.
- În `setUp`: `targetContract(address(handler))`.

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

### P1-09: Frontend: `LiquidityPanel` și `PriceChart`

**Depinde de:** P3-07 (pagina pieței există) și P3-08 (hook-ul de events). Folosești `useTx` și `lib/gas.js` ale lui P3, nu scrii altele.

- **`LiquidityPanel`:**
  - adăugare / retragere lichiditate, cu estimare de gaz;
  - shares-urile tale și procentul din pool;
  - `pendingFees`, plus buton `claimFees`.
- **`PriceChart`:**
  - probabilitatea DA în timp, din câmpul `newPriceYes` al events `Bought` / `Sold` (`queryFilter`) și live;
  - poți folosi `recharts` (`npm install recharts`). Anunță-l pe P3 înainte să adaugi dependința.

---

## Faza 4

### P1-10: Documentație și prezentare

- `docs/amm.md`:
  - formulele explicate pe exemplu;
  - de ce rotunjirile sunt în favoarea pool-ului;
  - cum funcționează acumulatorul de comisioane;
  - rezultatele invariant tests.
- 2-3 slide-uri despre AMM pentru prezentare.
- Bifezi task-urile din tabelul de sus.

---

## Comenzi utile

```bash
forge test --match-path test/AMMMath.t.sol -vv
forge test --match-test test_BuyYes -vvvv          # trace complet pt debug
forge test --match-path test/AMMMath.t.sol --fuzz-runs 10000
forge coverage --report summary
forge inspect PredictionMarket storageLayout
forge snapshot
```