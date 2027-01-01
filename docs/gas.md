# Costul de gaz al contractelor

> **Ciornă** (parte din P2-10). Ce e marcat „de completat” se măsoară după deploy-ul pe Sepolia (P3-12).
>
> **Toate valorile din §2-§6 sunt de pe anvil, nu de pe Sepolia.** Pe Sepolia, tot ce creează stare nouă (contracte, sloturi noi) costă mult mai mult, de exemplu implementarea de aproximativ 7 ori. Cauza e în §7.

Codul descris aici: `contracts/src/MarketFactory.sol`, `contracts/src/market/MarketLiquidity.sol`, `contracts/src/market/MarketTrading.sol`, `contracts/src/market/MarketResolution.sol` și `contracts/src/market/MarketBase.sol`. Estimarea pe care o vede utilizatorul înainte de tranzacție e în `frontend/src/lib/gas.js`.

## 1. Cum am măsurat

- **Contractele reale**, compilate cu setările din `foundry.toml` (solc 0.8.37, optimizer cu 200 de rulări), pe un **anvil 1.8.5 pornit de la zero**, cu o singură piață, creată ca prima din `DeployLocal.s.sol`. Remăsurate după ce au apărut `resolve`, `cancel` și `redeem`, care au mărit codul.
- Dacă nu scrie altfel, valorile sunt `gasUsed` din **receipt-ul tranzacției**. Includ deci costul de bază (21 000), datele trimise și apelul prin clonă, adică tot ce plătește utilizatorul.
- Piața are 10 ETH lichiditate și comision 2%. Limitele de slippage (`minTokensOut`, `minEthOut`, `minShares`) sunt 0. Cu valori reale, datele trimise costă puțin mai mult.
- Fiecare caz separat pornește din aceeași stare, cu `evm_snapshot` și `evm_revert`. Rulate de două ori, măsurătorile au ieșit identice.

Valorile diferă de cele din `docs/amm.md` §7: acolo sunt din `forge test --gas-report`, adică doar execuția funcției, fără cei 21 000, și au fost luate când comisioanele erau încă un stub.

## 2. Clonă sau contract nou

Factory-ul nu copiază tot codul pentru fiecare piață. Creează o clonă **EIP-1167**, un contract minim care trimite toate apelurile cu `delegatecall` la o singură implementare.

| | Clonă | Contract nou |
|---|---:|---:|
| Mărimea codului (bytes) | 45 | 10 045 |
| Gaz pentru creare | **41 250** | **2 067 322** |

**Cum am măsurat:** mărimea cu `eth_getCode`. Gazul cu `gasleft()` înainte și după creare, în `test_Clone_CheaperThanNew` din `contracts/test/Gas.t.sol`. E doar crearea, fără `initialize`.

- Clona e de aproximativ **50 de ori** mai ieftină, adică 2 026 072 gaz mai puțin la fiecare piață.
- Diferența vine aproape toată din cod: fiecare byte salvat on-chain costă 200 de gaz, deci 10 045 bytes înseamnă 2 009 000 gaz.
- Implementarea se plătește o singură dată, la deploy: **2 251 943** gaz (receipt-ul din `DeployLocal`).

**Ce plătim în schimb:** fiecare apel trece prin clonă. Am trimis `feeBps()` ca tranzacție: 26 104 gaz prin clonă și 23 438 direct pe implementare, deci **2 666** gaz în plus. O piață ar avea nevoie de aproximativ 760 de apeluri ca să piardă ce a economisit la creare.

## 3. Costul pe operație

| Operație | Gaz | Situația măsurată |
|---|---:|---|
| `createMarket` | 417 160 | 10 ETH, fără CID |
| `createMarket` | 483 481 | 10 ETH, CID de 59 de caractere |
| `buy`, prima | 153 776 | 1 ETH pe DA, prima cumpărare din sistem |
| `buy`, a doua | 85 376 | același utilizator, tot 1 ETH pe DA |
| `sell` | 92 972 | jumătate din acțiuni |
| `sell` | 78 572 | toate acțiunile |
| `addLiquidity` | 81 369 | LP nou, 2 ETH, piață la 50% |
| `addLiquidity` | 147 807 | LP nou, 2 ETH, după cele două cumpărări |
| `addLiquidity` | 93 707 | același LP, a doua depunere |
| `removeLiquidity` | 70 888 | jumătate, piață la 50% |
| `removeLiquidity` | 174 322 | jumătate, după cele două cumpărări |
| `removeLiquidity` | 169 522 | tot, după cele două cumpărări |
| `claimFees` | 65 938 | după cele două cumpărări |
| `resolve` | 48 388 | primul preț de după expirare, feed mock |
| `redeem` | 70 453 | are doar DA, a ieșit DA |
| `redeem` | 79 417 | are DA și NU, a ieșit DA |
| `redeem` | 60 701 | are doar NU, a ieșit DA, deci nu primește ETH |
| `cancel` | 30 170 | la 3 zile după expirare |
| `redeem` | 70 454 | după `cancel`, are doar DA |

