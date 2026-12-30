# AMM-ul pieței de predicție

Codul descris aici: `contracts/src/libraries/AMMMath.sol` (formulele) și `contracts/src/market/MarketTrading.sol` (`buy`, `sell`, `split`, `merge`, quote-uri, preț). Comisioanele LP sunt în `contracts/src/market/MarketLiquidity.sol`, iar rezolvarea în `contracts/src/market/MarketResolution.sol`. Exemplul numeric e cel din `01-descriere-proiect.md` §4.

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

Testele complete de reentrancy sunt în `Security.t.sol`, cu `ReentrancyAttacker` (P3-08).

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

### `test/invariant/`: toată viața pieței

`Handler.sol` execută acțiuni la întâmplare cu 4 utilizatori: `buy`, `sell`, `split`, `merge`, `addLiquidity`, `removeLiquidity`, `claimFees`, salt în timp, `resolve`, `cancel` și `redeem`.
- `resolve` sare la un moment din prima zi după `expiry`, publică un preț nou în `MockPriceFeed` și rezolvă cu el. Câștigătorul e ales la întâmplare.
- `cancel` sare la cel puțin 3 zile după `expiry`.
- Primele 4 încercări de `resolve` sau `cancel` sunt ignorate. Altfel piața s-ar închide după câteva acțiuni și tranzacționarea ar fi testată prea puțin.

După fiecare acțiune se verifică:

| Invariant | Când | Ce înseamnă |
|---|---|---|
| `reserveYes + totalSupply(DA) == collateral` | `Open` sau câștigă DA | fiecare DA e garantat cu 1 ETH |
| `reserveNo + totalSupply(NU) == collateral` | `Open` sau câștigă NU | la fel pentru NU |
| `2 × collateral >= toate acțiunile DA și NU` | `Cancelled` | fiecare acțiune e garantată cu 0.5 ETH |
| `balanța >= collateral` | mereu | piața e solvabilă |
| `balanța >= collateral + comisioane neretrase` | mereu | și LP-urile pot fi plătite |
| `ETH depus − ETH retras == balanța` | mereu | nu apare și nu dispare ETH |

De ce primele două sunt condiționate e explicat în §10.

Rezultat: 256 de rulări × 50 de acțiuni = **12 800 de apeluri**, toți invarianții trec, fără niciun revert neașteptat (`fail-on-revert` e pornit). Deci și `redeem` merge pentru oricine are acțiuni, în orice ordine.

**Cât de bine acoperă stările** (măsurat o dată, pe o copie cu contoare): 117 rulări s-au terminat cu `Resolved` (57 DA, 60 NU), 127 cu `Cancelled` și 13 cu piața încă deschisă. Au fost 291 de `redeem`-uri.

**Pică atunci când trebuie?** Am stricat intenționat codul, pe o copie, în 10 feluri, iar testul a picat de fiecare dată. Câteva exemple:

| Ce am stricat | Ce invariant pică |
|---|---|
| `redeem` nu scade `collateral` | cele de garantare și solvabilitatea |
| `redeem` plătește și acțiunile pierzătoare | garantarea câștigătorului |
| după `cancel` se plătește 1 ETH pe acțiune, nu 0.5 | `2 × collateral >= ...` |
| plata după `cancel` rotunjită în sus | `2 × collateral >= ...`, la 1 wei diferență |
| `sell` scade din `collateral` doar suma netă | cele de garantare și solvabilitatea |
| comisionul distribuit de două ori | `balanța >= collateral + comisioane` |
| `merge` plătește 1 wei în plus | solvabilitatea și conservarea ETH-ului |

Am verificat și invers: dacă scot condițiile și cer egalitatea pe ambele outcome-uri după rezolvare, testul pică. Deci condițiile sunt necesare.

### Rulări

- `forge test`: 1000 de rulări per test fuzz (`foundry.toml`).
- Cu `--fuzz-runs 10000` pe `AMMMath.t.sol` și `MarketTrading.t.sol`: toate trec (9 teste fuzz × 10 000 = 90 000 de cazuri).

## 7. Costul de gaz

Din `forge test --match-path test/MarketTrading.t.sol --gas-report`, cu **Foundry 1.8.5**, pe `PredictionMarket` (apelat prin clonă). Valorile sunt gazul de execuție al funcției, fără costul de bază al tranzacției (21 000) și fără overhead-ul clonei.

| Funcție | Mediană | Maxim | Observații |
|---|---:|---:|---|
| `buy` | 129 778 | 177 865 | maximul e la primul mint al unui id (slot nou de balanță și supply) |
| `sell` | 68 744 | 68 765 | burn + transfer de ETH |
| `split` | 140 692 | 144 328 | două mint-uri (DA și NU) |
| `merge` | 61 330 | 61 330 | două burn-uri + transfer de ETH |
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

