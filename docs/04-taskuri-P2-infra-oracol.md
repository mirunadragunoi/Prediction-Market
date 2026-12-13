# 04. Task-uri P2: Infrastructură, oracol și deploy

> **Rol:** tot ce înconjoară piața: tokenul ERC-1155, factory-ul cu clone, rezolvarea prin Chainlink, scripturile de deploy (Anvil + Sepolia), testele de securitate, analiza de gaz, IPFS.
> **Fișierele tale:** `IOutcomeToken.sol`, `IPriceFeed.sol`, `OutcomeToken.sol`, `MarketFactory.sol`, `MarketResolution.sol` (după ce P1 face stub-ul), `script/*`, `deployments/*`, `scripts/sync-frontend.sh`, `foundry.toml`, `test/utils/*`, `test/mocks/*`, `test/attackers/*`, `test/OutcomeToken.t.sol`, `test/MarketFactory.t.sol`, `test/MarketResolution.t.sol`, `test/Security.t.sol`, `test/Fork.t.sol`; din Faza 3, `frontend/src/lib/ipfs.js`, `CreateMarketForm.jsx`, `DemoPanel.jsx`.
> **Referințe:** `01-descriere-proiect.md` §5-§7, §9-§12.

## Ordinea pe scurt

```
Faza 0:  P2-01 (URGENT, P1 te așteaptă)  →  P2-02  →  P2-03 (URGENT, P3 te așteaptă)
Faza 1:  P2-04 (P1 te așteaptă la teste)  →  P2-05  →  P2-06
Faza 2:  P2-07
Faza 3:  P2-08  →  P2-09  →  P2-10
Faza 4:  P2-11
```

| ID | Task | Depinde de | Deblochează | Stare |
|---|---|---|---|---|
| P2-01 | `IOutcomeToken` + `OutcomeToken` + teste | (nimic) | P1-03, P2-02 | [ ] |
| P2-02 | `MarketFactory` + teste | P1-01, P2-01 | P2-03, P2-04 | [ ] |
| P2-03 | `DeployLocal` v0 + `sync-frontend.sh` | P2-02 | P3-03, P3-06 | [ ] |
| P2-04 | `BaseTest.sol` | P2-02 | P1-06, P2-05, P2-06 | [ ] |
| P2-05 | `MarketResolution` + teste | P1-01, P2-04 | P2-07, P3-09 | [ ] |
| P2-06 | Teste de securitate | P2-04, P1-03, P2-05 | M1 | [ ] |
| P2-07 | `DeployLocal` v1 + integrare | P1-03..05, P2-05 | P3-10, P1-07 | [ ] |
| P2-08 | Deploy Sepolia + verificare + fork test | M2 | P3-11 | [ ] |
| P2-09 | Analiza de gaz | M2 | M4 | [ ] |
| P2-10 | Frontend: IPFS + creare piață + demo | P3-03, P3-04 | M3 | [ ] |
| P2-11 | Documentație + slide-uri | M3 | M4 | [ ] |

---

## Faza 0

### P2-01: `IOutcomeToken` și `OutcomeToken` ⚠️ URGENT

**De ce e urgent:** P1 nu poate implementa `buy` (P1-03) fără mint. Țintă: **ziua 2-3**.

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

### P2-02: `MarketFactory`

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

**Teste:**
- `createMarket` cu feed nepermis, expiry prea apropiat sau prea îndepărtat, strike 0, lichiditate sub minim → erorile corespunzătoare;
- după creare: `isMarket`, `marketCount`, `getMarkets` corecte; piața are `reserveYes == reserveNo == msg.value`; creatorul are shares;
- `setFeedAllowed` apelat de altcineva decât owner-ul → `OwnableUnauthorizedAccount`;
- **implementarea nu poate fi inițializată** (`InvalidInitialization`), iar **clona nu poate fi inițializată a doua oară**.

---

### P2-03: `DeployLocal` v0 și sincronizarea cu frontend-ul ⚠️ URGENT

**De ce e urgent:** P3 are nevoie de adrese reale pe anvil ca să conecteze frontend-ul. Țintă: **finalul săptămânii 1** (milestone M0).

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

**3. `scripts/sync-frontend.sh`** (în rădăcina repo-ului, nu în `contracts/`):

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

