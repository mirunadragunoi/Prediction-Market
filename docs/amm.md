# AMM-ul pieței de predicție

> **Ciornă** (parte din P1-12). Ce e marcat „TODO după P3” se completează după ce e gata rezolvarea (P3-07).

Codul descris aici: `contracts/src/libraries/AMMMath.sol` (formulele) și `contracts/src/market/MarketTrading.sol` (`buy`, `sell`, `split`, `merge`, quote-uri, preț). Comisioanele LP sunt în `contracts/src/market/MarketLiquidity.sol`. Exemplul numeric e cel din `01-descriere-proiect.md` §4.

## 1. Pe scurt

Fiecare piață are două acțiuni, **DA** și **NU**. La final, acțiunea câștigătoare valorează 1 ETH, iar cealaltă 0. Între timp, prețul lor îl stabilește un **AMM cu produs constant**, nu un order book:

- pool-ul ține două rezerve, `reserveYes` și `reserveNo`;
- la orice tranzacție, produsul `reserveYes × reserveNo` nu are voie să scadă;
- prețul DA e `reserveNo / (reserveYes + reserveNo)`, deci e mereu între 0 și 1 și prețurile DA și NU adună 1.

**De ce produs constant:**
- **Lichiditate mereu disponibilă.** Oricine poate cumpăra sau vinde oricând, fără să aștepte o contraparte. Pe o piață mică, cu puțini utilizatori, un order book ar sta gol.
- **Prețul se mișcă singur cu cererea.** Cine cumpără DA scoate DA din pool, iar DA se scumpește.
- **Simplu și verificabil.** O singură formulă, fără bucle și fără stare în plus. Toate funcțiile din `AMMMath` sunt `pure` și se pot testa izolat.
- **Pool-ul nu poate fi golit.** Cu cât scoți mai mult dintr-o rezervă, cu atât devine mai scumpă, iar rezerva nu ajunge niciodată la 0.

**Legătura cu ETH:** 1 ETH intrat în piață creează întotdeauna o pereche completă, 1 DA + 1 NU (la final exact una valorează 1 ETH). De aceea `collateral` (ETH-ul care garantează acțiunile) crește și scade în pas cu perechile create sau arse.

## 2. Formulele, pe exemplul din `01` §4

Pornim de la piața Carlei: `reserveYes = reserveNo = 10`, comision `feeBps = 200` (2%).

### 2.1 Comisionul: `fee(amount, feeBps)`

```
fee = ceil(amount × feeBps / 10000)
```

Alice trimite 1 ETH: `fee = 0.02`, iar în pool intră `x = 0.98` ETH. La vânzare, comisionul se ia la fel, din ETH-ul brut scos din pool.

### 2.2 Cumpărarea: `calcBuy(x, rBuy, rOther)`

Cei `x` ETH devin `x` DA + `x` NU, care intră amândouă în pool. Apoi pool-ul dă înapoi atâtea DA cât să revină la produsul inițial:

```
rBuy'  = ceil(rBuy × rOther / (rOther + x))
out    = rBuy + x − rBuy'
rOther' = rOther + x
```

Pe exemplu:
- produsul inițial: `10 × 10 = 100`;
- după ce intră perechile: `10.98 / 10.98`;
- noua rezervă DA: `100 / 10.98 ≈ 9.107468`;
- Alice primește `10.98 − 9.107468 ≈` **1.872532 DA**;
- rezervele finale: `9.107468 DA / 10.98 NU`.

### 2.3 Prețul: `priceYes(rYes, rNo)`

```
priceYes = rNo × 1e18 / (rYes + rNo)      // 1e18 = 100%
```

- Înainte: `10 / 20 = 50%`.
- După cumpărarea Alicei: `10.98 / (9.107468 + 10.98) ≈` **54.66%**.
- Prețul NU nu se ține separat: e `1e18 − priceYes`.

**Prețul mediu plătit de Alice:** `0.98 / 1.8725 ≈ 52.3%`, între prețul de dinainte (50%) și cel de după (54.66%). Diferența față de 50% e impactul de preț (vezi `frontend/src/lib/format.js`, `priceImpact`).

### 2.4 Vânzarea: `calcSell(a, rSell, rOther)`

