# 05. Task-uri P3: Oracol, rezolvare și tranzacții

> **Rol:** oracolul Chainlink și rezolvarea pieței (resolve, cancel, redeem), setup-ul comun de teste, testele de securitate și fork test, deploy-ul pe Sepolia; în frontend, structura aplicației, wallet-ul, conectarea la contracte, pozițiile utilizatorului și panoul de demo.
> **Cerința opțională de frontend pe care o deții:** **Starea tranzacțiilor** (`useTx` + `lib/errors.js` + `TxStatus`, folosite de toți).
> **Fișierele tale:** `src/interfaces/IPriceFeed.sol`, `src/market/MarketResolution.sol` (după ce P1 face stub-ul), `test/mocks/MockPriceFeed.sol`, `test/Setup.t.sol`, `test/utils/BaseTest.sol`, `test/attackers/*`, `test/MarketResolution.t.sol`, `test/Security.t.sol`, `test/Fork.t.sol`, `script/Deploy.s.sol`, `deployments/11155111.json`, `scripts/sync-frontend.sh`; în `frontend/`: structura (`App.jsx`, `main.jsx`, `package.json`, `vite.config.js`, CSS global), `config/networks.js`, `lib/contracts.js`, `lib/errors.js`, `lib/oracle.js`, `hooks/useWallet.js`, `hooks/useTx.js`, `components/Header.jsx`, `TxStatus.jsx`, `PositionPanel.jsx`, `DemoPanel.jsx`; `docs/deploy.md`, `docs/demo.md`, `docs/img/`.
> **Referințe:** `01-descriere-proiect.md` §6.8-§6.9 (rezolvare), §7 (API), §8 (frontend), §10 (deploy), §12 (securitate). Organizarea în [`02-organizare-taskuri.md`](02-organizare-taskuri.md).

## Ordinea pe scurt

```
Faza 0:  P3-01 (URGENT, ziua 1-2)  →  P3-02  →  P3-03  →  P3-04 (URGENT + BLOCANT, toți folosesc contracts.js)
Faza 1:  P3-06 (BLOCANT, toate panourile îl folosesc)  →  P3-05 (imediat după factory)  →  P3-07  →  P3-08
Faza 2:  P3-09  →  P3-10  →  P3-11
Faza 3:  P3-12  →  P3-13
Faza 4:  P3-14
```

P3-05 (`BaseTest`) depinde de factory (P2-02), deci îl faci imediat ce P2-02 e pe `main`, chiar dacă ești la jumătatea lui P3-06. P1 și P2 îl așteaptă pentru testele complete.

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P3-01 | ⚠️ `IPriceFeed` + `MockPriceFeed` | (nimic) | P2-03, P3-05 | [x] |
| P3-02 | Structura frontend + `config/networks.js` | (nimic) | P3-03, P3-04 | [x] |
| P3-03 | `useWallet` + `Header` | P3-02 | P2-06, P3-06 | [x] |
| P3-04 | ⚠️ 🔒 `sync-frontend.sh` + `lib/contracts.js` | P3-02, P1-01, P2-03 | P1-06, P2-06, P3-10 | [x] |
| P3-05 | `BaseTest.sol` | P2-02, P3-01 | P1-05, P2-05, P3-07, P3-08 | [x] |
| P3-06 | 🔒 `useTx` + `errors.js` + `TxStatus` | P3-03 | P1-07, P2-07, P2-09, P3-09, P3-10 | [x] |
| P3-07 | `MarketResolution` + teste | P1-01, P3-05 | P1-10, P2-08, P3-08, P3-09, P3-13 | [x] |
| P3-08 | `Security.t.sol` + `ReentrancyAttacker` | P3-05, P1-03, P2-04, P3-07 | M1 | [x] |
| P3-09 | `PositionPanel` + `lib/oracle.js` | P1-07, P3-06, P3-07 | P3-11 | partial: `GasInfo` în panou (P2-06) |
| P3-10 | `DemoPanel` | P3-04, P3-06 | P3-11 | [x] |
| P3-11 | Testarea fluxului complet din UI | P2-08, P2-09, P3-09, P3-10 | M2 | [ ] |
| P3-12 | Deploy Sepolia + verificare + Sepolia în frontend | M2 | M3 | partial: `Deploy.s.sol` gata și încercat pe un fork local; lipsesc deploy-ul real, verificarea și testul în UI pe Sepolia |
| P3-13 | `Fork.t.sol` | P3-07 | M3 | [x] |
| P3-14 | `docs/deploy.md` + `docs/demo.md` + slide-uri | M3 | M4 | partial: ciornele `docs/deploy.md` și `docs/demo.md`; lipsesc capturile și slide-urile |