**Gata când:** pe un anvil proaspăt, comanda de deploy + `sync-frontend.sh` produc `frontend/src/config/addresses.31337.json`. Adaugă comenzile în `README.md` (secțiunea 5) și **anunță-l pe P3**.

---

## Faza 1

### P2-04: `BaseTest.sol`, setup comun pentru teste

**Fișier:** `test/utils/BaseTest.sol`. P1 și tu îl moșteniți în toate testele de piață.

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

`_resolveWith` merge doar după P2-05. Până atunci, testele lui P1 nu o apelează.

**Gata când:** e pe `main`, cu un test simplu care verifică setup-ul. **Anunță-l pe P1.**

---

### P2-05: `MarketResolution`: `resolve`, `cancel`, `redeem`

**Depinde de:** P1-01 (stub-ul și `MarketBase`) și P2-04.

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

**Teste** (pe `BaseTest`):
- `resolve` înainte de expiry → `TooEarly`;
- round publicat înainte de expiry → `InvalidRound`;
- al doilea round după expiry (nu primul) → `InvalidRound`;
- prețul ≥ strike → DA câștigă; prețul < strike → NU câștigă; **egal cu strike → DA**;
- `resolve` de două ori → `WrongState`;
- `cancel` prea devreme → `TooEarly`; după 3 zile merge, iar apoi `resolve` → `WrongState`;
- `redeem`: Alice are DA, DA câștigă → primește exact câte tokenuri avea, iar tokenurile i se ard; Bob are NU → primește 0;
- `redeem` după `Cancelled` → jumătate din suma tokenurilor;
- **toți câștigătorii și LP-urile își retrag banii, iar contractului îi rămân doar comisioanele.**

---

### P2-06: Teste de securitate

**Fișiere:** `test/Security.t.sol`, `test/attackers/ReentrancyAttacker.sol`

`ReentrancyAttacker` e un contract care:
- implementează `onERC1155Received` și, când primește tokenuri din `buy`, încearcă să apeleze din nou `buy` / `sell`;
- implementează `receive()` și, când primește ETH din `redeem` / `sell` / `claimFees`, încearcă să apeleze din nou aceeași funcție.

Și moștenește `ERC1155Holder`, ca să poată primi tokenuri când nu atacă.

**De testat** (fiecare cu `vm.expectRevert`):
- [ ] reentrancy prin `onERC1155Received` în `buy` → revert (`ReentrancyGuardReentrantCall`);
- [ ] reentrancy prin `receive` în `redeem`, `sell`, `claimFees`, `removeLiquidity` → revert;
- [ ] `OutcomeToken.mint` apelat direct de un EOA sau de o piață falsă → `NotMarketOwner`;
- [ ] o clonă creată manual (în afara factory-ului) nu poate face mint;
- [ ] `initialize` pe implementare și de două ori pe o clonă → `InvalidInitialization`;
- [ ] `createMarket` cu un `MockPriceFeed` nepermis → `FeedNotAllowed`;
- [ ] trimiterea directă de ETH către piață (fără funcție) → revert (nu există `receive`).

---

## Faza 2

### P2-07: `DeployLocal` v1 și integrare

**Depinde de:** P1-03..05 și P2-05 (contractele complete).

Extinzi `DeployLocal` ca demo-ul să aibă piețe în stări diferite:
1. **piață activă** cu tranzacții deja făcute de 2-3 conturi anvil (folosește `vm.startBroadcast(cheie)` cu cheile conturilor 1-3);
2. **piață care expiră curând** (1 oră), bună de rezolvat în demo după un „salt în timp”;
3. un al doilea feed mock (BTC/USD, 8 zecimale) cu o piață pe el.

Apoi rulezi cu P1 și P3 fluxul complet (milestone M2) și notezi bug-urile ca Issues.

---

## Faza 3

### P2-08: Deploy pe Sepolia, verificare, fork test

**1. `script/Deploy.s.sol`:**
- deploy implementare + factory;
- `setFeedAllowed` pentru ETH/USD `0x694AA1769357215DE4FAC081bf1f309aDC325306` și BTC/USD `0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43`;
- o piață cu 0.05 ETH lichiditate;
- scrie `deployments/11155111.json`.

```bash
cd contracts
source .env
forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --verify --private-key $PRIVATE_KEY
../scripts/sync-frontend.sh
```