La vânzare, cunoaștem câte acțiuni dă utilizatorul (`a`) și căutăm câți ETH brut primește (`r`). Pool-ul primește cele `a` acțiuni, apoi arde `r` perechi complete (`r` DA + `r` NU) ca să elibereze `r` ETH. Produsul trebuie să rămână același:

```
(rSell + a − r) × (rOther − r) = rSell × rOther
```

Desfăcut, e o **ecuație de gradul 2** în `r`:

```
r² − r × (rSell + rOther + a) + a × rOther = 0
b = rSell + rOther + a
r = (b − √(b² − 4 × a × rOther)) / 2
```

**De ce rădăcina mică:** rădăcina mare ar scoate din pool mai mult decât are (ambii factori ar deveni negativi). Rădăcina mică e singura cu `r < rOther`.

**De ce discriminantul nu e niciodată negativ:** `b² − 4·a·rOther ≥ (rOther + a)² − 4·a·rOther = (rOther − a)² ≥ 0`, deci scăderea din cod nu poate face underflow.

Pe exemplu, Alice vinde imediat cele 1.872532 DA, pe rezervele `9.107468 / 10.98`:
- `b = 9.107468 + 10.98 + 1.872532 = 21.96`;
- `b² − 4 × 1.872532 × 10.98 = 482.2416 − 82.2416 = 400`, `√400 = 20`;
- `r = (21.96 − 20) / 2 =` **0.98 ETH** brut;
- comision 2%: `0.0196`, deci Alice primește **0.9604 ETH**.

Un drum dus-întors (cumpără, apoi vinde) costă exact cele două comisioane, deci nu se pot face bani din nimic.

### 2.5 Adăugarea de lichiditate: `calcAddLiquidity(x, rYes, rNo, total)`

Un LP care adaugă `x` ETH nu are voie să schimbe prețul. Deci în pool intră DA și NU în aceeași proporție ca rezervele, iar rezerva mai mare primește exact `x`:

```
max    = max(rYes, rNo)
addYes = ceil(x × rYes / max)
addNo  = ceil(x × rNo  / max)
shares = x × total / max
```

Ce nu intră în pool (`x − addYes`, `x − addNo`; una dintre ele e mereu 0) primește LP-ul ca tokenuri.

Pe exemplu, Bob adaugă 2 ETH pe rezervele `9.107468 / 10.98`, cu `total = 10` shares:
- `addNo = 2` (NU e rezerva mai mare);
- `addYes = 2 × 9.107468 / 10.98 ≈` **1.658920 DA**;
- Bob primește `2 − 1.658920 ≈` **0.341080 DA** ca tokenuri;
- `shares = 2 × 10 / 10.98 ≈` **1.821494**;
- rezervele devin `10.766388 / 12.98`, iar prețul rămâne **54.66%**.

### 2.6 Retragerea lichidității: `calcRemoveLiquidity(s, rYes, rNo, total)`

```
outYes = rYes × s / total
outNo  = rNo  × s / total
```

LP-ul primește partea lui proporțională din ambele rezerve. Dacă Bob își retrage imediat cele 1.821494 shares din `total = 11.821494`, primește înapoi `1.658920 DA` și `2 NU`. Cât piața e deschisă, partea comună (`min(outYes, outNo)`) se transformă automat în ETH (merge), iar restul rămâne ca tokenuri. Asta e în `MarketLiquidity` (P2).

## 3. Rotunjirile

În Solidity împărțirea trunchiază, deci fiecare formulă pierde până la 1 wei. Regula: **orice wei pierdut rămâne în pool**, niciodată la utilizator.

| Funcție | Ce se rotunjește | Direcție | Efect |
|---|---|---|---|
| `fee` | comisionul | **sus** | traderul plătește cel puțin 1 wei, LP-urile nu pierd praf |
| `calcBuy` | noua rezervă `rBuy'` | **sus** | cumpărătorul primește `out` rotunjit **în jos** |
| `calcSell` | `√` din formulă | **sus** | vânzătorul primește `r` rotunjit **în jos** |
| `priceYes` | prețul | jos | doar afișare, nu mută bani |
| `calcAddLiquidity` | `addYes`, `addNo` | **sus** | pool-ul păstrează 1 wei în plus, LP-ul primește cu ≤ 1 wei mai puțin în tokenuri |
| `calcAddLiquidity` | `shares` | jos | LP-ul nu primește mai multe shares decât i se cuvin |
| `calcRemoveLiquidity` | `outYes`, `outNo` | jos | LP-ul nu scoate mai mult decât partea lui |