---

## Faza 0

### P3-01: `IPriceFeed` și `MockPriceFeed` ⚠️ URGENT

**De ce e urgent:** `MarketBase` (P1-01) importă `IPriceFeed`, iar `DeployLocal` (P2-03) și `BaseTest` (P3-05) folosesc `MockPriceFeed`. Țintă: **ziua 1-2**, aprobat la API review.

**Fișiere:** `src/interfaces/IPriceFeed.sol`, `test/mocks/MockPriceFeed.sol`, `test/Setup.t.sol`. Toate există deja din setup-ul inițial: le preiei, le verifici și le completezi.

**`IPriceFeed`** (existent): aceleași semnături ca `AggregatorV3Interface` de la Chainlink (`decimals`, `getRoundData`, `latestRoundData`), deci contractul merge identic cu mock-ul și cu feed-ul real de pe Sepolia.

**`MockPriceFeed`** (existent): fiecare `updateAnswer(pret)` creează un round nou cu `updatedAt = block.timestamp`; `latestRound` e public, iar `getRoundData` pe un round inexistent dă revert `"no data"`.

**De făcut:**
- [ ] decizi cu P1 cum tratează `resolve` un round inexistent (`roundId - 1 == 0` sau gaură între faze). Varianta recomandată: `MarketResolution` apelează `getRoundData(roundId - 1)` cu `try/catch` și tratează revert-ul ca `InvalidRound`, deci merge și cu mock-ul, și cu feed-uri reale care fac revert;
- [ ] adaugi în mock o funcție doar pentru teste, care setează un round arbitrar, ca să simulezi round-uri cu timestamp ales:

```solidity
// doar pt teste, round cu timestamp ales de mine
function setRound(uint80 roundId, int256 answer, uint256 updatedAt) external {
    rounds[roundId] = Round(answer, updatedAt);
    if (roundId > latestRound) latestRound = roundId;
}
```

- [ ] extinzi `test/Setup.t.sol` (testul mock-ului): round-uri consecutive, `getRoundData` pe round inexistent → revert, `decimals() == 8`.

**Gata când:** `forge test --match-path test/Setup.t.sol` trece, PR aprobat. **Anunță-i pe P1 și P2.**

---

### P3-02: Structura frontend-ului și configurarea rețelelor

Nu depinde de nimic, deci o faci în paralel cu P3-01.

Creezi folderele din `01-descriere-proiect.md` §8.3 (`abi/`, `config/`, `lib/`, `hooks/`, `components/`) și ștergi conținutul demo din `App.jsx`. Ești proprietarul structurii: `App.jsx`, `main.jsx`, `package.json`, `vite.config.js` și CSS-ul global. Ceilalți îți cer dependințe noi (de ex. `recharts` pentru P1).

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

**Gata când:** `npm run dev` pornește, pagina goală are navigarea între ecrane (cu placeholder pentru lista lui P1, formularul lui P2 și `DemoPanel`) și `npm run build` trece.

---

### P3-03: Wallet: `useWallet` și `Header` (cerință obligatorie)

**Fișiere:** `hooks/useWallet.js`, `components/Header.jsx`

Hook-ul expune `{ provider, signer, account, chainId, balance, connect, switchNetwork, isSupported, refreshBalance }`. Îl folosesc toți, deci pune-l pe `main` devreme.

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
- [ ] balanța se actualizează după fiecare tranzacție (`useTx` apelează `refreshBalance`);
- [ ] cleanup pentru listeners (`removeListener`) în `useEffect`.

