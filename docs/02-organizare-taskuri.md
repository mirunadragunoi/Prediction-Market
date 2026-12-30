# 02. Organizarea echipei și a task-urilor

> Documentul spune **cine face ce, în ce ordine și cine pe cine așteaptă**.
> Ce construim e descris în [`01-descriere-proiect.md`](01-descriere-proiect.md).
> Task-urile detaliate ale fiecăruia:
> [`03-taskuri-P1-trading.md`](03-taskuri-P1-trading.md) ·
> [`04-taskuri-P2-lichiditate-factory.md`](04-taskuri-P2-lichiditate-factory.md) ·
> [`05-taskuri-P3-oracol-tranzactii.md`](05-taskuri-P3-oracol-tranzactii.md)

## Cuprins
1. [Echipa și rolurile](#1-echipa-și-rolurile)
2. [Reguli ca să nu ne blocăm](#2-reguli-ca-să-nu-ne-blocăm)
3. [Cine deține ce fișiere](#3-cine-deține-ce-fișiere)
4. [Fazele proiectului](#4-fazele-proiectului)
5. [Toate task-urile](#5-toate-task-urile)
6. [Graful de dependențe](#6-graful-de-dependențe)
7. [Cine acoperă ce cerință](#7-cine-acoperă-ce-cerință)
8. [Echilibrul echipei](#8-echilibrul-echipei)
9. [Git, PR-uri și „gata”](#9-git-pr-uri-și-gata)
10. [Comunicare](#10-comunicare)
11. [Riscuri și plan B](#11-riscuri-și-plan-b)
12. [Jurnal de decizii](#12-jurnal-de-decizii)

---

## 1. Echipa și rolurile

Împărțirea e **verticală**: fiecare persoană deține un modul de contract cu testele lui, partea de frontend care îl folosește, o cerință opțională de frontend și o bucată de deploy/infrastructură. Așa, toți trei pot prezenta și explica smart contracts la evaluare.

| Rol | Nume | Contracte + teste | Frontend | Cerință opțională FE | Deploy / infra |
|---|---|---|---|---|---|
| **P1: Trading (AMM)** | Miruna | `IPredictionMarket`, `MarketBase`, stub-urile modulelor, `PredictionMarket`, `AMMMath`, `MarketTrading`; teste unit, fuzz, invariant | `MarketList`, `MarketCard`, `useMarkets`, `MarketPage`, `TradePanel`, `ActivityFeed`, `PriceChart` | **Events** (Observer) | (prin integrare) |
| **P2: Lichiditate, tokenuri, factory** | Alin Iacob | `IOutcomeToken`, `OutcomeToken`, `MarketFactory`, `MarketLiquidity`; testele lor; analiza de gaz | `lib/ipfs.js`, `CreateMarketForm`, `LiquidityPanel` | **Analiza gas** (`lib/gas.js` + `GasInfo`) | `DeployLocal.s.sol` (v0 și v1), `deployments/31337.json`, `foundry.toml` |
| **P3: Oracol, rezolvare, tranzacții** | Giulia | `IPriceFeed`, `MockPriceFeed`, `MarketResolution`; `BaseTest`, teste de securitate, fork test | structura, `useWallet`, `Header`, `lib/contracts.js`, `PositionPanel`, `lib/oracle.js`, `DemoPanel` | **Starea tranzacțiilor** (`useTx` + `errors.js` + `TxStatus`) | `Deploy.s.sol` (Sepolia + Etherscan), `deployments/11155111.json`, `scripts/sync-frontend.sh` |

Toți trei:
- fac review la PR-urile celorlalți;
- scriu partea lor din documentație;
- participă la prezentare. Fiecare prezintă modulul lui de contract **și** partea de frontend care îl folosește, deci fiecare trebuie să înțeleagă și restul proiectului.

**Arhitectura pe module.** Lichiditatea și comisioanele sunt într-un fișier separat, `MarketLiquidity.sol`, ca fiecare persoană să aibă propriul modul de contract, fără conflicte de merge:

```
MarketBase (P1)         storage comun, modifiers, declaratiile _addLiquidity si _distributeFee
├── MarketTrading (P1)      buy, sell, split, merge, quote, priceYes; apeleaza _distributeFee
├── MarketLiquidity (P2)    addLiquidity, removeLiquidity, claimFees, pendingFees, _addLiquidity, _distributeFee
└── MarketResolution (P3)   resolve, cancel, redeem
PredictionMarket (P1) is MarketTrading, MarketLiquidity, MarketResolution
```

Storage-ul rămâne tot în `MarketBase`, iar API-ul public din `IPredictionMarket` nu se schimbă.

---

## 2. Reguli ca să nu ne blocăm

1. **API-ul se fixează în prima săptămână.** Interfețele (`IPredictionMarket`, `IOutcomeToken`, `IPriceFeed`) și `MarketBase` se scriu în Faza 0 și se aprobă de toți trei. După aceea, **orice modificare** de semnătură, event sau eroare se face doar prin PR marcat `[API]`, aprobat de **toți**. După merge, P3 regenerează ABI-urile (`scripts/sync-frontend.sh`).
2. **Stub-uri de la început.** În Faza 0, P1 creează toate cele trei module (`MarketTrading`, `MarketLiquidity`, `MarketResolution`) cu stub-uri care compilează. Funcțiile încă neimplementate dau `revert NotImplemented()`, iar view-urile întorc valori plauzibile (de ex. `priceYes()` = 50%). Excepții: `_addLiquidity` e implementată simplu (prima depunere), ca `createMarket` să meargă din prima zi, iar `_distributeFee` e goală (comisionul rămâne în contract), ca P1 să poată face `buy` fără să aștepte lichiditatea. Așa:
   - P2 poate face factory-ul și deploy-ul din ziua 3-4;
   - toată lumea poate conecta frontend-ul la contracte reale din prima săptămână;
   - fiecare înlocuiește stub-urile **doar în fișierul lui**.
3. **Fiecare fișier are un singur proprietar** (§3). Dacă ai nevoie de o schimbare în fișierul altcuiva, îi scrii lui sau faci un PR mic pe care îl aprobă el.
4. **Mock-uri în loc de așteptare.** Nu aștepți după oracolul real (folosești `MockPriceFeed`), după piețe demo (scrii singur un `setUp`), după `BaseTest` (setup propriu până e gata) sau după date reale în UI (pui date fictive temporar). Un panou de frontend se poate dezvolta separat și monta temporar în `App.jsx`, până există `MarketPage`.
5. **Componentele comune de frontend se fac devreme**, de proprietarul lor: `lib/contracts.js` (P3, Faza 0), `useTx` + `TxStatus` (P3, început de Faza 1), `lib/gas.js` + `GasInfo` (P2, Faza 1). Toți le folosesc, nimeni nu scrie variante proprii.
6. **`main` merge mereu.** Pe `main` intră doar cod care compilează și trece toate testele.
7. **Spune devreme când ești blocat.** Dacă un task te blochează de mai mult de o zi, scrie în grup imediat, nu la întâlnire.

---

## 3. Cine deține ce fișiere

Căile din `src/`, `test/`, `script/`, `deployments/` sunt în `contracts/`.

| Fișier / folder | Proprietar |
|---|---|
| `src/interfaces/IPredictionMarket.sol` | P1 (modificări doar cu acordul tuturor) |
| `src/interfaces/IOutcomeToken.sol` | P2 (modificări doar cu acordul tuturor) |
| `src/interfaces/IPriceFeed.sol` | P3 (modificări doar cu acordul tuturor) |
| `src/libraries/AMMMath.sol` | P1 |
| `src/market/MarketBase.sol` | P1 (P2 și P3 pot cere adăugiri prin PR `[API]`) |
| `src/market/MarketTrading.sol` | P1 |
| `src/market/MarketLiquidity.sol` | P2 (P1 creează stub-ul în Faza 0) |
| `src/market/MarketResolution.sol` | P3 (P1 creează stub-ul în Faza 0) |
| `src/PredictionMarket.sol` | P1 |
| `src/OutcomeToken.sol`, `src/MarketFactory.sol` | P2 |
| `test/AMMMath.t.sol`, `test/MarketTrading.t.sol`, `test/PredictionMarket.t.sol`, `test/invariant/*` | P1 |
| `test/OutcomeToken.t.sol`, `test/MarketFactory.t.sol`, `test/MarketLiquidity.t.sol` | P2 |
| `test/mocks/MockPriceFeed.sol`, `test/Setup.t.sol`, `test/utils/BaseTest.sol`, `test/attackers/*` | P3 |
| `test/MarketResolution.t.sol`, `test/Security.t.sol`, `test/Fork.t.sol` | P3 |
| `script/DeployLocal.s.sol`, `deployments/31337.json`, `foundry.toml`, `.gas-snapshot` | P2 |
| `script/Deploy.s.sol`, `deployments/11155111.json` | P3 |
| `scripts/sync-frontend.sh` (în rădăcina repo-ului) | P3 |
| `frontend/` (structura, `App.jsx`, `main.jsx`, `package.json`, `vite.config.js`, CSS global) | P3 (dependințele noi se anunță în grup) |
| `frontend/src/abi/*`, `frontend/src/config/addresses.*.json` | generate de `sync-frontend.sh` (P3); nu se editează de mână |
| `frontend/src/config/networks.js`, `lib/contracts.js`, `lib/errors.js`, `lib/oracle.js`, `lib/amount.js` | P3 |
| `frontend/src/hooks/useWallet.js`, `hooks/useTx.js` | P3 |
| `frontend/src/components/Header.jsx`, `TxStatus.jsx`, `PositionPanel.jsx`, `DemoPanel.jsx` | P3 |
| `frontend/src/lib/format.js`, `hooks/useMarkets.js`, `hooks/useMarket.js`, `hooks/useTrade.js` | P1 |
| `frontend/src/components/MarketList.jsx`, `MarketCard.jsx`, `MarketPage.jsx`, `TradePanel.jsx`, `ActivityFeed.jsx`, `PriceChart.jsx`, `market.css` | P1 |
| `frontend/src/lib/gas.js`, `lib/ipfs.js` | P2 |
| `frontend/src/components/GasInfo.jsx`, `CreateMarketForm.jsx`, `LiquidityPanel.jsx` | P2 |
| `README.md`, `docs/01`, `docs/02` | toți (modificări prin PR) |
| `docs/03` + `docs/amm.md` | P1 |
| `docs/04` + `docs/gas.md` | P2 |
| `docs/05` + `docs/deploy.md`, `docs/demo.md`, `docs/img/` | P3 |

---

## 4. Fazele proiectului

Planul e pe **6 săptămâni**. Completați datele în funcție de deadline. Dacă deadline-ul e mai aproape, scurtați Faza 1 și Faza 3, nu Faza 0 și Faza 2. Țineți cont și de sărbători (24 decembrie - 1 ianuarie).

| Fază | Durată | De la | Până la | Milestone (ce trebuie să meargă la final) |
|---|---|---|---|---|
| **0. Fundația** | săpt. 1 | ____ | ____ | **M0:** `forge build` trece cu stub-uri în toate cele 3 module; `DeployLocal` face deploy pe anvil; frontend-ul se conectează la MetaMask și afișează adresa, balanța și numărul de piețe din factory |
| **1. Implementare în paralel** | săpt. 2-3 | ____ | ____ | **M1:** nicio funcție nu mai dă `NotImplemented`; fiecare modul are teste unitare care trec, inclusiv securitate; frontend-ul are lista piețelor, `useTx` + `TxStatus` și `GasInfo` |
| **2. Integrare** | săpt. 4 | ____ | ____ | **M2:** fluxul complet **din frontend, pe anvil**: creare piață → cumpărare/vânzare → lichiditate → schimbare preț mock + salt în timp → resolve → redeem → claim fees |
| **3. Avansate** | săpt. 5 | ____ | ____ | **M3:** invariant tests, analiză de gaz, grafic de preț, deploy **verificat pe Sepolia** + fork test, frontend-ul merge și pe Sepolia |
| **4. Finalizare** | săpt. 6 | ____ | ____ | **M4:** documentație completă, scenariu de demo repetat, prezentare gata, bug-uri rezolvate |

**Întâlniri obligatorii:**
- **Kick-off** (ziua 1): citiți împreună `01-descriere-proiect.md`, vă împărțiți rolurile, completați datele.
- **API review** (ziua 2-3): aprobați P1-01, P2-01 și P3-01. După întâlnirea asta, API-ul e fixat.
- **Integrare** (început de Faza 2): rulați împreună fluxul complet și notați bug-urile ca Issues.
- **Repetiție demo** (Faza 4): de cel puțin două ori.

---

## 5. Toate task-urile

Legendă: **Depinde de** = nu poți începe (sau termina) înainte să fie gata acel task. **Deblochează** = cine te așteaptă. ⚠️ = urgent (drum critic). 🔒 = **blocant**: componentă comună folosită de toți, de făcut primul.

### Faza 0: Fundația

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-01 | ⚠️ `IPredictionMarket`, `MarketBase`, stub-uri `MarketTrading` / `MarketLiquidity` / `MarketResolution`, `PredictionMarket` | P1 | (nimic) | **toată lumea**: P1-04, P2-02, P2-04, P3-04, P3-07 |
| P1-02 | `AMMMath` (inclusiv calculele de lichiditate) + teste unit și fuzz | P1 | (nimic) | P1-03, P2-04 |
| P2-01 | ⚠️ `IOutcomeToken` + `OutcomeToken` complet + teste | P2 | (nimic) | P1-03, P1-04, P2-02, P2-04 |
| P2-02 | ⚠️ `MarketFactory` complet (clone, whitelist feed) + teste | P2 | P1-01, P2-01 | P2-03, P3-05 |
| P2-03 | ⚠️ `DeployLocal` v0 + `deployments/31337.json` + `fs_permissions` | P2 | P2-02, P3-01 | P3-04 |
| P3-01 | ⚠️ `IPriceFeed` + `MockPriceFeed` (ziua 1-2) | P3 | (nimic) | P2-03, P3-05 |
| P3-02 | Structura frontend-ului + `config/networks.js` | P3 | (nimic) | P3-03, P3-04 |
| P3-03 | `useWallet` + `Header` (adresă, balanță, rețea) | P3 | P3-02 | P2-06, P3-06 |
| P3-04 | ⚠️ 🔒 `scripts/sync-frontend.sh` + `lib/contracts.js` | P3 | P3-02, P1-01 (ABI), P2-03 (adrese) | P1-06, P2-06, P3-10 |

### Faza 1: Implementare în paralel

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-03 | `buy`, `sell`, `quoteBuy`, `quoteSell`, `priceYes` | P1 | P1-02, P2-01 | P1-10, P2-05, P2-08, P3-08 |
| P1-04 | `split`, `merge` | P1 | P1-01, P2-01 | P1-10, P2-08 |
| P1-05 | `MarketTrading.t.sol` complet (events, revert-uri, cazuri limită) | P1 | P3-05 | M1 |
| P1-06 | `MarketList` + `MarketCard` + `useMarkets` + `lib/format.js` | P1 | P3-04 | P1-07 |
| P2-04 | `MarketLiquidity`: lichiditate, comisioane, `claimFees`, `pendingFees` | P2 | P1-01, P1-02, P2-01 | P1-10, P2-05, P2-08, P2-09, P3-08 |
| P2-05 | `MarketLiquidity.t.sol` complet | P2 | P2-04, P3-05, P1-03 | M1 |
| P2-06 | 🔒 `lib/gas.js` + `GasInfo` (estimare, cost ETH/USD, limită) | P2 | P3-03, P3-04 | P1-07, P2-07, P2-09 |
| P3-05 | `BaseTest.sol`: setup comun (factory + feed mock + piață + utilizatori) | P3 | P2-02, P3-01 | P1-05, P2-05, P3-07, P3-08 |
| P3-06 | 🔒 `useTx` + `lib/errors.js` + `TxStatus` | P3 | P3-03 | P1-07, P2-07, P2-09, P3-09, P3-10 |
| P3-07 | `MarketResolution`: `resolve`, `cancel`, `redeem` + teste | P3 | P1-01, P3-05 | P1-10, P2-08, P3-08, P3-09, P3-13 |
| P3-08 | `Security.t.sol` + `ReentrancyAttacker` | P3 | P3-05, P1-03, P2-04, P3-07 | M1 |

### Faza 2: Integrare

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-07 | `MarketPage` (layout-ul paginii) + `TradePanel` (quote, slippage, buy/sell) | P1 | P1-06, P3-06, P2-06 | P1-08, P2-09, P3-09 |
| P1-08 | Events: `useMarket` (istoric + live) + `ActivityFeed` | P1 | P1-07 | P1-11 |
| P1-09 | Integrare: bug-uri în trading, review la PR-urile de frontend | P1 | P2-08 | M2 |
| P2-07 | `lib/ipfs.js` + `CreateMarketForm` | P2 | P2-06, P3-06 | M2 |
| P2-08 | `DeployLocal` v1: piețe demo în stări diferite + integrare | P2 | P1-03, P1-04, P2-04, P3-07 | P1-09, P3-11 |
| P2-09 | `LiquidityPanel` (add/remove, shares, claim fees) | P2 | P1-07, P2-04, P2-06, P3-06 | P3-11 |
| P3-09 | `PositionPanel` + `lib/oracle.js` (roundId, resolve, cancel, redeem) | P3 | P1-07, P3-06, P3-07 | P3-11 |
| P3-10 | `DemoPanel` (preț mock + `evm_increaseTime`) | P3 | P3-04, P3-06 | P3-11 |
| P3-11 | Testarea fluxului complet din UI pe anvil, lista de bug-uri | P3 | P2-08, P2-09, P3-09, P3-10 | M2 |

### Faza 3: Avansate

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-10 | Invariant tests (`Handler` + `Invariant.t.sol`) | P1 | P1-03, P1-04, P2-04, P3-07 | M3 |
| P1-11 | `PriceChart` din events | P1 | P1-08 | M3 |
| P2-10 | Analiza de gaz pe contracte (clonă vs. `new`, packing, gas report) → `docs/gas.md` | P2 | M2 | M3 |
| P3-12 | `Deploy.s.sol` pe Sepolia + verificare Etherscan + `deployments/11155111.json` + Sepolia în frontend | P3 | M2 | M3 |
| P3-13 | `Fork.t.sol` pe feed-ul real Sepolia | P3 | P3-07 | M3 |

### Faza 4: Finalizare

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-12 | `docs/amm.md` + slide-urile despre AMM | P1 | M3 | M4 |
| P2-11 | `docs/gas.md` finalizat + slide-uri despre factory, ERC-1155, lichiditate, gaz | P2 | M3 | M4 |
| P3-14 | `docs/deploy.md` + `docs/demo.md` (scenariul de demo) + slide-uri despre oracol și securitate | P3 | M3 | M4 |

---

## 6. Graful de dependențe

```mermaid
flowchart TD
    subgraph F0[Faza 0]
        P1_01[P1-01 interfata + base + stub-uri]
        P1_02[P1-02 AMMMath]
        P2_01[P2-01 OutcomeToken]
        P2_02[P2-02 MarketFactory]
        P2_03[P2-03 DeployLocal v0]
        P3_01[P3-01 IPriceFeed + mock]
        P3_02[P3-02 structura FE]
        P3_03[P3-03 wallet]
        P3_04[P3-04 sync + contracts.js]
    end
    subgraph F1[Faza 1]
        P1_03[P1-03 buy/sell]
        P1_04[P1-04 split/merge]
        P1_05[P1-05 teste trading]
        P1_06[P1-06 lista piete]
        P2_04[P2-04 MarketLiquidity]
        P2_05[P2-05 teste lichiditate]
        P2_06[P2-06 gas.js + GasInfo]
        P3_05[P3-05 BaseTest]
        P3_06[P3-06 useTx + erori]
        P3_07[P3-07 MarketResolution]
        P3_08[P3-08 securitate]
    end
    subgraph F2[Faza 2]
        P1_07[P1-07 pagina piata + trade]
        P1_08[P1-08 events]
        P1_09[P1-09 integrare]
        P2_07[P2-07 IPFS + creare piata]
        P2_08[P2-08 DeployLocal v1]
        P2_09[P2-09 LiquidityPanel]
        P3_09[P3-09 pozitii + resolve]
        P3_10[P3-10 DemoPanel]
        P3_11[P3-11 test flux UI]
    end
    subgraph F3[Faza 3]
        P1_10[P1-10 invariant]
        P1_11[P1-11 PriceChart]
        P3_13[P3-13 fork test]
    end

    P1_01 --> P2_02
    P2_01 --> P2_02
    P2_02 --> P2_03
    P3_01 --> P2_03
    P2_03 --> P3_04
    P1_01 --> P3_04
    P3_02 --> P3_04
    P3_02 --> P3_03
    P1_01 --> P1_04
    P2_01 --> P1_04
    P1_02 --> P1_03
    P2_01 --> P1_03
    P1_01 --> P2_04
    P1_02 --> P2_04
    P2_01 --> P2_04
    P2_02 --> P3_05
    P3_01 --> P3_05
    P3_05 --> P1_05
    P3_05 --> P2_05
    P2_04 --> P2_05
    P1_03 --> P2_05
    P1_01 --> P3_07
    P3_05 --> P3_07
    P3_05 --> P3_08
    P1_03 --> P3_08
    P2_04 --> P3_08
    P3_07 --> P3_08
    P3_03 --> P3_06
    P3_03 --> P2_06
    P3_04 --> P2_06
    P3_04 --> P1_06
    P1_06 --> P1_07
    P3_06 --> P1_07
    P2_06 --> P1_07
    P1_07 --> P1_08
    P2_06 --> P2_07
    P3_06 --> P2_07
    P1_03 --> P2_08
    P1_04 --> P2_08
    P2_04 --> P2_08
    P3_07 --> P2_08
    P1_07 --> P2_09
    P2_04 --> P2_09
    P2_06 --> P2_09
    P3_06 --> P2_09
    P1_07 --> P3_09
    P3_06 --> P3_09
    P3_07 --> P3_09
    P3_04 --> P3_10
    P3_06 --> P3_10
    P2_08 --> P1_09
    P2_08 --> P3_11
    P2_09 --> P3_11
    P3_09 --> P3_11
    P3_10 --> P3_11
    P1_03 --> P1_10
    P1_04 --> P1_10
    P2_04 --> P1_10
    P3_07 --> P1_10
    P1_08 --> P1_11
    P3_07 --> P3_13
```

Task-urile din Faza 3 care depind doar de un milestone (P2-10, P3-12) și cele din Faza 4 nu apar în graf.

**Drumul critic:** **P1-01 → P2-02 → P2-03 → P3-04** (interfețe → factory → deploy local → `contracts.js` în frontend). Intrările lui, P2-01 (`OutcomeToken`) și P3-01 (`MockPriceFeed`), sunt mici și se fac în zilele 1-2. Dacă vreunul dintre aceste task-uri întârzie, întârzie toată echipa, deci sunt **primele de făcut în săptămâna 1**. Imediat după ele vin componentele comune 🔒: `useTx` (P3-06) și `GasInfo` (P2-06), de care depind toate panourile din Faza 2.

**Unde poate apărea blocaj și cum îl evităm:**

| Cine așteaptă | După ce | Ce face între timp |
|---|---|---|
| P1 (P1-01 importă `IOutcomeToken` și `IPriceFeed`) | P2-01 | `IPriceFeed` există deja din setup; `IOutcomeToken` îl creează temporar din `01` §7.2, iar P2 îl preia; face P1-02 `AMMMath`, care nu depinde de nimic |
| P1 (P1-03 are nevoie de mint) | P2-01 `OutcomeToken` | face P1-02. P2-01 e mic (1-2 zile) |
| P2 (factory-ul are nevoie de `initialize`) | P1-01 | scrie `OutcomeToken` (P2-01) |
| P2 (deploy-ul are nevoie de `MockPriceFeed`) | P3-01 | mock-ul există deja din setup, P3-01 doar îl completează; până la merge, P2 folosește versiunea de pe `main` |
| P2 (lichiditatea are nevoie de `calcAddLiquidity`) | P1-02 | scrie `_settleFees`, `claimFees`, `pendingFees` și `_distributeFee`, care nu depind de AMMMath |
| P3 (are nevoie de adrese reale) | P2-03 | face wallet-ul (P3-03), `sync-frontend.sh` și `contracts.js` cu adrese fictive în config |
| P3 (`MarketResolution` are nevoie de `BaseTest`) | P2-02 → P3-05 | scrie `resolve` cu un `setUp` propriu, care face `new PredictionMarket` printr-o clonă manuală |
| Toți (teste pe sistemul complet) | P3-05 `BaseTest` | până atunci folosesc un `setUp` propriu, simplu |
| Toți (panourile din Faza 2 trimit tx) | P3-06 `useTx`, P2-06 `GasInfo` | lucrează pe partea de citire a panoului; P3-06 și P2-06 sunt primele task-uri FE din Faza 1 |
| P2, P3 (`LiquidityPanel`, `PositionPanel` stau în pagina pieței) | P1-07 `MarketPage` | dezvoltă panoul separat, montat temporar în `App.jsx` cu o adresă de piață fixă; `MarketPage` e primul task al lui P1 din Faza 2 |
| Toți (funcții reale în UI) | P1-03..04, P2-04, P3-07 | lucrează pe stub-uri: revert-ul `NotImplemented` e un test bun pentru decodarea erorilor |

---

## 7. Cine acoperă ce cerință

### Partea 1: Smart contracts

| Cerință | Cine | Task |
|---|---|---|
| Mappings, address | P1, P2, P3 | P1-01 (`shares` în `MarketBase`), P2-01 (`marketOf`, `metadataCid`), P2-02 (`allowedFeeds`, `isMarket`), P2-04 (`feeDebt`, `claimable`), P3-01 (adresa feed-ului) |
| Events | P1, P2, P3 | P1-01 (events din interfață), P1-03 (`Bought`, `Sold`), P2-01, P2-02, P2-04 (`LiquidityAdded`, `FeesClaimed`), P3-07 (`MarketResolved`, `Redeemed`) |
| Modifiers | P1, P2, P3 | P1-01 (`beforeExpiry`, `inState`...), P2-01 (`onlyFactory`, `onlyMarketOf`), P3-07 (folosește `inState`, `nonReentrant`) |
| Toate tipurile de funcții | P1, P2 | P1-01..04 (`external` `buy`, `public` `priceYes`, `pure` în `AMMMath`, `payable`), P2-04 (`internal` `_addLiquidity`, `private` `_settleFees`, `view` `pendingFees`) |
| Transfer de ETH | P1, P2, P3 | P1-03/04 (`sell`, `merge`), P2-04 (`removeLiquidity`, `claimFees`), P3-07 (`redeem`) |
| Interacțiune între contracte | P1, P2, P3 | P2-02 (factory → token, factory → market), P1-03 (market → token), P3-07 (market → oracol) |
| Deploy local / testnet | P2, P3 | P2-03, P2-08 (anvil), P3-12 (Sepolia) |
| *Opț.* Librării | P1 | P1-02 |
| *Opț.* Teste | toți | P1-02, P1-05, P1-10 (unit, fuzz, invariant); P2-01, P2-02, P2-05, P2-10 (unit, gas); P3-07, P3-08, P3-13 (unit, securitate, fork) |
| *Opț.* OOP + pattern-uri | P1, P2, P3 | P1-01 (moștenire multiplă pe 3 module), P2-02 (Factory + Proxy EIP-1167), P2-04 și P3-07 (Withdrawal), P3-08 (CEI verificat) |
| *Opț.* ERC | P2 | P2-01 (ERC-1155) |
| *Opț.* Oracles | P3 | P3-01, P3-07, P3-13 |
| *Opț.* IPFS | P2 | P2-01 (`uri`), P2-07 (upload) |

### Partea 2: Aplicația web3

| Cerință | Cine | Task |
|---|---|---|
| Web3: provider, adresă, balanță | P3 | P3-03 |
| Web3: tranzacții | toți | P1-07 (`TradePanel`), P2-07 (`CreateMarketForm`), P2-09 (`LiquidityPanel`), P3-09 (`PositionPanel`), P3-10 (`DemoPanel`) |
| *Opț.* Events (Observer) | P1 | P1-08, P1-11 |
| *Opț.* Analiza gas | P2 | P2-06 (frontend), P2-10 (contracte) |
| *Opț.* Starea tranzacțiilor | P3 | P3-06 |

---

## 8. Echilibrul echipei

Numărul de task-uri pe persoană și fază. Procentul contracte / frontend e estimat după **efort**, nu după numărul de task-uri: deploy-ul și scripturile sunt socotite la contracte, iar integrarea și documentația sunt împărțite pe măsura conținutului.

| Persoană | F0 | F1 | F2 | F3 | F4 | Total | Contracte / frontend (aprox.) |
|---|---|---|---|---|---|---|---|
| P1 | 2 | 4 | 3 | 2 | 1 | 12 | ~60% / 40% |
| P2 | 3 | 3 | 3 | 1 | 1 | 11 | ~65% / 35% |
| P3 | 4 | 4 | 3 | 2 | 1 | 14 | ~60% / 40% |

La P3, 6 din 14 task-uri sunt de frontend, dar cele din Faza 0 (structură, wallet) sunt mici, iar cele de contracte (`MarketResolution`, securitate, deploy Sepolia, fork) sunt mari. Dacă în practică P3 rămâne în urmă pe contracte, P1 poate prelua `PriceChart` sau P2 poate prelua `DemoPanel`.

**Ce poate prezenta fiecare la evaluare:**

| Persoană | Cerințe obligatorii | Cerințe opționale |
|---|---|---|
| P1 | tipuri de funcții (`external`, `public`, `pure`, `payable`), modifiers, events, transfer ETH (`sell`, `merge`), interacțiune market → token; web3: tranzacții (`TradePanel`) | librării (`AMMMath`), teste unit + fuzz + invariant, OOP (moștenire multiplă), **Events (Observer)** |
| P2 | mappings + address, events, modifiers (`onlyFactory`), tipuri de funcții (`internal`, `private`), transfer ETH (`claimFees`, `removeLiquidity`), interacțiune factory → token / market, deploy local; web3: tranzacții (`CreateMarketForm`, `LiquidityPanel`) | ERC-1155, Factory + EIP-1167, Withdrawal, IPFS, teste unit, **Analiza gas** (frontend + contracte) |
| P3 | transfer ETH (`redeem`), interacțiune market → oracol, deploy pe Sepolia + verificare; web3: provider, adresă, balanță (`Header`), tranzacții (`PositionPanel`) | Oracles (Chainlink), Withdrawal, teste de securitate + fork, **Starea tranzacțiilor** |

---

## 9. Git, PR-uri și „gata”

**Branch-uri:** `feature/<ID>-<descriere>`, de ex. `feature/P1-03-buy-sell`.

**Commit-uri:** încep cu ID-ul task-ului, de ex. `P1-03 buy si quoteBuy cu teste`.

**PR-uri:**
- Titlul e ID-ul și descrierea: `P1-03 buy/sell`.
- În descriere: ce s-a făcut, cum se testează și orice abatere de la `01-descriere-proiect.md`.
- E nevoie de **cel puțin un review** de la un coleg. Pentru PR-urile `[API]`, de la **amândoi**.
- Merge doar dacă `forge build && forge test` trec (și `npm run build` pentru frontend).

**Un task e „gata” când:**
- [ ] codul compilează și toate testele trec (inclusiv ale celorlalți);
- [ ] are teste noi pentru ce s-a adăugat (pentru contracte);
- [ ] comentariile respectă stilul echipei: română fără diacritice, scurte, la persoana 1, titluri de tip `// buy`;
- [ ] componentele de frontend folosesc `useTx`, `GasInfo` și `lib/contracts.js`, nu variante proprii;
- [ ] PR-ul a fost aprobat și făcut merge în `main`;
- [ ] dacă s-a schimbat API-ul, ABI-urile din frontend sunt regenerate (`scripts/sync-frontend.sh`);
- [ ] task-ul e bifat în fișierul personal din `docs/`.

**Opțional, dar util:** creați un GitHub Project (board Kanban) cu câte un Issue pentru fiecare ID din §5 și coloanele To do / In progress / Review / Done.

---

## 10. Comunicare

- **Zilnic**, un mesaj scurt în grup: *ce am făcut, ce fac azi, ce mă blochează*.
- **De două ori pe săptămână**, întâlnire de 20-30 de minute (de ex. luni și joi): ce s-a terminat, ce urmează, blocaje.
- Orice întrebare despre API sau formule se discută **în grup**, nu în privat, ca să știe toată lumea.
- Când termini un task care deblochează pe altcineva (coloana „Deblochează”), îl anunți direct.
- Deciziile importante (schimbare de API, renunțare la o funcționalitate) se notează în §12 de mai jos.

---

## 11. Riscuri și plan B

| Risc | Plan B |
|---|---|
| Formula de vânzare cu `sqrt` dă probleme de rotunjire | P1 implementează vânzarea „după ETH dorit”: utilizatorul spune câți ETH vrea, iar contractul calculează câte acțiuni îi ia, fără `sqrt` (`a = ceilDiv(k, rA - r) - rO + r`), cu `maxTokensIn` ca protecție |
| Lichiditatea cu tokenuri trimise înapoi e prea complicată | P2 face varianta simplificată: `addLiquidity` permisă doar cât pool-ul e echilibrat sau doar de creator. Se notează ca limitare |
| Conflicte între module la storage | storage-ul stă **doar** în `MarketBase`; orice variabilă nouă se adaugă prin PR `[API]` la P1, niciodată în `MarketTrading` / `MarketLiquidity` / `MarketResolution` |
| ETH insuficient pe Sepolia (faucet) | demo-ul principal e pe anvil; pe Sepolia se face doar deploy-ul, verificarea și câteva tranzacții |
| Pinata / IPFS nu merge în frontend | metadata se urcă manual din interfața Pinata și CID-ul se lipește în formular |
| Cineva e indisponibil o săptămână | task-urile sunt mici și au proprietar clar; ceilalți preiau după ordinea de prioritate de pe drumul critic |
| Rămânem în urmă | tăiem din extinderi și din Faza 3 în ordinea: grafic → DemoPanel → Fork test. **Nu tăiem** din testele de bază și din fluxul complet |

---

## 12. Jurnal de decizii

| Data | Decizie | Cine a decis |
|---|---|---|
| ____ | Am ales tema: Prediction Market cu AMM (#6 + #13) | toți |
| 18.12.2026 | Împărțire verticală pe 3 module: `MarketTrading` (P1), `MarketLiquidity` (P2, lichiditatea și comisioanele ies din `MarketTrading`), `MarketResolution` (P3); fiecare are modul de contract + frontend + cerință opțională FE + deploy | toți |
| 18.12.2026 | `resolve` apelează `getRoundData(roundId - 1)` cu `try/catch` și tratează revert-ul pe un round inexistent ca `InvalidRound` (P3-01, P3-07) | toți |
| 18.12.2026 | `_distributeFee` nu face nimic dacă `totalShares == 0` (P2-04) | toți |
| 27.12.2026 | `LOCKED_SHARES = 1000` în `MarketBase`: la prima depunere 1000 de shares se blochează pe `address(0)` (incluse în `totalShares`), creatorul primește `amount - LOCKED_SHARES`; `amount <= LOCKED_SHARES` → `InsufficientShares` (P1-01, P2-04) | toți |
| 27.12.2026 | Partea de comisioane a celor 1000 de shares blocate rămâne în contract (praf, neglijabil) (P2-04) | toți |
| 27.12.2026 | `buy`, `sell`, `quoteBuy`, `quoteSell` dau `NoLiquidity` când `totalShares <= LOCKED_SHARES` (P1-03) | toți |
| 27.12.2026 | `[API]` `addLiquidity(uint256 minShares)` și `removeLiquidity(uint256 sharesToBurn, uint256 minEthOut)`, cu `SlippageExceeded` refolosită; după rezolvare `minEthOut = 0`, retragerea dă doar tokenuri (P1-01, P2-04) | toți |
| ____ | | |