**De ce toate în favoarea pool-ului:**
- **Solvabilitate.** Dacă o singură rotunjire ar fi în favoarea utilizatorului, ar putea scoate 1 wei în plus la fiecare tranzacție. Repetat de milioane de ori (sau cu sume mici alese atent), pool-ul ar ajunge să datoreze mai mult decât are.
- **Nimeni nu poate face profit din rotunjiri.** Fuzz testul „cumpără, apoi vinde” verifică exact asta: `calcSell(calcBuy(x)) ≤ x` pe zeci de mii de intrări aleatoare.
- **Produsul nu scade niciodată.** Cu `rBuy'` rotunjit în sus și `r` rotunjit în jos, `reserveYes × reserveNo` după tranzacție e ≥ cel dinainte.

## 4. `LOCKED_SHARES` și `NoLiquidity`

La prima depunere (`initialize`), `LOCKED_SHARES = 1000` wei de shares se atribuie permanent lui `address(0)` și rămân în `totalShares`. Creatorul primește restul.

**Ce previn:**
- **Pool gol.** `totalShares` nu ajunge niciodată la 0, deci rezervele nu ajung la 0, iar `priceYes` și formulele nu împart la 0.
- **Furtul depunerii următoare (atacul „primului depunător”).** Fără shares blocate, cineva ar putea rămâne cu 1 wei de shares, să umfle rezervele prin tranzacții și să ia aproape toată depunerea următorului LP, care ar primi 0 shares din cauza rotunjirii în jos. Cu 1000 de shares blocate, plus revert-ul `InsufficientShares` când ies 0 shares, atacul nu mai aduce câștig.

**Ce nu previn.** Raportul shares / rezerve și prețul se pot în continuare împinge la extrem, dacă singurul LP retrage aproape tot. Exemplu măsurat pe contracte, cu o piață de 10 ETH: creatorul își retrage toate shares-urile în afară de una (rămân 1001 în total), apoi cumpără NU de 10 ETH.

| | Valoare |
|---|---:|
| `reserveYes` / `reserveNo` | 9.8 ETH / 1 wei |
| `priceYes()` | **0** (rotunjit în jos) |
| shares primite pentru 5 ETH depuși | **510** |
| recuperat la retragerea imediată (cu `merge`) | 4.9954 ETH din 5 |
| depunere de 0.009 ETH | revert `InsufficientShares` |

- **Pierderea LP-ului nou e mică, dar nu zero:** cel mult valoarea unui share, aici aproximativ 0.0098 ETH. `minShares` din `addLiquidity` îl apără dacă starea se schimbă înainte să intre tranzacția lui.
- **`priceYes()` poate fi exact 0.** Rezervele rămân peste 0, deci nu se împarte la 0 în contract, dar frontend-ul trebuie să suporte prețul 0, iar „preț > 0” nu e un invariant.
- **Solvabilitatea nu e afectată:** invarianții din §6 rămân valabili și în starea asta.

**Regula `NoLiquidity`:** `buy`, `sell`, `quoteBuy`, `quoteSell` dau revert dacă `totalShares <= LOCKED_SHARES`, adică au rămas doar shares-urile blocate. Pe un pool cu rezerve de aproximativ 1000 de wei, orice tranzacție ar împinge prețul la extrem, iar rotunjirile ar domina calculul. Regula oprește doar cazul în care nu mai e niciun LP: cu un singur share în plus față de cele blocate, tranzacțiile merg (exemplul de mai sus).

## 5. CEI și `nonReentrant`

Toate funcțiile care mută valoare respectă **Checks-Effects-Interactions** și au `nonReentrant` (`ReentrancyGuardTransient` din OpenZeppelin, cu storage tranzitoriu, deci ieftin).

| Funcție | Checks | Effects | Interactions |
|---|---|---|---|
| `buy` | stare `Open`, înainte de `expiry`, outcome valid, `msg.value > 0`, lichiditate, slippage | rezerve, `collateral += x`, `_distributeFee`, `emit Bought` | `mint` acțiuni |
| `sell` | la fel, `tokensIn > 0`, slippage | rezerve, `collateral -= r`, `_distributeFee`, `emit Sold` | `burn`, apoi `_sendEth` |
| `split` | `Open`, înainte de `expiry`, `msg.value > 0` | `collateral += v`, `emit Split` | `mint` DA și NU |
| `merge` | `Open`, `amount > 0` | `burn` DA și NU, `collateral -= amount`, `emit Merged` | `_sendEth` |