**`Header`:** buton Connect, adresa scurtată (`0x1234…abcd`, cu copiere la click), balanța în ETH cu 4 zecimale, numele rețelei.

---

### P3-04: `sync-frontend.sh` și `lib/contracts.js` ⚠️ URGENT 🔒 BLOCANT

**Depinde de:** P3-02, P1-01 (ABI) și P2-03 (adrese). **De ce e urgent:** e ultimul pas de pe drumul critic (milestone M0), iar toate componentele care citesc din contracte (`useMarkets` al lui P1, `GasInfo` al lui P2, `DemoPanel`) îl folosesc. Scriptul și `contracts.js` le poți face din ziua 2, cu adrese fictive.

**1. `scripts/sync-frontend.sh`** (în rădăcina repo-ului, nu în `contracts/`):

```bash
#!/usr/bin/env bash
# copiez abi urile si adresele din contracts in frontend
set -e
cd "$(dirname "$0")/.."

mkdir -p frontend/src/abi frontend/src/config
for c in MarketFactory PredictionMarket OutcomeToken MockPriceFeed; do
  jq '.abi' "contracts/out/$c.sol/$c.json" > "frontend/src/abi/$c.json"
done
for f in contracts/deployments/*.json; do
  cp "$f" "frontend/src/config/addresses.$(basename "$f")"
done
echo "abi si adrese copiate"
```

```bash
chmod +x scripts/sync-frontend.sh
./scripts/sync-frontend.sh
```

Varianta finală face același lucru cu Node în loc de `jq`, ca să nu mai fie nimic de instalat.

După ce e pe `main`, înlocuiești în `README.md` (secțiunea 5, „Copierea ABI-urilor în frontend”) bucla manuală cu apelul scriptului.

**2. Adrese fictive** până la P2-03: creezi `config/addresses.31337.json` cu același format pe care îl scrie `DeployLocal`:

```json
{ "factory": "0x...", "outcomeToken": "0x...", "implementation": "0x...", "ethUsdFeed": "0x..." }
```

**3. `lib/contracts.js`:**

```js
import { ethers } from "ethers";
import FactoryAbi from "../abi/MarketFactory.json";
import MarketAbi from "../abi/PredictionMarket.json";
import TokenAbi from "../abi/OutcomeToken.json";
import FeedAbi from "../abi/MockPriceFeed.json";
import local from "../config/addresses.31337.json";
// import sepolia from "../config/addresses.11155111.json"; // dupa P3-12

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

export function getFeed(address, runner) {
  return new ethers.Contract(address, FeedAbi, runner);
}
```

`MockPriceFeed` are aceleași funcții de citire ca un feed Chainlink real, deci ABI-ul lui merge și pe Sepolia pentru `latestRoundData`, `getRoundData` și `decimals`.

**Gata când (milestone M0):** după deploy-ul lui P2 pe anvil și `sync-frontend.sh`, frontend-ul afișează adresa, balanța și `marketCount()` din factory. **Anunță toată echipa.**

---

## Faza 1

### P3-05: `BaseTest.sol`, setup comun pentru teste

**Depinde de:** P2-02 (factory) și P3-01. Îl faci **imediat** ce factory-ul e pe `main`: P1 (P1-05) și P2 (P2-05) îl așteaptă.

**Fișier:** `test/utils/BaseTest.sol`. Toți trei îl moșteniți în testele de piață.

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockPriceFeed} from "../mocks/MockPriceFeed.sol";
import {PredictionMarket} from "../../src/PredictionMarket.sol";
import {MarketFactory} from "../../src/MarketFactory.sol";
import {OutcomeToken} from "../../src/OutcomeToken.sol";