- **`createMarket`** e cea mai scumpă, pentru că scrie toată starea inițială a pieței. CID-ul costă 66 321 gaz în plus, fiindcă textul se salvează în storage.
- **`resolve`** e ieftină: citește două round-uri din oracol și scrie doar slotul 0, care are deja o valoare. Cu un feed Chainlink real costă mai mult decât cu mock-ul, pentru că apelul trece printr-un contract în plus.
- **`redeem`** arde tokenurile, deci are câte un `burn` pentru fiecare tip de acțiune pe care îl are utilizatorul. Cine a pierdut nu mai plătește transferul de ETH.
- **Lichiditatea pe o piață dezechilibrată** costă mai mult decât la 50%. LP-ul primește și tokenuri (`mint`), iar comisioanele strânse schimbă `feeDebt` și, la retragere, `claimable`.
- **`sell` și `removeLiquidity` pentru tot** sunt mai ieftine decât pentru jumătate, pentru că EVM dă înapoi o parte din gaz când un slot ajunge la 0.

## 4. De ce prima cumpărare e mai scumpă

Un slot de storage care trece de la **0 la o valoare** costă 22 100 gaz. Unul care are deja o valoare și o schimbă costă 5 000. Diferența e de **17 100** gaz per slot.

La prima cumpărare, patru sloturi sunt încă 0:

1. balanța de DA a utilizatorului;
2. supply-ul de DA al pieței;
3. supply-ul total din `OutcomeToken`, comun pentru toate piețele;
4. `accFeePerShare`, pentru că până atunci nu s-a strâns niciun comision.

`153 776 − 85 376 = 68 400 = 4 × 17 100`, exact diferența măsurată.

| Cumpărare de 1 ETH | Gaz | Sloturi noi |
|---|---:|---:|
| prima din sistem | 153 776 | 4 |
| prima dintr-o a doua piață | 136 676 | 3, supply-ul total există deja |
| același utilizator, prima dată pe NU | 119 609 | 2, balanța și supply-ul de NU |
| alt utilizator, prima dată pe DA | 102 476 | 1, doar balanța lui |
| același utilizator, din nou pe DA | 85 376 | 0 |

În practică, un utilizator nou pe o piață activă plătește cam 102 000 de gaz, nu 154 000.

## 5. Comisioane fără bucle

| | 1 LP | 21 de LP-uri |
|---|---:|---:|
| `claimFees` | 65 938 | 65 938 |

**Cum am măsurat:** aceeași retragere a Carlei, o dată singură și o dată după ce au mai intrat 20 de LP-uri, din receipt-uri.

Costul e identic, pentru că `claimFees` citește doar `accFeePerShare` și datele celui care retrage (`01` §6.7). Cu o buclă peste LP-uri, costul ar crește cu fiecare LP, iar la un număr mare tranzacția nu ar mai încăpea într-un bloc.

## 6. Slotul 0 pachetat

EVM lucrează cu sloturi de 32 bytes. În `MarketBase`, cinci variabile mici ocupă împreună exact un slot (`forge inspect PredictionMarket storageLayout`):

| Variabilă | Slot | Offset | Bytes |
|---|---:|---:|---:|
| `feed` | 0 | 0 | 20 |
| `expiry` | 0 | 20 | 8 |
| `state` | 0 | 28 | 1 |
| `winningOutcome` | 0 | 29 | 1 |
| `feeBps` | 0 | 30 | 2 |

**Cum am măsurat:** pe o copie a contractelor am schimbat doar ordinea variabilelor din `MarketBase`, ca fiecare dintre cele cinci să stea singură într-un slot. Apoi am rulat aceleași tranzacții pe un anvil nou.

| Operație | Pachetat | Nepachetat | Economie |
|---|---:|---:|---:|
| `createMarket` (fără CID) | 417 160 | 463 544 | **46 384** |
| `buy`, a doua | 85 376 | 89 282 | **3 906** |
| `sell`, jumătate | 92 972 | 96 870 | **3 898** |
| `addLiquidity`, LP nou, după cumpărări | 147 807 | 149 775 | **1 968** |
| `removeLiquidity`, jumătate, după cumpărări | 174 322 | 174 294 | −28 |
| `claimFees` | 65 938 | 65 938 | 0 |
| `resolve` | 48 388 | 71 551 | **23 163** |
| `redeem`, doar DA | 70 453 | 72 393 | **1 940** |

