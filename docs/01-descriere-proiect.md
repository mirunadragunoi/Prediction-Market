# 01. Descrierea proiectului: Prediction Market cu AMM

> Documentul descrie **ce** construim și **cum**: ideea, arhitectura, mecanismele, API-ul contractelor, aplicația web și cum acoperim cerințele.
> Organizarea pe persoane și task-uri e în [`02-organizare-taskuri.md`](02-organizare-taskuri.md).

## Cuprins
1. [Pe scurt](#1-pe-scurt)
2. [Ideea](#2-ideea)
3. [Ce modificăm față de temele din listă](#3-ce-modificăm-față-de-temele-din-listă)
4. [Cum funcționează pentru utilizator (exemplu complet)](#4-cum-funcționează-pentru-utilizator-exemplu-complet)
5. [Arhitectura](#5-arhitectura)
6. [Mecanismele în detaliu](#6-mecanismele-în-detaliu)
7. [API-ul contractelor](#7-api-ul-contractelor)
8. [Aplicația web](#8-aplicația-web)
9. [Metadata pe IPFS](#9-metadata-pe-ipfs)
10. [Rețele și deploy](#10-rețele-și-deploy)
11. [Strategia de testare](#11-strategia-de-testare)
12. [Securitate](#12-securitate)
13. [Acoperirea cerințelor](#13-acoperirea-cerințelor)
14. [Extinderi opționale](#14-extinderi-opționale)
15. [Glosar](#15-glosar)

---

## 1. Pe scurt

Construim o platformă descentralizată de **piețe de predicție binare** (DA/NU) pe evoluția prețului unor active crypto, de exemplu:

> *„Va fi prețul ETH ≥ 4000 $ pe 31 ianuarie 2027, ora 12:00 UTC?”*

- Oricine poate **crea o piață**, alegând activul, pragul (strike) și momentul expirării, și o alimentează cu lichiditate inițială în ETH.
- Utilizatorii **cumpără și vând acțiuni DA sau NU** printr-un **AMM** (Automated Market Maker) cu produs constant. Prețul unei acțiuni DA, între 0 și 1 ETH, se citește ca **probabilitatea estimată de piață** că evenimentul se va produce.
- **Furnizorii de lichiditate** (LP) depun ETH în pool și câștigă un **comision de 2%** din fiecare tranzacție.
- La expirare, piața se **rezolvă automat** pe baza **Chainlink Price Feed**, fără arbitru uman. Fiecare acțiune câștigătoare se răscumpără apoi pentru **1 ETH**.
- Acțiunile DA/NU sunt tokenuri **ERC-1155**, iar descrierea fiecărei piețe stă pe **IPFS**.

**Stack:** Solidity 0.8.37, Foundry, OpenZeppelin v5.7.0, Chainlink Data Feeds, IPFS (Pinata), React + Vite + ethers v6, MetaMask, Sepolia.

---

## 2. Ideea

### Ce e o piață de predicție?
Pe o piață de predicție se tranzacționează **rezultatul unui eveniment viitor**. Fiecare piață are două tipuri de acțiuni:

- **DA**: valorează **1 ETH** dacă evenimentul se produce, altfel 0;
- **NU**: valorează **1 ETH** dacă evenimentul nu se produce, altfel 0.

Exact una dintre ele câștigă, deci **1 DA + 1 NU = 1 ETH garantat**. Dacă o acțiune DA costă 0.70 ETH, piața „crede” că evenimentul are șanse de ~70%. Cine crede că șansele reale sunt mai mari cumpără DA, cine crede că sunt mai mici cumpără NU. Prețul ajunge astfel să agrege informația tuturor participanților.

### De ce cu AMM?
Pe o bursă clasică (order book) ai nevoie de un cumpărător și de un vânzător care să se întâlnească, iar pe o piață mică nu se întâmplă asta. Cu un **AMM**, contraparte este mereu **pool-ul**: oricine poate cumpăra sau vinde oricând, iar prețul se ajustează automat după o formulă, la fel ca la Uniswap.

### De ce piețe pe preț?
Rezolvarea e partea cea mai grea la o piață de predicție: cine spune ce s-a întâmplat? Dacă ne limităm la evenimente de preț, răspunsul vine **on-chain, verificabil**, de la Chainlink, fără un administrator în care trebuie să ai încredere.

---

## 3. Ce modificăm față de temele din listă

Proiectul combină două teme de nivel **avansat** din lista de exemple:

| Tema din listă | Ce preluăm | Ce schimbăm |
|---|---|---|
| **#6 Prediction Market Platform** | pariuri pe evenimente reale, plăți prin liquidity pools | evenimentele sunt **doar de preț**, rezolvate automat prin **oracol Chainlink**, nu de un admin |
| **#13 AMM with Liquidity Pools** | formula produsului constant, LP care câștigă comisioane | AMM-ul nu schimbă două tokenuri oarecare (ETH/USDC), ci tranzacționează **acțiuni DA/NU** ale unei piețe; colateralul e ETH |

În plus față de ambele teme:
- **Factory + Minimal Proxy (EIP-1167)**: fiecare piață e o clonă ieftină a unui contract implementare;
- **ERC-1155**: un singur contract de token pentru acțiunile tuturor piețelor;
- **validarea round-ului Chainlink**: nimeni nu poate alege un preț convenabil la rezolvare;
- **anulare automată**: dacă oracolul nu oferă un preț la timp, piața se anulează și toată lumea își recuperează banii;
- **comisioane pentru LP calculate fără bucle**, prin acumulator per share.

---

## 4. Cum funcționează pentru utilizator (exemplu complet)

**Personaje:** Carla (creatoarea pieței), Alice (traderiță), Bob (furnizor de lichiditate).

**1. Carla creează piața** *„ETH ≥ 4000 $ la 31.01.2027 12:00 UTC?”*. Încarcă descrierea pe IPFS și depune **10 ETH** lichiditate inițială.
- Pool-ul pornește cu `rezervaDA = 10`, `rezervaNU = 10`, deci prețul DA e 50%.
- Carla primește **10 LP shares** (mai puțin 1000 wei de shares, blocate permanent; vezi §6.6).

**2. Alice crede că ETH va crește și cumpără DA cu 1 ETH.**
- Comision 2%: 0.02 ETH merge la LP-uri, rămân 0.98 ETH.
- Cei 0.98 ETH devin 0.98 DA + 0.98 NU, care intră în pool: rezervele ajung la 10.98 / 10.98.
- Pool-ul îi dă Alicei acțiuni DA cât să păstreze produsul constant: `10 × 10 = 100`.
  - noua `rezervaDA = 100 / 10.98 ≈ 9.1075`
  - Alice primește `10.98 − 9.1075 ≈` **1.8725 DA**
- Noul preț DA: `10.98 / (9.1075 + 10.98) ≈` **54.7%**. Cererea de DA a urcat prețul.

**3. Bob adaugă 2 ETH lichiditate.**
- Ca să nu schimbe prețul, pool-ul primește 2 NU și doar ~1.659 DA.
- Diferența de ~0.341 DA i se trimite lui Bob ca tokenuri.
- Bob primește ~1.82 LP shares și participă de acum la comisioane.

**4. Pe 31.01.2027, după 12:00 UTC**, oricine apelează `resolve(roundId)` cu primul round Chainlink publicat după expirare.
- Să zicem că prețul raportat e 4120 $: câștigă **DA**.

**5. Răscumpărare.**
- Alice apelează `redeem()`: cele 1.8725 DA se ard și primește **1.8725 ETH** (a investit 1 ETH).
- Carla și Bob apelează `removeLiquidity(shares, minEthOut)`, primesc partea lor din rezerve și o răscumpără, apoi `claimFees()` pentru comisioane.

**Verificare de bun-simț:** dacă Alice ar fi vândut imediat cele 1.8725 DA, ar fi primit înapoi exact 0.98 ETH brut și 0.9604 ETH după comision. Un drum dus-întors costă doar comisioanele, deci nu se pot face bani din nimic.

---

## 5. Arhitectura

### 5.1 Componente

```mermaid
flowchart LR
    U[Utilizator + MetaMask] --> FE[Frontend React + ethers v6]
    FE -->|createMarket| F[MarketFactory]
    FE -->|buy / sell / liquiditate / redeem| M[PredictionMarket - clona]
    FE -->|upload metadata JSON| IPFS[(IPFS - Pinata)]
    F -->|Clones.clone + initialize| M
    F -->|new in constructor + registerMarket| T[OutcomeToken ERC-1155]
    M -->|mint / burn DA si NU| T
    M -->|getRoundData| O[Chainlink Price Feed]
    M -. delegatecall .-> I[PredictionMarket - implementare]
```

### 5.2 Contracte

| Contract | Tip | Rol |
|---|---|---|
| `MarketFactory` | `Ownable` | Creează piețe ca **clone EIP-1167**, ține lista lor, whitelist de price feed-uri permise, deploy-ează `OutcomeToken` în constructor |
| `OutcomeToken` | ERC-1155 + `ERC1155Supply` | Acțiunile DA/NU ale **tuturor** piețelor. `id = marketId * 2 + outcome` (0 = DA, 1 = NU). Doar piața proprietară poate face mint/burn pe id-urile ei. `uri(id)` → `ipfs://<cid>` |
| `MarketBase` | abstract | Storage comun (pachetat), enum `State`, modifiers, inițializare, declarațiile `_addLiquidity` și `_distributeFee` (`internal virtual`) |
| `MarketTrading` | abstract, moștenește `MarketBase` | AMM: `buy`, `sell`, `split`, `merge`, `quoteBuy`, `quoteSell`, `priceYes`; apelează `_distributeFee` la fiecare trade |
| `MarketLiquidity` | abstract, moștenește `MarketBase` | Lichiditate și comisioane LP: `addLiquidity`, `removeLiquidity`, `claimFees`, `pendingFees`, `_addLiquidity`, `_distributeFee`, acumulatorul `accFeePerShare` |
| `MarketResolution` | abstract, moștenește `MarketBase` | Oracol: `resolve`, `cancel`, `redeem` |
| `PredictionMarket` | `MarketTrading, MarketLiquidity, MarketResolution` | Contractul final, adică implementarea clonată de factory. Constructorul blochează inițializarea implementării |
| `AMMMath` | library | Formulele AMM (funcții `pure`) |
| `IPredictionMarket`, `IOutcomeToken`, `IPriceFeed` | interfețe | API-ul public, folosit de factory, teste și frontend |
| `MockPriceFeed` | doar teste/anvil | Simulează Chainlink local |

### 5.3 Moștenire

```mermaid
classDiagram
    IPredictionMarket <|.. MarketBase
    Initializable <|-- MarketBase
    ReentrancyGuardTransient <|-- MarketBase
    MarketBase <|-- MarketTrading
    MarketBase <|-- MarketLiquidity
    MarketBase <|-- MarketResolution
    MarketTrading <|-- PredictionMarket
    MarketLiquidity <|-- PredictionMarket
    MarketResolution <|-- PredictionMarket
```

Împărțirea pe `MarketTrading`, `MarketLiquidity` și `MarketResolution` are două motive:
- arată moștenire multiplă (diamond + liniarizare C3);
- **trei persoane pot lucra în paralel** pe fișiere diferite, fără conflicte de merge.

Storage-ul stă tot în `MarketBase`. `_addLiquidity` și `_distributeFee` sunt declarate acolo și implementate doar în `MarketLiquidity`, deci `MarketTrading` (care apelează `_distributeFee`) și `PredictionMarket.initialize` (care apelează `_addLiquidity`) nu depind direct de modulul de lichiditate.

### 5.4 Structura fișierelor

```
contracts/
├── src/
│   ├── interfaces/
│   │   ├── IPredictionMarket.sol
│   │   ├── IOutcomeToken.sol
│   │   └── IPriceFeed.sol
│   ├── libraries/
│   │   └── AMMMath.sol
│   ├── market/
│   │   ├── MarketBase.sol
│   │   ├── MarketTrading.sol
│   │   ├── MarketLiquidity.sol
│   │   └── MarketResolution.sol
│   ├── PredictionMarket.sol
│   ├── OutcomeToken.sol
│   └── MarketFactory.sol
├── test/
│   ├── mocks/MockPriceFeed.sol
│   ├── utils/BaseTest.sol
│   ├── attackers/ReentrancyAttacker.sol
│   ├── Setup.t.sol
│   ├── AMMMath.t.sol
│   ├── OutcomeToken.t.sol
│   ├── MarketFactory.t.sol
│   ├── MarketTrading.t.sol
│   ├── MarketLiquidity.t.sol
│   ├── MarketResolution.t.sol
│   ├── Security.t.sol
│   ├── Fork.t.sol
│   └── invariant/
│       ├── Handler.sol
│       └── Invariant.t.sol
├── script/
│   ├── DeployLocal.s.sol
│   └── Deploy.s.sol
└── deployments/          # adresele scrise de scripturi (31337.json, 11155111.json)
```

---

## 6. Mecanismele în detaliu

### 6.1 Ciclul de viață al unei piețe

```mermaid
stateDiagram-v2
    [*] --> Open: createMarket
    Open --> Open: buy, sell, lichiditate (pana la expiry)
    Open --> Resolved: resolve(roundId) dupa expiry
    Open --> Cancelled: cancel() dupa expiry + 3 zile
    Resolved --> [*]: redeem, removeLiquidity, claimFees
    Cancelled --> [*]: redeem 0.5 ETH per token
```

| Stare | Ce se poate face |
|---|---|
| `Open`, înainte de `expiry` | `buy`, `sell`, `split`, `merge`, `addLiquidity`, `removeLiquidity`, `claimFees` |
| `Open`, după `expiry` | tranzacționarea e închisă; `resolve`, `merge`, `removeLiquidity`, `claimFees` |
| `Open`, după `expiry + RESOLVE_WINDOW` (3 zile) | în plus `cancel` |
| `Resolved` | `redeem`, `removeLiquidity` (primește tokenuri, apoi `redeem`), `claimFees` |
| `Cancelled` | la fel ca `Resolved`, dar fiecare token DA sau NU valorează 0.5 ETH |

Starea „închisă” nu e stocată: e `Open` + `block.timestamp >= expiry`, verificată de modifier-ul `beforeExpiry`.

### 6.2 Variabilele AMM și invariantul de solvabilitate

- `reserveYes`, `reserveNo`: acțiunile DA/NU deținute de pool. Sunt doar **evidență internă**, nu tokenuri mintate.
- `collateral`: ETH-ul care garantează toate acțiunile emise, **fără** comisioane.
- `sY`, `sN`: acțiunile DA/NU deținute de utilizatori, adică `OutcomeToken.totalSupply(id)`.

**Invariantul principal**, verificat în invariant tests:

```
reserveYes + sY == collateral
reserveNo  + sN == collateral
address(market).balance >= collateral + comisioane neretrase
```

Fiecare ETH intrat creează exact o pereche DA + NU, deci la final banii ajung exact pentru câștigători.

### 6.3 Cumpărare (`buy`)

Utilizatorul trimite `v` ETH pentru outcome-ul `o`:

```
fee = ceil(v * feeBps / 10000)     // feeBps = 200 (2%), rotunjit in sus, in favoarea pool-ului
x   = v - fee
k   = rO * rA                       // rO = rezerva outcome-ului cumparat, rA = cealalta
rO' = ceilDiv(k, rA + x)            // rotunjire in sus, in favoarea pool-ului
out = rO + x - rO'                  // acțiuni primite
rA' = rA + x
collateral += x
```

`out` se mintează utilizatorului, iar dacă `out < minTokensOut` revert cu `SlippageExceeded`.

**Prețul DA** (scalat 1e18, 1e18 = 100%): `priceYes = reserveNo * 1e18 / (reserveYes + reserveNo)`.

### 6.4 Vânzare (`sell`)

Utilizatorul dă `a` acțiuni din outcome-ul `o` și primește `r` ETH brut. Pool-ul primește `a` acțiuni și apoi „arde” `r` perechi complete:

```
(rO + a - r) * (rA - r) = rO * rA
=> r^2 - r*(rO + rA + a) + a*rA = 0
=> r = (b - sqrt(b^2 - 4*a*rA)) / 2,   unde b = rO + rA + a
```

- `sqrt` vine din `OpenZeppelin Math.sqrt` cu `Math.Rounding.Ceil`, ca `r` să iasă rotunjit **în jos**, în favoarea pool-ului.
- Apoi `fee = ceil(r * feeBps / 10000)` (rotunjit în sus, ca la `buy`), iar utilizatorul primește `r - fee`.
- Dacă suma primită e sub `minEthOut`, revert.

Noile valori: `rO' = rO + a - r`, `rA' = rA - r`, `collateral -= r`.

### 6.5 Split și merge

- `split()` payable: `v` ETH → `v` DA + `v` NU către utilizator; `collateral += v`.
- `merge(a)`: arde `a` DA + `a` NU de la utilizator și îi trimite `a` ETH; `collateral -= a`. Merge doar cât piața e `Open`.

Sunt utile pentru utilizatorii avansați și pentru LP-uri. Arbitrajul se poate face și manual: dacă DA + NU < 1 ETH în pool, cumperi ambele și faci merge.

### 6.6 Lichiditate

**Prima depunere** (la creare, prin `initialize`): `reserveYes = reserveNo = x`, `totalShares = x`. Probabilitatea inițială e de 50%.

- `LOCKED_SHARES = 1000` (wei de shares) se blochează permanent, atribuite lui `address(0)` și incluse în `totalShares`; creatorul primește `x - LOCKED_SHARES`. Așa pool-ul nu ajunge niciodată complet gol și nu se poate manipula raportul shares / rezerve când `totalShares` e foarte mic.
- Dacă `x <= LOCKED_SHARES`, revert `InsufficientShares` (factory-ul cere oricum `MIN_LIQUIDITY = 0.01 ether`).
- `buy`, `sell`, `quoteBuy`, `quoteSell` dau revert `NoLiquidity` când `totalShares <= LOCKED_SHARES` (au rămas doar shares-urile blocate).
- Partea de comisioane care revine shares-urilor blocate rămâne în contract (praf, neglijabil).

**Depunerile următoare** (`addLiquidity(minShares)`, `x` ETH): pool-ul trebuie să-și păstreze proporția, deci prețul nu se schimbă:

```
max     = max(reserveYes, reserveNo)
addYes  = ceil(x * reserveYes / max)   // rotunjit in sus, ramane in pool
addNo   = ceil(x * reserveNo  / max)
sendYes = x - addYes          // trimise LP-ului ca tokenuri
sendNo  = x - addNo           // una dintre ele e mereu 0
shares  = x * totalShares / max        // rotunjit in jos
collateral += x
```

Rotunjirile sunt în favoarea pool-ului: `addYes` și `addNo` în sus (LP-ul primește cu cel mult 1 wei mai puțin în tokenuri), `shares` în jos.

Dacă `shares < minShares`, revert `SlippageExceeded(shares, minShares)`.

**Retragerea** (`removeLiquidity(s, minEthOut)`):

```
outYes = reserveYes * s / totalShares
outNo  = reserveNo  * s / totalShares
```

- Cât piața e `Open`, partea comună `min(outYes, outNo)` se transformă automat în ETH (merge). Restul se trimite ca tokenuri.
- Dacă ETH-ul primit e sub `minEthOut`, revert `SlippageExceeded(ethOut, minEthOut)`.
- După `Resolved` sau `Cancelled`, se trimit doar tokenuri, iar LP-ul apelează apoi `redeem()`. Atunci `minEthOut` se pune 0, pentru că retragerea nu dă ETH.

### 6.7 Comisioanele LP fără bucle

Același principiu ca la staking (tema #23): un acumulator global de comision per share.

```
la fiecare trade:  accFeePerShare += fee * 1e18 / totalShares
comisioane noi(u) = shares[u] * (accFeePerShare - feeDebt[u]) / 1e18
pendingFees(u)    = claimable[u] + comisioane noi(u)
```

- `feeDebt[u]` ține valoarea lui `accFeePerShare` de la ultima actualizare a lui `u`, nu o sumă în wei.
- Înainte de fiecare schimbare de `shares[u]`, comisioanele noi se mută în `claimable[u]`, apoi `feeDebt[u] = accFeePerShare`.
- Se rotunjește o singură dată, în jos, deci contractul nu datorează niciodată mai mult decât a încasat. Diferența de câțiva wei rămâne în contract.
- `claimFees()` mută comisioanele noi în `claimable[u]`, îl pune pe 0 și trimite suma prin **withdrawal pattern**.

### 6.8 Rezolvarea prin oracol

`resolve(uint80 roundId)` poate fi apelată de **oricine**, după `expiry`:

1. Citește `getRoundData(roundId)` și cere `updatedAt >= expiry`.
2. Citește `getRoundData(roundId - 1)` și cere `0 < updatedAt < expiry`. Condiția `> 0` exclude round-urile inexistente, pentru care Chainlink poate întoarce zero. Așa se garantează că `roundId` e **primul** preț publicat după expirare și nimeni nu poate alege un round convenabil.
3. Opțional, cere ca prețul să nu fie prea vechi: `updatedAt <= expiry + MAX_ORACLE_DELAY`.
4. Cere `answer > 0`. Un preț zero sau negativ înseamnă că feed-ul e stricat, deci piața se poate doar anula.
5. Rezultatul: `winningOutcome = answer >= strike ? DA : NU`, iar `state = Resolved`.

`roundId`-ul corect îl găsește frontend-ul, mergând înapoi de la `latestRoundData` cu `getRoundData` până trece de `expiry`. Contractul doar verifică.

**Limitare cunoscută:** la Chainlink, `roundId`-ul include un `phaseId`. La granița dintre două faze, `roundId - 1` poate să nu existe. E un caz rar, iar dacă apare se folosește calea de anulare.

### 6.9 Anularea și răscumpărarea

- `cancel()`: dacă piața e încă `Open` după `expiry + 3 zile` (oracolul nu a putut fi folosit), trece în `Cancelled`.
- `redeem()`: arde toate tokenurile DA/NU ale utilizatorului pe piața respectivă și plătește prin `call`:
  - `Resolved`: 1 ETH pentru fiecare token câștigător;
  - `Cancelled`: `(DA + NU) / 2` ETH.

### 6.10 Storage pachetat în `MarketBase`

```solidity
// slot 0, 20 + 8 + 1 + 1 + 2 = 32 bytes
IPriceFeed public feed;
uint64 public expiry;
State public state;
uint8 public winningOutcome;
uint16 public feeBps;
```

Variabilele citite la aproape fiecare apel stau într-un singur slot (verificabil cu `forge inspect PredictionMarket storageLayout`).

---

## 7. API-ul contractelor

> Interfețele de mai jos se scriu în **prima săptămână** (task P1-01 / P2-01) și apoi **se modifică doar cu acordul tuturor** (vezi regulile din `02-organizare-taskuri.md`). Frontend-ul se construiește pe ABI-ul lor.

### 7.1 `IPredictionMarket`

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IPredictionMarket {
    enum State { Open, Resolved, Cancelled }

    // events
    // newPriceYes = pretul DA dupa tx, frontend ul face graficul doar din events
    event Bought(address indexed buyer, uint8 indexed outcome, uint256 ethIn, uint256 fee, uint256 tokensOut, uint256 newPriceYes);
    event Sold(address indexed seller, uint8 indexed outcome, uint256 tokensIn, uint256 ethOut, uint256 fee, uint256 newPriceYes);
    event LiquidityAdded(address indexed provider, uint256 ethIn, uint256 sharesMinted);
    event LiquidityRemoved(address indexed provider, uint256 sharesBurned, uint256 ethOut, uint256 yesOut, uint256 noOut);
    event Split(address indexed user, uint256 amount);
    event Merged(address indexed user, uint256 amount);
    event FeesClaimed(address indexed provider, uint256 amount);
    event MarketResolved(uint8 indexed winningOutcome, int256 price, uint80 roundId);
    event MarketCancelled();
    event Redeemed(address indexed user, uint256 yesBurned, uint256 noBurned, uint256 payout);

    // errors
    // SlippageExceeded e folosita si pt minShares la addLiquidity si minEthOut la removeLiquidity
    error InvalidOutcome();
    error ZeroAmount();
    error TradingClosed();
    error WrongState(State current);
    error SlippageExceeded(uint256 got, uint256 minimum);
    error NoLiquidity();
    error InsufficientShares();
    error TooEarly();
    error InvalidRound();
    error TransferFailed();
    error NotImplemented();

    // init, apelat doar de factory
    function initialize(
        uint256 marketId,
        address outcomeToken,
        address feed,
        int256 strike,
        uint64 expiry,
        uint16 feeBps,
        address creator
    ) external payable;

    // trading
    function buy(uint8 outcome, uint256 minTokensOut) external payable returns (uint256 tokensOut);
    function sell(uint8 outcome, uint256 tokensIn, uint256 minEthOut) external returns (uint256 ethOut);
    function split() external payable;
    function merge(uint256 amount) external;

    // lichiditate
    // dupa rezolvare minEthOut se pune 0, retragerea da doar tokenuri
    function addLiquidity(uint256 minShares) external payable returns (uint256 sharesMinted);
    function removeLiquidity(uint256 sharesToBurn, uint256 minEthOut) external;
    function claimFees() external returns (uint256 amount);

    // rezolvare
    function resolve(uint80 roundId) external;
    function cancel() external;
    function redeem() external returns (uint256 payout);

    // views
    function quoteBuy(uint8 outcome, uint256 ethIn) external view returns (uint256 tokensOut, uint256 fee);
    function quoteSell(uint8 outcome, uint256 tokensIn) external view returns (uint256 ethOut, uint256 fee);
    function priceYes() external view returns (uint256);
    function pendingFees(address provider) external view returns (uint256);
}
```

`MarketBase` are și constanta `LOCKED_SHARES = 1000` (`internal`, §6.6).

Pe lângă acestea, variabilele publice din `MarketBase` au getter-e automate: `feed`, `expiry`, `state`, `winningOutcome`, `feeBps`, `strike`, `marketId`, `outcomeToken`, `reserveYes`, `reserveNo`, `collateral`, `totalShares`, `shares(address)`.

### 7.2 `IOutcomeToken`

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC1155} from "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";

// extinde IERC1155 ca piata sa poata citi balanceOf
// nu redeclar balanceOf / totalSupply, altfel e conflict cu implementarea OZ
interface IOutcomeToken is IERC1155 {
    event MarketRegistered(uint256 indexed marketId, address indexed market, string metadataCid);

    error NotFactory();
    error NotMarketOwner();
    error AlreadyRegistered();

    function registerMarket(uint256 marketId, address market, string calldata metadataCid) external;
    function mint(address to, uint256 id, uint256 amount) external;
    function burn(address from, uint256 id, uint256 amount) external;
    function tokenId(uint256 marketId, uint8 outcome) external pure returns (uint256);
}
```

`totalSupply(id)` există în `OutcomeToken`, prin `ERC1155Supply`. Testele și frontend-ul îl apelează pe contractul concret.

### 7.3 `MarketFactory` (funcțiile publice)

```solidity
event MarketCreated(
    uint256 indexed marketId,
    address indexed market,
    address indexed creator,
    address feed,
    int256 strike,
    uint64 expiry,
    string metadataCid
);
event FeedAllowed(address indexed feed, bool allowed);

error FeedNotAllowed(address feed);
error InvalidExpiry();
error InvalidStrike();
error InsufficientLiquidity();

function createMarket(address feed, int256 strike, uint64 expiry, string calldata metadataCid)
    external payable returns (uint256 marketId, address market);
function setFeedAllowed(address feed, bool allowed) external;        // onlyOwner
function marketCount() external view returns (uint256);
function getMarkets(uint256 offset, uint256 limit) external view returns (address[] memory);
function allowedFeeds(address feed) external view returns (bool);
function outcomeToken() external view returns (address);
function implementation() external view returns (address);
```

Constante: `FEE_BPS = 200`, `MIN_LIQUIDITY = 0.01 ether`, `MIN_DURATION = 1 hours`, `MAX_DURATION = 365 days`.

`strike` se dă în zecimalele feed-ului: ETH/USD are 8 zecimale, deci 4000 $ = `4000e8`.

---

## 8. Aplicația web

**React + Vite + ethers v6 + MetaMask.** Funcționează pe Anvil (chainId 31337) și pe Sepolia (11155111).

### 8.1 Ecrane

| Ecran | Ce conține |
|---|---|
| **Header** (mereu vizibil) | Connect wallet, adresa scurtată, balanța ETH, rețeaua curentă, buton de schimbare a rețelei |
| **Lista piețelor** | Carduri cu titlu (din IPFS), activ, strike, timp rămas, probabilitate DA, lichiditate, stare; filtre Active / Expirate / Rezolvate |
| **Pagina unei piețe** | Grafic de probabilitate în timp (din events), panou de tranzacționare, panou de lichiditate, pozițiile mele, istoric de activitate live |
| **Creare piață** | Formular: feed (din cele permise), strike, data expirării, lichiditate inițială, titlu și descriere (urcate pe IPFS) |
| **Demo** (doar pe Anvil) | Schimbarea prețului din `MockPriceFeed`, „salt în timp” (`evm_increaseTime`), pentru prezentare |

### 8.2 Funcționalități legate de cerințe

| Cerință | Implementare |
|---|---|
| Librărie web3 + provider, adresă, balanță | `ethers.BrowserProvider(window.ethereum)`, `getSigner()`, `getBalance()`, reacție la `accountsChanged` / `chainChanged` |
| Inițierea tranzacțiilor | `buy`, `sell`, `addLiquidity`, `createMarket`, `redeem`, `resolve` etc. prin `ethers.Contract` cu signer |
| **Events (Observer)** | `contract.on("Bought", ...)` pentru actualizări live; `queryFilter` pentru istoric și grafic; deduplicare după `txHash + logIndex` |
| **Analiza gas** | `estimateGas` înainte de trimitere, cost afișat în ETH și în USD (prin feed-ul ETH/USD), `gasLimit = estimare × 1.2`, limită maximă de cost setată de utilizator |
| **Starea tranzacțiilor** | stări `idle → semnare → pending → confirmată / eșuată`, link Etherscan pe Sepolia; decodarea erorilor: respins de utilizator (`ACTION_REJECTED`), custom errors (`SlippageExceeded`, `TradingClosed`...), Panic |

### 8.3 Structura frontend-ului

```
frontend/src/
├── abi/                    # ABI-uri copiate din contracts/out
├── config/
│   ├── networks.js         # chainId, nume, rpc, explorer
│   └── addresses.<chainId>.json
├── lib/
│   ├── contracts.js        # instante Contract pt reteaua curenta
│   ├── errors.js           # decodare erori
│   ├── gas.js              # estimare si cost
│   ├── ipfs.js             # upload / citire metadata
│   ├── oracle.js           # gasire roundId pt resolve
│   ├── amount.js           # text din input -> bigint
│   └── format.js
├── hooks/
│   ├── useWallet.js
│   ├── useTx.js
│   ├── useMarkets.js
│   └── useMarket.js
└── components/
    ├── Header.jsx  MarketList.jsx  MarketCard.jsx  MarketPage.jsx
    ├── TradePanel.jsx  LiquidityPanel.jsx  PositionPanel.jsx
    ├── ActivityFeed.jsx  PriceChart.jsx  TxStatus.jsx
    ├── CreateMarketForm.jsx  DemoPanel.jsx
```

---

## 9. Metadata pe IPFS

La creare, frontend-ul urcă pe IPFS (prin Pinata) un JSON de forma:

```json
{
  "name": "ETH peste 4000 $ la 31 ianuarie 2027?",
  "description": "Piata se rezolva DA daca primul pret ETH/USD Chainlink publicat dupa 31.01.2027 12:00 UTC este >= 4000 USD.",
  "image": "ipfs://<cid-imagine-optional>",
  "properties": {
    "asset": "ETH/USD",
    "strike": "4000",
    "expiry": 1801396800
  }
}
```

- CID-ul se trimite la `createMarket` și se salvează în `OutcomeToken`.
- `uri(id)` întoarce `ipfs://<cid>`, ca orice wallet sau marketplace să poată afișa tokenurile.
- Frontend-ul citește metadata printr-un gateway (`https://gateway.pinata.cloud/ipfs/<cid>`).
- Termenii pieței (strike, expiry, feed) sunt **on-chain**. IPFS conține doar textul descriptiv, deci nu poate fi folosit pentru a schimba regulile.

---

## 10. Rețele și deploy

| Rețea | chainId | Price feed | Script |
|---|---|---|---|
| Anvil | 31337 | `MockPriceFeed` (8 zecimale) | `script/DeployLocal.s.sol`: deploy complet + 2-3 piețe demo |
| Anvil fork Sepolia | 31337 | feed-ul real Sepolia | `anvil --fork-url $SEPOLIA_RPC_URL --chain-id 31337` |
| Sepolia | 11155111 | ETH/USD `0x694AA1769357215DE4FAC081bf1f309aDC325306`<br>BTC/USD `0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43` | `script/Deploy.s.sol` + `--verify` pe Etherscan |

Ordinea de deploy:
1. `PredictionMarket` (implementarea);
2. `MarketFactory(implementation)`, care face în constructor `new OutcomeToken(address(this))`;
3. `setFeedAllowed(feed, true)`;
4. (pe local) `createMarket(...)` pentru piețele demo.

Scripturile scriu adresele în `contracts/deployments/<chainId>.json`, iar `scripts/sync-frontend.sh` le copiază în frontend împreună cu ABI-urile.

---

## 11. Strategia de testare

| Tip | Fișier | Ce verifică |
|---|---|---|
| Unit | `AMMMath.t.sol` | formulele pe exemple calculate de mână (exemplul din §4) |
| Fuzz | `AMMMath.t.sol` | `buy` urmat de `sell` nu dă profit; prețul rămâne în (0, 1); `out < rezerva` |
| Unit | `OutcomeToken.t.sol`, `MarketFactory.t.sol` | permisiuni, id-uri, uri, whitelist feed, validarea parametrilor |
| Unit | `MarketTrading.t.sol` | buy, sell, slippage, split, merge, events emise |
| Unit | `MarketLiquidity.t.sol` | adăugare și retragere de lichiditate (prețul nu se schimbă), comisioane LP, `claimFees`, `pendingFees`, events emise |
| Unit | `MarketResolution.t.sol` | round valid sau invalid, prea devreme, cancel, redeem în ambele stări |
| Securitate | `Security.t.sol` | reentrancy prin `onERC1155Received` și prin `receive`, mint neautorizat, feed nepermis, `initialize` de două ori, implementare blocată |
| **Invariant** | `invariant/Invariant.t.sol` | invarianții din §6.2 după secvențe aleatoare de acțiuni |
| Fork | `Fork.t.sol` | citirea feed-ului real Sepolia și `resolve` pe un round real |
| Gaz | `.gas-snapshot`, `forge test --gas-report` | cost clonă vs. `new`, cost per operație |

Obiectiv: `forge coverage` peste 90% pe `src/`.

---

## 12. Securitate

| Risc | Măsură |
|---|---|
| **Re-entrancy** | Mint-ul ERC-1155 apelează `onERC1155Received` la destinatar, deci și `buy` are un punct de reintrare. Peste tot: checks-effects-interactions + `nonReentrant` (`ReentrancyGuardTransient`) |
| Manipularea rezolvării | validarea „primul round după expiry” (§6.8) și whitelist de feed-uri în factory |
| Preț vechi / oracol oprit | `MAX_ORACLE_DELAY` și calea `cancel()` după 3 zile |
| Mint neautorizat | `OutcomeToken` verifică `marketOf[id / 2] == msg.sender`; doar factory înregistrează piețe |
| Inițializarea clonei de altcineva | factory clonează și inițializează **în aceeași tranzacție**; implementarea are `_disableInitializers()` în constructor |
| Slippage / front-running | `minTokensOut` / `minEthOut` setate din frontend (toleranță configurabilă) |
| Rotunjiri exploatabile | toate rotunjirile sunt în favoarea pool-ului; verificat cu fuzz și invariant |
| DoS la plăți | pull payments (`redeem`, `claimFees`), fără bucle peste utilizatori |
| Tranzacționare după ce rezultatul e cunoscut | trading-ul se închide la `expiry`, adică exact momentul prețului de rezolvare |

---

## 13. Acoperirea cerințelor

### Partea 1: Smart contracts

**Obligatorii**

| Cerință | Unde |
|---|---|
| Tipuri Solidity (mapping, address) | `shares`, `feeDebt`, `claimable` (MarketBase); `allowedFeeds`, `markets` (Factory); `marketOf`, `metadataCid` (OutcomeToken) |
| Events | toate events din `IPredictionMarket`, `IOutcomeToken`, `MarketFactory` |
| Modifiers | `beforeExpiry`, `inState`, `validOutcome`, `nonZero` (MarketBase); `onlyFactory`, `onlyMarketOf` (OutcomeToken); `onlyOwner`, `nonReentrant`, `initializer` (OZ) |
| Toate tipurile de funcții | `external` (`buy`), `public` (`priceYes`), `internal` (`_addLiquidity`, în `MarketLiquidity`), `private` (`_settleFees`, în `MarketLiquidity`), `view` (`quoteBuy`), `pure` (`AMMMath.*`, `tokenId`), `payable` (`buy`, `split`, `addLiquidity`, `createMarket`) |
| Transfer de ETH | primire: funcții `payable`; trimitere: `call` în `sell`, `merge`, `redeem`, `claimFees`, `removeLiquidity` |
| Interacțiune între contracte | Factory → OutcomeToken (`new`, `registerMarket`); Factory → Market (`clone`, `initialize{value}`); Market → OutcomeToken (`mint`, `burn`); Market → PriceFeed (`getRoundData`) |
| Deploy | Anvil (`DeployLocal.s.sol`) și Sepolia (`Deploy.s.sol` + verificare Etherscan) |

**Opționale**

| Cerință | Unde |
|---|---|
| Librării | `AMMMath` (proprie); OpenZeppelin `Math`, `Clones` |
| Teste | unit, fuzz, invariant, fork, gas snapshot (Foundry) |
| OOP + pattern-uri | interfețe (3); moștenire multiplă (§5.3); **Minimal Proxy EIP-1167**, **Factory**, **Withdrawal**, Checks-Effects-Interactions |
| Standarde ERC | **ERC-1155** (+ Supply), metadata URI |
| Oracles | **Chainlink Data Feeds** |
| Stocare descentralizată | **IPFS** pentru metadata piețelor |

### Partea 2: Aplicația web3

| Cerință | Unde |
|---|---|
| Obligatoriu: librărie web3, provider, adresă, balanță | `useWallet.js`, `Header.jsx` |
| Obligatoriu: tranzacții (transfer / apel de funcții) | `TradePanel`, `LiquidityPanel`, `CreateMarketForm`, `PositionPanel` |
| Opțional: events (Observer) | `useMarket.js`, `ActivityFeed`, `PriceChart` |
| Opțional: analiza gas | `lib/gas.js` + `GasInfo.jsx`, afișat în fiecare panou înainte de confirmare |
| Opțional: starea tranzacțiilor și excepții | `useTx.js`, `lib/errors.js`, `TxStatus` |

### Argumente pentru bonusul de complexitate
- AMM cu produs constant, implementat de la zero, inclusiv vânzarea cu rezolvarea ecuației de gradul 2;
- lichiditate cu păstrarea prețului și comisioane distribuite fără bucle;
- rezolvare trustless cu validarea round-ului și cale de anulare;
- clone EIP-1167 cu analiză de gaz comparativă;
- invariant testing pe solvabilitate.

---

## 14. Extinderi opționale

Le facem doar dacă rămâne timp, în ordinea asta:

1. **Probabilitate inițială aleasă de creator** (rezerve inițiale inegale).
2. **LP shares ca ERC-20** (transferabile), cu override la `_update` pentru decontarea comisioanelor, ca la `FeeToken` din lab 5.
3. **Comision de protocol** (de ex. 0.5%) către trezoreria factory-ului, retras de owner prin withdrawal.
4. **Rezolvare „optimistă”** pentru evenimente care nu țin de preț: cine propune rezultatul depune o garanție, urmată de o perioadă de dispută.
5. **Piețe cu mai mult de 2 rezultate** (de ex. intervale de preț).

---

## 15. Glosar

| Termen | Explicație |
|---|---|
| **Outcome** | rezultatul posibil al unei piețe: DA (0) sau NU (1) |
| **Acțiune / share de outcome** | token ERC-1155 care valorează 1 ETH dacă outcome-ul lui câștigă |
| **Strike** | pragul de preț din întrebare |
| **Expiry** | momentul la care se compară prețul cu strike-ul și se închide tranzacționarea |
| **AMM** | Automated Market Maker: pool-ul e contrapartea, prețul vine dintr-o formulă |
| **LP / LP shares** | furnizor de lichiditate / partea lui din pool |
| **Slippage** | diferența dintre prețul estimat și cel obținut efectiv |
| **Round (Chainlink)** | o actualizare de preț a feed-ului, cu `roundId`, `answer`, `updatedAt` |
| **Clonă (EIP-1167)** | contract minuscul care face `delegatecall` către o implementare comună |
| **Collateral** | ETH-ul blocat care garantează plata acțiunilor câștigătoare |