## 10. Rezolvarea și invarianții condiționați

`MarketResolution` (P3-07) închide piața. Pentru AMM contează ce se întâmplă cu rezervele, cu acțiunile și cu `collateral`.

### Cine poate face ce

| | `Open`, înainte de `expiry` | `Open`, după `expiry` | `Resolved` | `Cancelled` |
|---|---|---|---|---|
| `buy`, `sell`, `split`, `addLiquidity` | da | `TradingClosed` | `WrongState` | `WrongState` |
| `merge` | da | da | `WrongState` | `WrongState` |
| `removeLiquidity` | ETH + restul în acțiuni | la fel | doar acțiuni | doar acțiuni |
| `claimFees` | da | da | da | da |
| `redeem` | `WrongState` | `WrongState` | 1 ETH / acțiune câștigătoare | 0.5 ETH / acțiune |

**De ce `merge` rămâne permis după `expiry`.** O pereche DA + NU valorează exact 1 ETH, orice s-ar întâmpla cu prețul. Cine o unește nu câștigă nimic din faptul că știe deja rezultatul, deci nu e nevoie să aștepte rezolvarea. La `buy` și `sell` e invers: după `expiry` rezultatul se poate ghici, iar cineva ar lua acțiunile câștigătoare ieftin din pool, pe banii LP-urilor.

### Ce se întâmplă cu pool-ul

- `resolve` și `cancel` schimbă doar `state` și `winningOutcome`. Rezervele, prețul și `collateral` rămân cum erau.
- Rezervele sunt tot acțiuni DA și NU, deținute de LP-uri. După rezolvare, `removeLiquidity` i le dă LP-ului ca tokenuri, iar el le răscumpără cu `redeem`, ca orice utilizator.
- `redeem` arde **toate** acțiunile utilizatorului, DA și NU, și scade din `collateral` doar ce plătește.

**Pe exemplul din `01` §4**, cu valorile citite din contract. Alice are 1.872532 DA, în pool sunt 9.107468 DA și 10.98 NU, iar `collateral` e 10.98:

| | Câștigă DA | Câștigă NU | Anulată |
|---|---:|---:|---:|
| Alice primește din `redeem` | 1.872532 | 0 | 0.936266 |
| `collateral` după Alice | 9.107468 | 10.98 | 10.043734 |
| Carla retrage lichiditatea, apoi `redeem` | 9.107468 | 10.98 | 10.043734 |
| Carla, din comisioane | 0.02 | 0.02 | 0.02 |
| rămâne în contract | 913 wei | 1100 wei | 1007 wei |

- În fiecare caz se împarte tot `collateral`-ul. Rămâne doar praful de la cele 1000 de shares blocate.
- Carla a depus 10 ETH. Dacă iese DA, pierde aproximativ 0.87 ETH, iar dacă iese NU, câștigă 1 ETH. LP-ul e contrapartea traderilor: când ei ghicesc, pierderea lui e acoperită doar parțial de comisioane.

### De ce invarianții devin condiționați

Cât piața e `Open`, acțiunile apar și dispar doar în perechi garantate cu ETH, deci ambele egalități sunt adevărate:

```
reserveYes + totalSupply(DA) == collateral
reserveNo  + totalSupply(NU) == collateral
```

**După `Resolved` rămâne doar cea a câștigătorului.** Dacă a ieșit DA, `redeem` arde `y` DA și `n` NU și plătește `y`:
- la DA scad cu `y` și acțiunile, și `collateral`, deci egalitatea se păstrează;
- la NU acțiunile scad cu `n`, iar `collateral` cu `y`. Egalitatea se strică, dar nu contează: acțiunile NU nu mai valorează nimic.

**După `Cancelled` nu mai e valabilă niciuna.** `redeem` plătește `(y + n) / 2`, deci `collateral` nu mai scade în pas nici cu DA, nici cu NU. În locul lor rămâne o singură relație, pe suma celor două:

```
2 × collateral >= reserveYes + totalSupply(DA) + reserveNo + totalSupply(NU)
```

E `>=`, nu `==`, pentru că plata se rotunjește în jos: la un număr impar de wei, jumătatea de wei rămâne în contract.

**Solvabilitatea e valabilă mereu**, în orice stare: `balanța >= collateral + comisioane neretrase`. E garanția care contează pentru utilizatori: oricine are ceva de primit poate fi plătit, indiferent cine retrage primul.

Toate sunt verificate în `test/invariant/` (§6).