La `merge`, burn-ul vine înaintea actualizării, dar e sigur: `OutcomeToken.burn` nu are callback, iar dacă utilizatorul nu are tokenuri, toată tranzacția dă revert.

**De ce ERC-1155 face din `buy` un punct de reintrare.** Pare că `buy` nu trimite ETH, deci nu ar avea ce reintrare să existe. Dar `ERC1155._mint` către un contract apelează `onERC1155Received` pe destinatar (verificarea de acceptare din standard). Deci un contract malițios primește controlul **în mijlocul** lui `buy`, exact când i se mintează acțiunile. Dacă rezervele nu ar fi fost actualizate înainte de mint, ar putea apela din nou `buy` sau `sell` la prețul vechi. Cu CEI, starea e deja finală când se face apelul. Cu `nonReentrant`, orice reintrare dă revert.

Ambele sunt testate:
- `test_Buy_UpdatesStateBeforeMint`: un contract citește rezervele și `collateral` din `onERC1155Received` și vede deja valorile noi;
- `test_Merge_RevertWhen_Reentrant`: un contract reintră în `merge` din `receive`; apelul interior dă `ReentrancyGuardReentrantCall`, iar tranzacția dă revert cu `TransferFailed`.

Testele complete de reentrancy (`Security.t.sol`, `ReentrancyAttacker`) sunt la P3 (P3-08).

## 6. Teste

### `test/AMMMath.t.sol`: 15 teste

Librăria e `internal`, deci testele trec printr-un contract harness care expune funcțiile ca `external`.

**9 teste unit**, pe exemplul din `01` §4:
- `calcBuy(0.98, 10, 10) ≈ 1.8725`, `calcSell` înapoi ≈ 0.98, dus-întors ≤ 0.98;
- `priceYes` 50% la început și ≈ 54.7% după cumpărare;
- `calcAddLiquidity` cu 2 ETH: `addYes ≈ 1.6589`, `addNo = 2`, shares ≈ 1.8215;
- `calcRemoveLiquidity` cu toate shares-urile dă exact rezervele;
- comisionul de 2% și rotunjirea lui în sus.

**6 teste fuzz**, cu intrări între `1e15` și `1e24`:
- `calcBuy`: `out < r1 + x`, iar produsul nu scade;
- `calcSell`: `r < rOther` (pool-ul poate plăti mereu), iar produsul nu scade;
- cumpără, apoi vinde: nu aduce profit;
- `priceYes` strict între 0 și 1e18;
- `calcAddLiquidity`: prețul nu se schimbă (în limita rotunjirii), `addYes, addNo ≤ x`, rezerva mai mare primește exact `x`;
- `calcRemoveLiquidity`: nu dă mai mult decât rezervele.

### `test/MarketTrading.t.sol`: 43 de teste

Setup-ul vine din `BaseTest` (P3-05): piața se creează prin `MarketFactory` real, cu 10 ETH.
- exemplul din `01` §4: 1 ETH → ≈ 1.8725 DA, preț ≈ 54.7%, vânzare înapoi ≈ 0.9604 ETH;
- quote-urile coincid cu tranzacțiile reale;
- events `Bought`, `Sold`, `Split`, `Merged` cu toate argumentele;
- toate erorile: `SlippageExceeded`, `TradingClosed`, `InvalidOutcome`, `ZeroAmount`, `NoLiquidity` (după `removeLiquidity` real), `WrongState`, `ERC1155InsufficientBalance`, `TransferFailed` la reintrare;
- split + merge întorc exact suma, fără comision; merge e permis și după `expiry`;
- comisioanele din `buy` și `sell` ajung în `pendingFees`, iar după `claimFees` rămân în contract doar `collateral` și câțiva wei;
- cu un al doilea LP, prețul rămâne, același `buy` îl mișcă mai puțin, iar comisionul se împarte;
- cazuri limită: 1 wei (e tot comision, deci 0 acțiuni), 1 000 000 ETH pe un pool de 10 ETH, tranzacții la preț peste 99%;
- 3 teste fuzz: dus-întors fără profit și solvabil; split/merge parțial cu sume exacte; comisioanele strânse egale cu cele din quote-uri.