- La creare se scrie un singur slot în loc de patru (`winningOutcome` nu se scrie la creare).
- `buy` și `sell` au nevoie de `state`, `expiry` și `feeBps`. Pachetate, vin dintr-o singură citire în loc de trei.
- `addLiquidity` citește două dintre ele, iar `removeLiquidity` doar `state`, deci acolo nu câștigă nimic. Cele 28 de gaz în plus sunt extragerea valorii din slot.
- `resolve` schimbă `state`. Pachetat, slotul are deja o valoare; singur, ar trece de la 0 la 1, adică un slot nou.
- Codul pachetat e puțin mai mare, deci implementarea costă cu 48 868 gaz mai mult la deploy (2 251 943 față de 2 203 075). Se recuperează de la a doua piață creată.

## 7. Costul pe Sepolia

**Aici regulile de gaz sunt altele decât pe anvil.** Pe 6 octombrie 2026, Sepolia a trecut la upgrade-ul Glamsterdam ([EIP-7773](https://eips.ethereum.org/EIPS/eip-7773)), care include [EIP-8037, „State Creation Gas Cost Increase”](https://eips.ethereum.org/EIPS/eip-8037). Scopul lui e să încetinească creșterea stării: fiecare byte de stare nouă costă 1 530 de gaz. Anvil 1.8.5, cu setările noastre, folosește încă regulile vechi.

| Ce se creează | Înainte (și pe anvil) | Cu EIP-8037 | De câte ori |
|---|---:|---:|---:|
| un byte de cod salvat | 200 | 1 530 | 7.65 |
| un cont sau contract nou | 32 000 | 120 × 1 530 = 183 600 | 5.7 |
| un slot de storage nou | 20 000 | 64 × 1 530 = 97 920 | 4.9 |

În tabel e doar partea pentru stare nouă; execuția se plătește separat, pe lângă ea.

**Se potrivește cu ce a găsit P3** (`docs/deploy.md` §3, de aproximativ 7 ori mai mult). `cast estimate --create` pe Sepolia, pe 1 ianuarie 2027, dă 15 798 251 de gaz pentru implementare, față de 2 251 943 pe anvil. Din EIP, numai starea nouă înseamnă `(10 045 + 120) × 1 530 = 15 552 450`, adică 98% din estimare. E o estimare, nu un receipt.

**Ce înseamnă pentru noi:**

- clona e și mai avantajoasă: la fiecare piață salvăm 45 de bytes de cod în loc de 10 045;
- `createMarket` și prima cumpărare dintr-o piață vor costa și ele mai mult decât în §3, pentru că scriu sloturi noi. Cât anume, aflăm din receipt-uri;
- `GasInfo` nu depinde de tabelele de aici: cere estimarea de la rețeaua pe care e utilizatorul.

De completat după P3-12, din `cast receipt <txHash> --rpc-url sepolia`, cu `gasUsed × effectiveGasPrice`.

| Operație | Gaz | Cost (ETH) | Tranzacție |
|---|---:|---:|---|
| deploy implementare | de completat | de completat | de completat |
| deploy factory | de completat | de completat | de completat |
| `createMarket` | de completat | de completat | de completat |
| `buy` | de completat | de completat | de completat |
| `sell` | de completat | de completat | de completat |
| `resolve` | de completat | de completat | de completat |
| `redeem` | de completat | de completat | de completat |

## 8. Testele de gaz și `.gas-snapshot`

`contracts/test/Gas.t.sol` verifică la fiecare `forge test` ce susține documentul: clona e de peste 40 de ori mai ieftină decât un contract nou, `claimFees` costă la fel cu 1 și cu 21 de LP-uri, iar prima cumpărare plătește exact patru sloturi noi.

`.gas-snapshot` ține gazul fiecărui test din fișierul ăsta, ca să se vadă dacă o schimbare în contracte le scumpește. Valorile includ și pregătirea din test, deci nu se compară cu tabelele de mai sus.

```bash
cd contracts
forge snapshot --match-path test/Gas.t.sol --check   # compar cu ce e pe git
forge snapshot --match-path test/Gas.t.sol           # actualizez, doar daca schimbarea e voita
```

**Ce mai lipsește din P2-10:** costurile de pe Sepolia din §7, după P3-12.

**De ce `forge test` poate da alte valori decât anvil.** Cu `isolate` pornit, Foundry rulează fiecare apel sau creare din test ca o tranzacție separată, deci `gasleft()` prinde și costurile de bază ale tranzacției. În 1.8.5 `isolate` e pornit implicit, în 1.7.1 e oprit. În `Gas.t.sol` e setat explicit:

- `isolate` e pornit, ca fiecare apel să coste cât o tranzacție reală. `vm.lastCallGas()` dă atunci aceleași valori ca receipt-urile de pe anvil, înainte de refund;
- la comparația clonă / contract nou e oprit, ca să măsoare doar crearea. Cu `dynamic_test_linking` pornit (implicit în 1.8.5), Foundry înlocuiește `new` din teste și ies doar aproximativ 3 000 de gaz, așa că testul creează contractul din `creationCode`;
- toată echipa folosește aceeași versiune de Foundry pentru `.gas-snapshot`, altfel apar diferențe fără să se fi schimbat codul.