// setup comun factory + feed mock + o piata cu 10 eth lichiditate
abstract contract BaseTest is Test {
    MarketFactory internal factory;
    OutcomeToken internal token;
    MockPriceFeed internal feed;
    PredictionMarket internal market;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carla = makeAddr("carla");

    int256 internal constant STRIKE = 3500e8;
    uint64 internal expiry;
    uint256 internal yesId;
    uint256 internal noId;

    function setUp() public virtual {
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
        vm.deal(carla, 100 ether);

        feed = new MockPriceFeed(8, 3000e8);
        factory = new MarketFactory(address(new PredictionMarket()));
        token = factory.outcomeToken();
        factory.setFeedAllowed(address(feed), true);

        expiry = uint64(block.timestamp + 7 days);
        vm.prank(carla);
        (uint256 id, address m) = factory.createMarket{value: 10 ether}(address(feed), STRIKE, expiry, "cid");
        market = PredictionMarket(m);
        yesId = id * 2;
        noId = id * 2 + 1;
    }

    // dupa expiry public un pret nou si rezolv
    function _resolveWith(int256 price) internal {
        vm.warp(expiry + 1);
        feed.updateAnswer(price);
        market.resolve(feed.latestRound());
    }
}
```

`_resolveWith` merge doar după P3-07. Până atunci, testele lui P1 și P2 nu o apelează.

**Gata când:** e pe `main`, cu un test simplu care verifică setup-ul. **Anunță-i pe P1 și P2.**

---

### P3-06: Starea tranzacțiilor: `useTx`, `errors.js`, `TxStatus` 🔒 BLOCANT (cerință opțională)

**Depinde de:** P3-03. **De ce e blocant:** toate tranzacțiile din aplicație, inclusiv cele din panourile lui P1 și P2, trec prin acest hook. Îl faci **la începutul Fazei 1**, înaintea oricărui panou.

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
    refreshBalance();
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
  InsufficientShares: "Nu ai destule shares de lichiditate.",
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

`decodeError` o folosește și `GasInfo` al lui P2, când `estimateGas` dă eroare.

**`components/TxStatus.jsx`:** arată starea curentă cu spinner, hash-ul (cu link Etherscan pe Sepolia, din `NETWORKS[chainId].explorer`) și mesajul de eroare.

**Test:** apasă orice buton de tranzacție cât contractele au stub-uri. Trebuie să apară „Funcția nu e implementată încă”. Respinge apoi o tranzacție din MetaMask și verifică mesajul.

**Gata când:** e pe `main`, cu un exemplu de folosire în PR. **Anunță toată echipa.**

---

### P3-07: `MarketResolution`: `resolve`, `cancel`, `redeem`

**Depinde de:** P1-01 (stub-ul și `MarketBase`) și P3-05.

**Fișiere:** `src/market/MarketResolution.sol`, `test/MarketResolution.t.sol`

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {MarketBase} from "./MarketBase.sol";

// rezolvare prin chainlink, anulare si rascumparare
abstract contract MarketResolution is MarketBase {
    uint256 public constant RESOLVE_WINDOW = 3 days;
    uint256 public constant MAX_ORACLE_DELAY = 1 days;

    // oricine poate rezolva cu primul round publicat dupa expiry
    function resolve(uint80 roundId) external inState(State.Open) {
        if (block.timestamp < expiry) revert TooEarly();

        (, int256 answer,, uint256 updatedAt,) = feed.getRoundData(roundId);
        if (updatedAt < expiry || updatedAt > expiry + MAX_ORACLE_DELAY) revert InvalidRound();

        // round ul anterior trebuie sa existe si sa fie inainte de expiry
        (,,, uint256 prevUpdatedAt,) = feed.getRoundData(roundId - 1);
        if (prevUpdatedAt == 0 || prevUpdatedAt >= expiry) revert InvalidRound();

        winningOutcome = answer >= strike ? YES : NO;
        state = State.Resolved;
        emit MarketResolved(winningOutcome, answer, roundId);
    }

    // TODO cancel: inState(Open), dupa expiry + RESOLVE_WINDOW, state = Cancelled, emit

    // TODO redeem: nonReentrant, state != Open
    //   y, n = balantele DA si NU ale lui msg.sender
    //   Resolved -> payout = tokenurile castigatoare, Cancelled -> payout = (y + n) / 2
    //   burn ambele, collateral -= payout, emit Redeemed, _sendEth la final (CEI)
}
```

