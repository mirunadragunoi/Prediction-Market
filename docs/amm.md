# AMM-ul pieței de predicție

> **Ciornă** (parte din P1-12). Secțiunile marcate „TODO după P2/P3” se completează după ce sunt gata lichiditatea, rezolvarea și invariant tests.

Codul descris aici: `contracts/src/libraries/AMMMath.sol` (formulele) și `contracts/src/market/MarketTrading.sol` (`buy`, `sell`, `split`, `merge`, quote-uri, preț). Exemplul numeric e cel din `01-descriere-proiect.md` §4.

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
- **Manipularea raportului shares / rezerve (atacul „primului depunător”).** Fără shares blocate, cineva ar putea retrage aproape tot, să rămână cu 1 wei de shares și apoi să umfle rezervele raportate la acel wei prin tranzacții. Următorul LP ar primi, din cauza rotunjirii în jos, 0 shares pentru depunerea lui, iar atacatorul i-ar lua banii. Cu 1000 wei blocați, raportul nu mai poate fi împins până acolo.

**Regula `NoLiquidity`:** `buy`, `sell`, `quoteBuy`, `quoteSell` dau revert dacă `totalShares <= LOCKED_SHARES`, adică au rămas doar shares-urile blocate. Pe un pool cu rezerve de câteva sute de wei, prețul ar sări de la 1% la 99% cu orice tranzacție, iar rotunjirile ar domina calculul. Mai bine refuzăm tranzacția decât să executăm un preț absurd.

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

### `test/MarketTrading.t.sol`: 31 de teste

Piața se creează direct în `setUp` (`OutcomeToken`, clonă de `PredictionMarket`, `initialize` cu 10 ETH), până apar factory-ul (P2-02) și `BaseTest` (P3-05).
- exemplul din `01` §4: 1 ETH → ≈ 1.8725 DA, preț ≈ 54.7%, vânzare înapoi ≈ 0.9604 ETH;
- quote-urile coincid cu tranzacțiile reale;
- events `Bought`, `Sold`, `Split`, `Merged` cu toate argumentele;
- toate erorile: `SlippageExceeded`, `TradingClosed`, `InvalidOutcome`, `ZeroAmount`, `NoLiquidity`, `WrongState`, `ERC1155InsufficientBalance`, `TransferFailed` la reintrare;
- split + merge întorc exact suma, merge e permis și după `expiry`;
- balanța ETH a pieței ≥ `collateral` (comisioanele rămân în contract cât `_distributeFee` e stub);
- 2 teste fuzz: dus-întors pe piață fără profit și solvabil; split/merge parțial cu sume exacte.

### Rulări

- `forge test`: 1000 de rulări per test fuzz (`foundry.toml`).
- `forge test --match-path test/AMMMath.t.sol --fuzz-runs 10000` și la fel pe `MarketTrading.t.sol`: **10 000 de rulări per test fuzz**, toate trec (8 teste fuzz × 10 000 = 80 000 de cazuri).

## 7. Costul de gaz

Din `forge test --match-path test/MarketTrading.t.sol --gas-report`, pe `PredictionMarket` (apelat prin clonă). Valorile sunt gazul de execuție al funcției, fără costul de bază al tranzacției (21 000) și fără overhead-ul clonei.

| Funcție | Mediană | Maxim | Observații |
|---|---:|---:|---|
| `buy` | 107 164 | 155 251 | maximul e la primul mint al unui id (slot nou de balanță și supply) |
| `sell` | 63 222 | 63 243 | burn + transfer de ETH |
| `split` | 140 680 | 144 316 | două mint-uri (DA și NU) |
| `merge` | 61 308 | 61 308 | două burn-uri + transfer de ETH |
| `quoteBuy` | 10 899 | 10 899 | `view`, gratuit apelat din frontend |
| `quoteSell` | 7 074 | 11 577 | `view` (include `sqrt`) |
| `priceYes` | 4 804 | 4 804 | `view` |

Minimele din raport (≈ 3 000 de gaz) sunt tranzacțiile care dau revert în teste, așa că nu le-am trecut. Analiza completă de gaz (`.gas-snapshot`, `docs/gas.md`) e la P2 (P2-10).

## 8. TODO după P2/P3

### Comisioanele LP (după P2-04)
TODO după P2: cum ajunge comisionul din `buy`/`sell` la LP-uri prin `_distributeFee` (`accFeePerShare`, `feeDebt`, `claimable`, `claimFees`), cu exemplul lui Bob. Acum stub-ul e gol și comisionul rămâne în contract.

### Moștenirea pe 3 module
TODO după P2/P3: `PredictionMarket is MarketTrading, MarketLiquidity, MarketResolution`, toate peste `MarketBase`; liniarizarea C3 și cum apelează trading-ul fct implementate în alte module (`_distributeFee`, `_addLiquidity`).

### Invariant tests (P1-10)
TODO după P2/P3: rezultatele pt `reserveYes + supply(DA) == collateral`, la fel pt NU, și `balance >= collateral + comisioane neretrase`, cu handler-ul pe toate acțiunile (`buy`, `sell`, `split`, `merge`, lichiditate, rezolvare, `redeem`). Număr de rulări și adâncime.

### Rezolvarea (după P3-07)
TODO după P3: ce se întâmplă cu rezervele la `Resolved` și `Cancelled`, cum se răscumpără acțiunile cu `redeem`, de ce `merge` rămâne permis după `expiry` până la rezolvare, testul `WrongState` mutat de pe `vm.store` pe `_resolveWith` din `BaseTest`.