`WrongState` e testat pe toate cele patru funcții, după un `resolve` real (`_resolveWith`) și după un `cancel` real (`_cancel`).

Acoperire (`forge coverage`): 100% linii și ramuri pe `AMMMath.sol` și `MarketTrading.sol`.

### `test/invariant/`: trading și lichiditate

`Handler.sol` execută acțiuni la întâmplare cu 4 utilizatori: `buy`, `sell`, `split`, `merge`, `addLiquidity`, `removeLiquidity`, `claimFees` și salt în timp, mereu înainte de `expiry`. După fiecare acțiune se verifică:

| Invariant | Ce înseamnă |
|---|---|
| `reserveYes + totalSupply(DA) == collateral` | fiecare DA e garantat cu 1 ETH |
| `reserveNo + totalSupply(NU) == collateral` | la fel pentru NU |
| `balanța >= collateral` | piața e solvabilă |
| `balanța >= collateral + comisioane neretrase` | și LP-urile pot fi plătite |
| `ETH depus − ETH retras == balanța` | nu apare și nu dispare ETH |

Rezultat: 256 de rulări × 50 de acțiuni = **12 800 de apeluri**, toți invarianții trec, fără niciun revert neașteptat (`fail-on-revert` e pornit).

TODO după P3: `resolve`, `cancel` și `redeem` în handler. După rezolvare rămâne valabil doar invariantul pentru outcome-ul câștigător.

### Rulări

- `forge test`: 1000 de rulări per test fuzz (`foundry.toml`).
- Cu `--fuzz-runs 10000` pe `AMMMath.t.sol` și `MarketTrading.t.sol`: toate trec (9 teste fuzz × 10 000 = 90 000 de cazuri).

## 7. Costul de gaz

Din `forge test --match-path test/MarketTrading.t.sol --gas-report`, cu **Foundry 1.8.5**, pe `PredictionMarket` (apelat prin clonă). Valorile sunt gazul de execuție al funcției, fără costul de bază al tranzacției (21 000) și fără overhead-ul clonei.

| Funcție | Mediană | Maxim | Observații |
|---|---:|---:|---|
| `buy` | 129 766 | 177 853 | maximul e la primul mint al unui id (slot nou de balanță și supply) |
| `sell` | 68 710 | 68 731 | burn + transfer de ETH |
| `split` | 140 680 | 144 316 | două mint-uri (DA și NU) |
| `merge` | 61 308 | 61 308 | două burn-uri + transfer de ETH |
| `quoteBuy` | 10 913 | 10 923 | `view`, gratuit apelat din frontend |
| `quoteSell` | 11 587 | 11 587 | `view` (include `sqrt`) |
| `priceYes` | 4 804 | 4 804 | `view` |

- **Cât costă distribuirea comisionului.** Față de varianta cu `_distributeFee` gol, `buy` a crescut cu 22 602 gaz, pentru că în teste e de obicei prima tranzacție și `accFeePerShare` trece de la 0 la o valoare. La `sell`, slotul e deja scris și diferența e de aproximativ 5 500.
- Minimele din raport (≈ 3 000 de gaz) sunt tranzacțiile care dau revert în teste, așa că nu le-am trecut.
- Mediana depinde și de ce apeluri fac testele, deci e orientativă. Costul real al unei tranzacții, măsurat pe anvil, e în `docs/gas.md`.

## 8. Comisioanele LP

Comisionul de 2% din fiecare `buy` și `sell` se împarte între LP-uri, proporțional cu shares-urile lor. O buclă peste toți LP-ii ar costa tot mai mult gaz, așa că `MarketLiquidity` folosește un **acumulator**: o singură valoare globală, `accFeePerShare`, adică tot comisionul strâns vreodată pentru un share, scalat cu 1e18.

```
la fiecare trade:   accFeePerShare += fee × 1e18 / totalShares
comisioane noi(u) = shares[u] × (accFeePerShare − feeDebt[u]) / 1e18
pendingFees(u)    = claimable[u] + comisioane noi(u)
```