**Ce s-a adăugat față de schema de mai sus:** `resolve` respinge și un preț `<= 0` (`InvalidRound`, feed-ul e stricat, deci piața se anulează), iar `redeem` fără niciun token dă `ZeroAmount`.

Pentru round-ul anterior, aplici decizia din P3-01: cu `try feed.getRoundData(roundId - 1)` și `catch { revert InvalidRound(); }`, ca un round inexistent să dea mereu `InvalidRound`, indiferent dacă feed-ul face revert sau întoarce zero. Tot `InvalidRound` pentru `roundId == 0`.

**Teste** (pe `BaseTest`):
- `resolve` înainte de expiry → `TooEarly`;
- round publicat înainte de expiry → `InvalidRound`;
- al doilea round după expiry (nu primul) → `InvalidRound`;
- round publicat după `expiry + MAX_ORACLE_DELAY` → `InvalidRound`;
- round anterior inexistent (cu `setRound` din mock) → `InvalidRound`;
- prețul ≥ strike → DA câștigă; prețul < strike → NU câștigă; **egal cu strike → DA**;
- `resolve` de două ori → `WrongState`;
- `cancel` prea devreme → `TooEarly`; după 3 zile merge, iar apoi `resolve` → `WrongState`;
- `redeem`: Alice are DA, DA câștigă → primește exact câte tokenuri avea, iar tokenurile i se ard; Bob are NU → primește 0;
- `redeem` după `Cancelled` → jumătate din suma tokenurilor;
- **toți câștigătorii și LP-urile își retrag banii (`removeLiquidity` + `redeem` + `claimFees`), iar contractului îi rămân doar resturile de rotunjire** (după P2-04).

**Gata când:** testele trec, PR aprobat. Anunță-i pe P1 (invariant), P2 (`DeployLocal` v1) și pe toți că `_resolveWith` din `BaseTest` merge.

---

### P3-08: Teste de securitate

**Depinde de:** P3-05, P1-03 (`buy` / `sell`), P2-04 (`claimFees` / `removeLiquidity`) și P3-07 (`redeem`). Poți scrie atacatorul și testele de permisiuni (care nu depind de module) înainte.

**Fișiere:** `test/Security.t.sol`, `test/attackers/ReentrancyAttacker.sol`

`ReentrancyAttacker` e un contract care:
- implementează `onERC1155Received` și, când primește tokenuri din `buy`, încearcă să apeleze din nou `buy` / `sell`;
- implementează `receive()` și, când primește ETH din `redeem` / `sell` / `claimFees` / `removeLiquidity`, încearcă să apeleze din nou aceeași funcție.

Și moștenește `ERC1155Holder`, ca să poată primi tokenuri când nu atacă.

**De testat** (fiecare cu `vm.expectRevert`):
- [ ] reentrancy prin `onERC1155Received` în `buy` → revert (`ReentrancyGuardReentrantCall`);
- [ ] reentrancy prin `receive` în `redeem`, `sell`, `claimFees`, `removeLiquidity` → revert;
- [ ] `OutcomeToken.mint` apelat direct de un EOA sau de o piață falsă → `NotMarketOwner`;
- [ ] o clonă creată manual (în afara factory-ului) nu poate face mint;
- [ ] `initialize` pe implementare și de două ori pe o clonă → `InvalidInitialization`;
- [ ] `createMarket` cu un `MockPriceFeed` nepermis → `FeedNotAllowed`;
- [ ] trimiterea directă de ETH către piață (fără funcție) → revert (nu există `receive`).

Testele pe modulele lui P1 și P2 le dai la review proprietarului.

---

## Faza 2

### P3-09: `PositionPanel`: poziții, rezolvare, răscumpărare

