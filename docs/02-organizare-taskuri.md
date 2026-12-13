# 02. Organizarea echipei și a task-urilor

> Documentul spune **cine face ce, în ce ordine și cine pe cine așteaptă**.
> Ce construim e descris în [`01-descriere-proiect.md`](01-descriere-proiect.md).
> Task-urile detaliate ale fiecăruia:
> [`03-taskuri-P1-core-amm.md`](03-taskuri-P1-core-amm.md) ·
> [`04-taskuri-P2-infra-oracol.md`](04-taskuri-P2-infra-oracol.md) ·
> [`05-taskuri-P3-frontend.md`](05-taskuri-P3-frontend.md)

## Cuprins
1. [Echipa și rolurile](#1-echipa-și-rolurile)
2. [Reguli ca să nu ne blocăm](#2-reguli-ca-să-nu-ne-blocăm)
3. [Cine deține ce fișiere](#3-cine-deține-ce-fișiere)
4. [Fazele proiectului](#4-fazele-proiectului)
5. [Toate task-urile](#5-toate-task-urile)
6. [Graful de dependențe](#6-graful-de-dependențe)
7. [Cine acoperă ce cerință](#7-cine-acoperă-ce-cerință)
8. [Git, PR-uri și „gata”](#8-git-pr-uri-și-gata)
9. [Comunicare](#9-comunicare)
10. [Riscuri și plan B](#10-riscuri-și-plan-b)

---

## 1. Echipa și rolurile

| Rol | Nume | Responsabilitate principală |
|---|---|---|
| **P1: Core AMM** | _______________ | Interfețele și baza pieței, librăria `AMMMath`, tranzacționarea (buy/sell/split/merge), lichiditatea și comisioanele, invariant tests |
| **P2: Infrastructură și oracol** | _______________ | `OutcomeToken` (ERC-1155), `MarketFactory` (clone), rezolvarea prin Chainlink, scripturile de deploy (Anvil + Sepolia), testele de securitate, analiza de gaz, IPFS |
| **P3: Frontend** | _______________ | Aplicația React: wallet, lista și pagina piețelor, tranzacții, gestionarea erorilor, estimarea gazului, events live |

Toți trei:
- fac review la PR-urile celorlalți;
- scriu partea lor din documentație;
- participă la prezentare. Fiecare prezintă ce a făcut, deci fiecare trebuie să înțeleagă și restul proiectului.

În Faza 3, P1 și P2 preiau și câte o bucată de frontend (P1: grafic + lichiditate; P2: IPFS + creare piață + panou demo), ca P3 să nu rămână cu tot frontend-ul.

---

## 2. Reguli ca să nu ne blocăm

1. **API-ul se fixează în prima săptămână.** Interfețele (`IPredictionMarket`, `IOutcomeToken`) și `MarketBase` se scriu în Faza 0 și se aprobă de toți trei. După aceea, **orice modificare** de semnătură, event sau eroare se face doar prin PR marcat `[API]`, aprobat de **toți**. După merge, P3 regenerează ABI-urile.
2. **Stub-uri de la început.** În Faza 0, toate funcțiile pieței există și compilează. Cele încă neimplementate dau `revert NotImplemented()`, iar view-urile întorc valori plauzibile (de ex. `priceYes()` = 50%). Așa:
   - P2 poate face deploy și factory din ziua 3-4;
   - P3 poate conecta frontend-ul la contracte reale din prima săptămână;
   - fiecare înlocuiește stub-urile **doar în fișierele lui**.
3. **Fiecare fișier are un singur proprietar** (§3). Dacă ai nevoie de o schimbare în fișierul altcuiva, îi scrii lui sau faci un PR mic pe care îl aprobă el.
4. **Mock-uri în loc de așteptare.** Nu aștepți după oracolul real (folosești `MockPriceFeed`), după piețe demo (scrii singur un `setUp`) sau după date reale în UI (pui date fictive temporar).
5. **`main` merge mereu.** Pe `main` intră doar cod care compilează și trece toate testele.
6. **Spune devreme când ești blocat.** Dacă un task te blochează de mai mult de o zi, scrie în grup imediat, nu la întâlnire.

---

## 3. Cine deține ce fișiere

| Fișier / folder | Proprietar |
|---|---|
| `src/interfaces/IPredictionMarket.sol` | P1 (modificări doar cu acordul tuturor) |
| `src/interfaces/IOutcomeToken.sol` | P2 (modificări doar cu acordul tuturor) |
| `src/interfaces/IPriceFeed.sol` | P2 |
| `src/market/MarketBase.sol` | P1 (P2 poate cere adăugiri pentru rezolvare) |
| `src/market/MarketTrading.sol` | P1 |
| `src/market/MarketResolution.sol` | P2 (P1 creează stub-ul în Faza 0) |
| `src/PredictionMarket.sol` | P1 |
| `src/libraries/AMMMath.sol` | P1 |
| `src/OutcomeToken.sol` | P2 |
| `src/MarketFactory.sol` | P2 |
| `test/AMMMath.t.sol`, `test/MarketTrading.t.sol`, `test/invariant/*` | P1 |
| `test/utils/BaseTest.sol`, `test/mocks/*`, `test/attackers/*` | P2 |
| `test/OutcomeToken.t.sol`, `test/MarketFactory.t.sol`, `test/MarketResolution.t.sol`, `test/Security.t.sol`, `test/Fork.t.sol` | P2 |
| `script/*`, `deployments/*`, `scripts/sync-frontend.sh`, `foundry.toml` | P2 |
| `frontend/` (tot, cu excepțiile de mai jos) | P3 |
| `frontend/src/components/LiquidityPanel.jsx`, `PriceChart.jsx` | P1 (din Faza 3) |
| `frontend/src/lib/ipfs.js`, `components/CreateMarketForm.jsx`, `components/DemoPanel.jsx` | P2 (din Faza 3) |
| `README.md`, `docs/01`, `docs/02` | toți (modificări prin PR) |
| `docs/03`, `docs/04`, `docs/05` | fiecare pe al lui |

---

## 4. Fazele proiectului

Planul e pe **6 săptămâni**. Completați datele în funcție de deadline. Dacă deadline-ul e mai aproape, scurtați Faza 1 și Faza 3, nu Faza 0 și Faza 2. Țineți cont și de sărbători (24 decembrie - 1 ianuarie).

| Fază | Durată | De la | Până la | Milestone (ce trebuie să meargă la final) |
|---|---|---|---|---|
| **0. Fundația** | săpt. 1 | ____ | ____ | **M0:** `forge build` trece cu stub-uri; `DeployLocal` face deploy pe anvil; frontend-ul se conectează la MetaMask și afișează adresa, balanța și numărul de piețe din factory |
| **1. Implementare în paralel** | săpt. 2-3 | ____ | ____ | **M1:** nicio funcție nu mai dă `NotImplemented`; fiecare contract are teste unitare care trec; frontend-ul are toate ecranele (unele cu date fictive) |
| **2. Integrare** | săpt. 4 | ____ | ____ | **M2:** fluxul complet **din frontend, pe anvil**: creare piață → cumpărare/vânzare → lichiditate → schimbare preț mock + salt în timp → resolve → redeem → claim fees |
| **3. Avansate** | săpt. 5 | ____ | ____ | **M3:** invariant tests, analiză de gaz, IPFS funcțional, deploy **verificat pe Sepolia**, frontend-ul merge și pe Sepolia |
| **4. Finalizare** | săpt. 6 | ____ | ____ | **M4:** documentație completă, scenariu de demo repetat, prezentare gata, bug-uri rezolvate |

**Întâlniri obligatorii:**
- **Kick-off** (ziua 1): citiți împreună `01-descriere-proiect.md`, vă împărțiți rolurile, completați datele.
- **API review** (ziua 2-3): aprobați P1-01 și P2-01. După întâlnirea asta, API-ul e fixat.
- **Integrare** (început de Faza 2): rulați împreună fluxul complet și notați bug-urile ca Issues.
- **Repetiție demo** (Faza 4): de cel puțin două ori.

---

## 5. Toate task-urile

Legendă: **Depinde de** = nu poți începe (sau termina) înainte să fie gata acel task. **Deblochează** = cine te așteaptă.

### Faza 0: Fundația

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-01 | `IPredictionMarket`, `MarketBase`, stub-uri `MarketTrading` / `MarketResolution` / `PredictionMarket` | P1 | (nimic) | **toată lumea** (P2-02, P2-03, P2-05, P3-03) |
| P2-01 | `IOutcomeToken` + `OutcomeToken` complet + teste | P2 | (nimic) | P1-03, P2-02 |
| P2-02 | `MarketFactory` complet (clone, whitelist feed) + teste | P2 | P1-01, P2-01 | P2-03, P2-04 |
| P2-03 | `DeployLocal` v0 + `deployments/31337.json` + `sync-frontend.sh` | P2 | P2-02 | P3-03, P3-06 |
| P1-02 | `AMMMath` + teste unit și fuzz | P1 | (nimic) | P1-03, P1-05 |
| P3-01 | Structura frontend-ului, config rețele | P3 | (nimic) | P3-02, P3-03 |
| P3-02 | `useWallet` + `Header` (adresă, balanță, rețea) | P3 | P3-01 | P3-04 |
| P3-03 | `lib/contracts.js`: ABI-uri + adrese pe chainId | P3 | P3-01, P1-01 (ABI), P2-03 (adrese) | P3-06, P3-07 |

### Faza 1: Implementare în paralel

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-03 | `buy`, `sell`, `quoteBuy`, `quoteSell`, `priceYes` | P1 | P1-02, P2-01 | P1-05, P2-07, P3-07 (date reale) |
| P1-04 | `split`, `merge` | P1 | P1-01, P2-01 | P2-07 |
| P1-05 | `addLiquidity`, `removeLiquidity`, comisioane, `claimFees`, `pendingFees` | P1 | P1-03 | P2-07, P1-08 |
| P1-06 | `MarketTrading.t.sol` complet (events, revert-uri, cazuri limită) | P1 | P2-04 | M1 |
| P2-04 | `BaseTest.sol`: setup comun (factory + feed mock + piață + utilizatori) | P2 | P2-02 | P1-06, P2-05, P2-06 |
| P2-05 | `MarketResolution`: `resolve`, `cancel`, `redeem` + teste | P2 | P1-01, P2-04 | P2-07, P3-09 |
| P2-06 | `Security.t.sol`: reentrancy, permisiuni, inițializare | P2 | P2-04, P1-03, P2-05 | M1 |
| P3-04 | `useTx` + `lib/errors.js` + `TxStatus` | P3 | P3-02 | P3-05, P3-07, P3-09 |
| P3-05 | `lib/gas.js`: estimare, cost ETH/USD, limită | P3 | P3-04 | P3-07 |
| P3-06 | `MarketList` + `useMarkets` | P3 | P3-03 | P3-07 |
| P3-07 | `MarketPage` + `TradePanel` (quote, slippage, buy/sell) | P3 | P3-04, P3-05, P3-06 | P3-08, P1-09 |
| P3-08 | Events: live (`on`) + istoric (`queryFilter`) + `ActivityFeed` | P3 | P3-07 | P1-09 |

### Faza 2: Integrare

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P2-07 | `DeployLocal` v1: piețe demo în stări diferite + integrare | P2 | P1-03, P1-04, P1-05, P2-05 | P3-10 |
| P3-09 | `PositionPanel`: poziții, `redeem`, `resolve` (cu `lib/oracle.js`), `claimFees` | P3 | P3-04, P2-05 | P3-10 |
| P1-07 | Integrare: rezolvarea bug-urilor găsite, review la P2 și P3 | P1 | P2-07 | M2 |
| P3-10 | Testarea fluxului complet din UI pe anvil, lista de bug-uri | P3 | P2-07, P3-09 | M2 |

### Faza 3: Avansate

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-08 | Invariant tests (`Handler` + `Invariant.t.sol`) | P1 | P1-05, P2-05 | M3 |
| P1-09 | Frontend: `LiquidityPanel` + `PriceChart` | P1 | P3-07, P3-08 | M3 |
| P2-08 | Deploy pe Sepolia + verificare Etherscan + `Fork.t.sol` | P2 | M2 | P3-11 |
| P2-09 | Analiza de gaz (clonă vs. `new`, packing, snapshot) → `docs/gas.md` | P2 | M2 | M4 |
| P2-10 | Frontend: `lib/ipfs.js` + `CreateMarketForm` + `DemoPanel` | P2 | P3-03, P3-04 | M3 |
| P3-11 | Suport Sepolia în frontend + finisarea UI (loading, empty states, responsive) | P3 | P2-08 | M3 |

### Faza 4: Finalizare

| ID | Task | Cine | Depinde de | Deblochează |
|---|---|---|---|---|
| P1-10 | Documentație AMM (`docs/amm.md`) + slide-urile despre matematică | P1 | M3 | M4 |
| P2-11 | Documentație deploy, oracol, securitate, gaz + slide-uri | P2 | M3 | M4 |
| P3-12 | Scenariu de demo pas cu pas + capturi de ecran + slide-uri frontend | P3 | M3 | M4 |

---

## 6. Graful de dependențe

```mermaid
flowchart TD
    subgraph F0[Faza 0]
        P1_01[P1-01 interfete + base + stub-uri]
        P2_01[P2-01 OutcomeToken]
        P1_02[P1-02 AMMMath]
        P2_02[P2-02 MarketFactory]
        P2_03[P2-03 DeployLocal v0]
        P3_01[P3-01 structura FE]
        P3_02[P3-02 wallet]
        P3_03[P3-03 contracts.js]
    end
    subgraph F1[Faza 1]
        P1_03[P1-03 buy/sell]
        P1_04[P1-04 split/merge]
        P1_05[P1-05 lichiditate + fees]
        P1_06[P1-06 teste trading]
        P2_04[P2-04 BaseTest]
        P2_05[P2-05 rezolvare]
        P2_06[P2-06 securitate]
        P3_04[P3-04 useTx + erori]
        P3_05[P3-05 gas]
        P3_06[P3-06 lista piete]
        P3_07[P3-07 pagina piata + trade]
        P3_08[P3-08 events]
    end
    subgraph F2[Faza 2]
        P2_07[P2-07 DeployLocal v1]
        P3_09[P3-09 pozitii + resolve]
        P3_10[P3-10 test flux UI]
        P1_07[P1-07 integrare]
    end

    P1_01 --> P2_02
    P2_01 --> P2_02
    P2_02 --> P2_03
    P2_03 --> P3_03
    P1_01 --> P3_03
    P3_01 --> P3_02 --> P3_04
    P3_01 --> P3_03 --> P3_06
    P1_02 --> P1_03
    P2_01 --> P1_03
    P1_03 --> P1_05
    P2_02 --> P2_04
    P2_04 --> P1_06
    P2_04 --> P2_05
    P2_04 --> P2_06
    P1_01 --> P2_05
    P3_04 --> P3_05 --> P3_07
    P3_06 --> P3_07 --> P3_08
    P1_03 --> P2_07
    P1_04 --> P2_07
    P1_05 --> P2_07
    P2_05 --> P2_07
    P2_05 --> P3_09
    P2_07 --> P3_10
    P3_09 --> P3_10
    P2_07 --> P1_07
```

**Drumul critic:** P1-01 → P2-02 → P2-03 → P3-03. Dacă vreunul dintre acestea întârzie, întârzie toată echipa, deci sunt **primele de făcut în săptămâna 1**.

**Unde poate apărea blocaj și cum îl evităm:**

| Cine așteaptă | După ce | Ce face între timp |
|---|---|---|
| P1 (P1-03 are nevoie de mint) | P2-01 `OutcomeToken` | face P1-02 `AMMMath`, care nu depinde de nimic. P2-01 e mic (1-2 zile) |
| P2 (factory-ul are nevoie de `initialize`) | P1-01 | scrie `OutcomeToken` (P2-01) |
| P3 (are nevoie de adrese reale) | P2-03 | face wallet-ul (P3-02) și structura; pune adrese fictive în config |
| P3 (are nevoie de funcții reale) | P1-03..05, P2-05 | lucrează pe stub-uri: revert-ul `NotImplemented` e un test bun pentru decodarea erorilor |
| P1, P2 (teste pe sistemul complet) | P2-04 `BaseTest` | până atunci folosesc un `setUp` propriu, simplu |

---

## 7. Cine acoperă ce cerință

| Cerință | Cine | Task |
|---|---|---|
| Mappings, address | P1, P2 | P1-01, P2-01, P2-02 |
| Events | P1, P2 | P1-01, P2-01, P2-02 |
| Modifiers | P1, P2 | P1-01 (`beforeExpiry`, `inState`...), P2-01 (`onlyFactory`...) |
| Toate tipurile de funcții | P1 | P1-01..05 (pure în `AMMMath`, payable în `buy`...) |
| Transfer de ETH | P1, P2 | P1-03..05, P2-05 |
| Interacțiune între contracte | P2 | P2-02 (factory → token, factory → market), P1-03 (market → token), P2-05 (market → oracol) |
| Deploy local / testnet | P2 | P2-03, P2-07, P2-08 |
| *Opț.* Librării | P1 | P1-02 |
| *Opț.* Teste | toți | P1-02, P1-06, P1-08, P2-01..06, P2-08 |
| *Opț.* OOP + pattern-uri | P1, P2 | P1-01 (moștenire), P2-02 (Factory + Proxy EIP-1167), P2-05 (Withdrawal) |
| *Opț.* ERC | P2 | P2-01 (ERC-1155) |
| *Opț.* Oracles | P2 | P2-05, P2-08 |
| *Opț.* IPFS | P2 | P2-01 (uri), P2-10 (upload) |
| Web3: provider, adresă, balanță | P3 | P3-02 |
| Web3: tranzacții | P3 | P3-07, P3-09 |
| *Opț.* Events (Observer) | P3 | P3-08 |
| *Opț.* Analiza gas | P3 (+ P2 pe contracte) | P3-05, P2-09 |
| *Opț.* Starea tranzacțiilor | P3 | P3-04 |

---

## 8. Git, PR-uri și „gata”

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
- [ ] comentariile respectă stilul echipei: română fără diacritice, scurte, titluri de tip `// buy`;
- [ ] PR-ul a fost aprobat și făcut merge în `main`;
- [ ] dacă s-a schimbat API-ul, ABI-urile din frontend sunt regenerate (`scripts/sync-frontend.sh`);
- [ ] task-ul e bifat în fișierul personal din `docs/`.

**Opțional, dar util:** creați un GitHub Project (board Kanban) cu câte un Issue pentru fiecare ID din §5 și coloanele To do / In progress / Review / Done.

---

## 9. Comunicare

- **Zilnic**, un mesaj scurt în grup: *ce am făcut, ce fac azi, ce mă blochează*.
- **De două ori pe săptămână**, întâlnire de 20-30 de minute (de ex. luni și joi): ce s-a terminat, ce urmează, blocaje.
- Orice întrebare despre API sau formule se discută **în grup**, nu în privat, ca să știe toată lumea.
- Deciziile importante (schimbare de API, renunțare la o funcționalitate) se notează în §11 de mai jos.

---

## 10. Riscuri și plan B

| Risc | Plan B |
|---|---|
| Formula de vânzare cu `sqrt` dă probleme de rotunjire | P1 implementează vânzarea „după ETH dorit”: utilizatorul spune câți ETH vrea, iar contractul calculează câte acțiuni îi ia, fără `sqrt` (`a = ceilDiv(k, rA - r) - rO + r`), cu `maxTokensIn` ca protecție |
| Lichiditatea cu tokenuri trimise înapoi e prea complicată | Varianta simplificată: `addLiquidity` permisă doar cât pool-ul e echilibrat sau doar de creator. Se notează ca limitare |
| ETH insuficient pe Sepolia (faucet) | demo-ul principal e pe anvil; pe Sepolia se face doar deploy-ul, verificarea și câteva tranzacții |
| Pinata / IPFS nu merge în frontend | metadata se urcă manual din interfața Pinata și CID-ul se lipește în formular |
| Cineva e indisponibil o săptămână | task-urile sunt mici și au proprietar clar; ceilalți preiau după ordinea de prioritate de pe drumul critic |
| Rămânem în urmă | tăiem din extinderi și din Faza 3 în ordinea: grafic → DemoPanel → Fork test. **Nu tăiem** din testele de bază și din fluxul complet |

---

## 11. Jurnal de decizii

| Data | Decizie | Cine a decis |
|---|---|---|
| ____ | Am ales tema: Prediction Market cu AMM (#6 + #13) | toți |
| ____ | | |