**Drumul unui comision:**
1. `buy` sau `sell` calculează `f` și apelează `_distributeFee(f)`. Comisionul rămâne în balanța pieței, dar **nu** intră în `collateral`.
2. `_distributeFee` crește `accFeePerShare`. Nu atinge niciun LP, deci costul e același pentru 1 sau 1000 de LP-uri. Dacă `totalShares == 0`, nu face nimic.
3. `_settleFees(u)` mută comisioanele noi în `claimable[u]` și pune `feeDebt[u] = accFeePerShare`. Se apelează **înainte de orice schimbare** a lui `shares[u]`, altfel comisioanele vechi s-ar calcula pe shares-urile noi.
4. `claimFees` face `_settleFees`, pune `claimable[u]` pe 0 și abia apoi trimite ETH-ul (**withdrawal pattern**).

`feeDebt[u]` e valoarea lui `accFeePerShare` de la ultima actualizare, nu o sumă în wei. De aceea un LP nou nu primește nimic din comisioanele de dinaintea lui.

**Pe exemplul din `01` §4**, cu valorile citite din contract:

| Pas | Comision | `accFeePerShare` / 1e18 | Carla | Bob |
|---|---:|---:|---:|---:|
| Alice cumpără DA cu 1 ETH | 0.02 | 0.002 | 0.02 | – |
| Bob adaugă 2 ETH (1.821494 shares) | – | 0.002 | 0.02 | 0 |
| Alice vinde tot | 0.019735 | 0.003669 | 0.036694 | 0.003041 |

- Primul comision merge tot la Carla, singurul LP în acel moment.
- Al doilea se împarte la 11.821494 shares: Carla ia ≈ 84.6%, Bob ≈ 15.4%.
- Cele 1000 de shares blocate strâng și ele comision, dar nu îl poate retrage nimeni. Aici sunt 3 wei.

**Rotunjirea** e în jos la ambele împărțiri, deci suma promisă LP-urilor nu depășește niciodată comisioanele încasate. Asta verifică invariantul `balanța >= collateral + comisioane neretrase`.

## 9. Moștenirea pe 3 module

```
MarketBase               storage, modifiers, _addLiquidity si _distributeFee doar declarate
├── MarketTrading        buy, sell, split, merge, quote-uri, priceYes
├── MarketLiquidity      addLiquidity, removeLiquidity, claimFees; implementeaza cele doua fct
└── MarketResolution     resolve, cancel, redeem
PredictionMarket is MarketTrading, MarketLiquidity, MarketResolution
```

**Cum comunică modulele.** Nu se importă între ele. `MarketBase` declară `_addLiquidity` și `_distributeFee` ca `internal virtual`, fără corp, iar `MarketLiquidity` le implementează cu `override`. În contractul final:
- `MarketTrading.buy` apelează `_distributeFee`, iar compilatorul leagă apelul de varianta din `MarketLiquidity`;
- `PredictionMarket.initialize` apelează `_addLiquidity` pentru prima depunere, aceeași funcție ca la `addLiquidity`.

Sunt apeluri interne, deci nu există cod extern între module și nici cost de `call`.

**Diamantul și liniarizarea C3.** Toate trei modulele moștenesc `MarketBase`, dar baza apare **o singură dată** în contractul final. Solidity așază contractele într-o singură ordine, de la cel mai derivat la bază (din AST-ul compilatorului):

```
PredictionMarket → MarketResolution → MarketLiquidity → MarketTrading
  → MarketBase → IPredictionMarket → ReentrancyGuardTransient → Initializable
```

- Modulele apar invers față de lista din `is`, pentru că ultimul scris e considerat cel mai derivat.
- Ordinea ar conta dacă două module ar suprascrie aceeași funcție sau ar folosi `super`. La noi fiecare funcție e implementată într-un singur modul, deci `PredictionMarket` nu are nevoie de niciun `override`.
- **Storage-ul stă doar în `MarketBase`**, deci niciun modul nu poate muta sloturile altuia. E important pentru clone: ele execută codul implementării prin `delegatecall`, pe storage-ul lor.

## 10. TODO după P3

### Rezolvarea (după P3-07)
Ce se întâmplă cu rezervele la `Resolved` și `Cancelled`, cum se răscumpără acțiunile cu `redeem`, de ce `merge` rămâne permis după `expiry` până la rezolvare.

### Invariant tests
Rezultatele cu `resolve`, `cancel` și `redeem` în handler.