**Depinde de:** P1-07 (`MarketPage`), P3-06 și P3-07. Până e gata `MarketPage`, dezvolți panoul separat, montat temporar în `App.jsx` cu adresa unei piețe din deploy.

**Afișează:**
- balanțele DA și NU ale utilizatorului (`token.balanceOf(account, marketId * 2 + outcome)`);
- valoarea curentă estimată (prin `quoteSell`) și valoarea dacă câștigă;
- shares de LP (detaliile sunt în `LiquidityPanel` al lui P2).

**Acțiuni, în funcție de stare** (toate cu `GasInfo` și `useTx`):

| Stare | Butoane |
|---|---|
| `Open`, înainte de expiry | `split`, `merge` (secțiune „avansat”) |
| `Open`, după expiry | **„Rezolvă piața”**, iar după `expiry + 3 zile`, și **„Anulează”** |
| `Resolved` / `Cancelled` | **„Răscumpără”** (`redeem`), cu suma care se va primi |

Starea se actualizează imediat la `MarketResolved` / `MarketCancelled`, prin hook-ul de events al lui P1 (`useMarket`).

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

`expiry` trebuie să fie `bigint`, așa cum vine din `market.expiry()`. Dacă funcția întoarce `null`, afișezi „Se așteaptă primul preț Chainlink după expirare”. Pe anvil, asta înseamnă că trebuie actualizat prețul din mock (din `DemoPanel`, P3-10). Dacă `getRoundData` face revert (round inexistent, de ex. la granița dintre faze), afișezi că piața se poate doar anula după 3 zile.

---

### P3-10: `DemoPanel`

**Depinde de:** P3-04 (adresa feed-ului mock) și P3-06. Afișat doar pe chainId 31337.

- schimbă prețul: `MockPriceFeed.updateAnswer(pret)` cu signer-ul din MetaMask, prin `useTx`; afișezi prețul curent și `latestRound`;
- salt în timp: MetaMask nu trimite metode `evm_*`, deci folosești un provider separat:
  ```js
  const local = new ethers.JsonRpcProvider("http://127.0.0.1:8545");
  await local.send("evm_increaseTime", [secunde]);
  await local.send("evm_mine", []);
  ```
- butoane rapide: „+1 oră”, „+1 zi”, „+3 zile”, plus timestamp-ul curent al blocului;
- dacă există `btcUsdFeed` în adrese (după P2-08), selector de feed.

---

### P3-11: Testarea fluxului complet din UI

**Depinde de:** P2-08 (piețe demo), P2-09, P3-09 și P3-10. Conduci testarea, P1 și P2 participă (P1-09, P2-08).

Pe un anvil proaspăt, cu deploy + `sync-frontend.sh`, treci prin **tot** fluxul cu 2-3 conturi MetaMask:
1. conectare, schimbare de cont, schimbare de rețea;
2. creare piață din `CreateMarketForm` (P2-07; dacă nu e gata, cu piețele din deploy);
3. cumpărare DA cu un cont și NU cu altul, apoi vânzare parțială;
4. adăugare și retragere de lichiditate, claim fees;
5. schimbare preț mock + salt în timp → rezolvare → răscumpărare de către câștigător;
6. o piață lăsată să treacă de 3 zile → anulare → răscumpărare;
7. erori: slippage prea mic, tranzacție respinsă, buton după expirare, cost peste limita din `GasInfo`.

Fiecare problemă devine un Issue pe GitHub, atribuit proprietarului fișierului (vezi `02` §3).

---

## Faza 3

### P3-12: Deploy pe Sepolia, verificare, Sepolia în frontend

**1. `script/Deploy.s.sol`:**
- deploy implementare + factory;
- `setFeedAllowed` pentru ETH/USD `0x694AA1769357215DE4FAC081bf1f309aDC325306` și BTC/USD `0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43`;
- o piață cu 0.05 ETH lichiditate;
- scrie `deployments/11155111.json` (aceleași chei ca `31337.json`, cu `ethUsdFeed` = feed-ul real).