Clonele sunt recunoscute de Etherscan ca „Minimal Proxy” către implementarea verificată. Verifică pe Etherscan că apare tab-ul „Read as Proxy”.

**2. `test/Fork.t.sol`:** testează rezolvarea pe **feed-ul real**.
- `vm.createSelectFork("sepolia")`;
- citești `latestRoundData()` → round-ul `L`, și `getRoundData(L - 1)`;
- alegi `expiry = updatedAt(L - 1) + 1` (deci `L` e primul round după expiry);
- `vm.warp(expiry - 2 hours)`, creezi piața (cu feed-ul real permis);
- `vm.warp` înapoi la timestamp-ul real, apoi `resolve(L)` trebuie să meargă;
- `resolve(L - 1)` trebuie să dea `InvalidRound`.

```bash
forge test --match-path test/Fork.t.sol -vv
```

`vm.createSelectFork("sepolia")` folosește `[rpc_endpoints]` din `foundry.toml`, deci trebuie `source .env` înainte.

### P2-09: Analiza de gaz → `docs/gas.md`

- **Clonă vs. contract nou:** test care măsoară cu `gasleft()` costul `Clones.clone(impl)` față de `new PredictionMarket()`.
- **Packing:** captura din `forge inspect PredictionMarket storageLayout` (slot 0 pachetat) și explicația.
- **Cost per operație:** `forge test --gas-report`, cu tabel pentru `createMarket`, `buy`, `sell`, `addLiquidity`, `removeLiquidity`, `resolve`, `redeem`.
- **Cost real pe Sepolia:** `cast receipt <txHash> --rpc-url sepolia`, apoi `gasUsed × effectiveGasPrice` în ETH, ca la lab 4.
- `.gas-snapshot` actualizat.

### P2-10: Frontend: IPFS, creare piață, panou demo

**Depinde de:** P3-03 și P3-04. Folosești `useTx`, `lib/gas.js` și `lib/contracts.js` ale lui P3.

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

`VITE_PINATA_JWT` stă în `frontend/.env`, care e în `.gitignore`. Atenție: orice variabilă `VITE_` ajunge în codul din browser, deci varianta asta e acceptabilă doar pentru demo. Plan B: urci JSON-ul manual din interfața Pinata și lipești CID-ul în formular.

**`CreateMarketForm.jsx`:**
- câmpuri: feed (din cele permise), strike, data expirării (UTC), lichiditate inițială, titlu, descriere;
- strike convertit cu zecimalele feed-ului: `ethers.parseUnits(strike, await feed.decimals())`;
- upload pe IPFS → `createMarket` cu estimare de gaz;
- validare în UI pentru aceleași condiții ca în contract (minimul de lichiditate, durata).

**`DemoPanel.jsx`** (afișat doar pe chainId 31337):
- schimbă prețul: `MockPriceFeed.updateAnswer(pret)` cu signer-ul din MetaMask;
- salt în timp: MetaMask nu trimite metode `evm_*`, deci folosești un provider separat:
  ```js
  const local = new ethers.JsonRpcProvider("http://127.0.0.1:8545");
  await local.send("evm_increaseTime", [secunde]);
  await local.send("evm_mine", []);
  ```

---

## Faza 4

### P2-11: Documentație și prezentare
- `docs/deploy.md`: pașii de deploy local și pe Sepolia, adresele contractelor cu link Etherscan;
- secțiunile despre oracol și securitate (pornind de la `01-descriere-proiect.md` §6.8 și §12), cu rezultatele testelor;
- `docs/gas.md` (din P2-09);
- 2-3 slide-uri: arhitectura, oracolul, securitatea și gazul.

---

## Comenzi utile

```bash
anvil                                                 # terminal separat
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <cheia anvil 0>
./scripts/sync-frontend.sh
cast call <factory> "marketCount()(uint256)" --rpc-url http://127.0.0.1:8545
cast send <feed> "updateAnswer(int256)" 400000000000 --rpc-url http://127.0.0.1:8545 --private-key <cheie>
cast rpc evm_increaseTime 604800 --rpc-url http://127.0.0.1:8545 && cast rpc evm_mine --rpc-url http://127.0.0.1:8545
forge test --gas-report
forge inspect PredictionMarket storageLayout
```