```bash
cd contracts
source .env
forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --verify --slow --skip-simulation --private-key $PRIVATE_KEY
../scripts/sync-frontend.sh
```

`--slow --skip-simulation` sunt obligatorii: pe Sepolia crearea contractelor costă mai mult decât calculează Foundry local (explicația în `docs/deploy.md` §3).

`foundry.toml` are deja `[rpc_endpoints]` și `[etherscan]` pentru Sepolia. Clonele sunt recunoscute de Etherscan ca „Minimal Proxy” către implementarea verificată. Verifică pe Etherscan că apare tab-ul „Read as Proxy”.

**2. Sepolia în frontend:**
- rulezi `sync-frontend.sh`; `lib/contracts.js` încarcă singur `addresses.11155111.json`;
- link-uri Etherscan pentru tranzacții (în `TxStatus`), piețe și adrese;
- ascunzi `DemoPanel` pe Sepolia;
- verifici că `GasInfo` (P2) arată costul în USD din feed-ul real și că `lib/oracle.js` găsește round-ul pe feed-ul real.

Trimite-i lui P2 hash-urile câtorva tranzacții, pentru costul real din `docs/gas.md` (P2-10).

---

### P3-13: Fork test pe feed-ul real

**Depinde de:** P3-07. **Fișier:** `test/Fork.t.sol`. Testează rezolvarea pe **feed-ul real** de pe Sepolia.

- `vm.createSelectFork("sepolia")`;
- citești `latestRoundData()` → round-ul `L`, și `getRoundData(L - 1)`;
- alegi `expiry = updatedAt(L - 1) + 1` (deci `L` e primul round după expiry);
- `vm.warp(expiry - 2 hours)`, creezi piața (cu feed-ul real permis);
- `vm.warp` înapoi la timestamp-ul real, apoi `resolve(L)` trebuie să meargă;
- `resolve(L - 1)` trebuie să dea `InvalidRound`.

```bash
forge test --match-path test/Fork.t.sol -vv
```

`vm.createSelectFork("sepolia")` folosește `[rpc_endpoints]` din `foundry.toml`, deci trebuie `source .env` înainte. Ca testele normale să nu ceară RPC, rulezi fork test-ul separat (de ex. cu `--no-match-path test/Fork.t.sol` în CI sau verifici în `setUp` dacă există `SEPOLIA_RPC_URL`).

---

## Faza 4

### P3-14: Documentație și prezentare

- `docs/deploy.md`: pașii de deploy local și pe Sepolia, adresele contractelor cu link Etherscan, cum se folosește `sync-frontend.sh`;
- `docs/demo.md`: scenariul de prezentare **pas cu pas** (ce conturi, ce sume, ce butoane, ce se vede), ca oricine din echipă să-l poată rula. Includeți și comenzile de pornire (anvil, deploy, sync, `npm run dev`);
- capturi de ecran ale fiecărui ecran în `docs/img/`;
- 2-3 slide-uri: oracolul (validarea round-ului, anularea), securitatea (reentrancy, permisiuni, inițializare) cu rezultatele testelor, starea tranzacțiilor în frontend;
- organizezi repetiția demo-ului cu toată echipa, de cel puțin două ori.

---

## Comenzi utile

```bash
forge test --match-path test/MarketResolution.t.sol -vv
forge test --match-path test/Security.t.sol -vvvv
forge test --match-path test/Fork.t.sol -vv          # dupa source .env
./scripts/sync-frontend.sh                           # din radacina, dupa orice deploy nou
cast send <feed> "updateAnswer(int256)" 400000000000 --rpc-url http://127.0.0.1:8545 --private-key <cheie>
cast rpc evm_increaseTime 604800 --rpc-url http://127.0.0.1:8545 && cast rpc evm_mine --rpc-url http://127.0.0.1:8545
cd frontend && npm run dev                           # http://localhost:5173
npm run build                                        # verificare inainte de PR
```

**MetaMask după repornirea anvil:** Settings → Advanced → Clear activity tab data. Altfel apar erori de nonce.
