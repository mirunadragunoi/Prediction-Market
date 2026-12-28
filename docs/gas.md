# Costul de gaz al contractelor

> **Ciornă** (parte din P2-10). Ce e marcat „de completat” se măsoară după `resolve` și `redeem` (P3-07) și după deploy-ul pe Sepolia (P3-12).

Codul descris aici: `contracts/src/MarketFactory.sol`, `contracts/src/market/MarketLiquidity.sol`, `contracts/src/market/MarketTrading.sol` și `contracts/src/market/MarketBase.sol`. Estimarea pe care o vede utilizatorul înainte de tranzacție e în `frontend/src/lib/gas.js`.

## 1. Cum am măsurat

- **Contractele reale**, compilate cu setările din `foundry.toml` (solc 0.8.37, optimizer cu 200 de rulări), pe un **anvil 1.8.5 pornit de la zero**, după `DeployLocal.s.sol`.
- Dacă nu scrie altfel, valorile sunt `gasUsed` din **receipt-ul tranzacției**. Includ deci costul de bază (21 000), datele trimise și apelul prin clonă, adică tot ce plătește utilizatorul.
- Piața are 10 ETH lichiditate și comision 2%. Limitele de slippage (`minTokensOut`, `minEthOut`, `minShares`) sunt 0. Cu valori reale, datele trimise costă puțin mai mult.
- Fiecare caz separat pornește din aceeași stare, cu `evm_snapshot` și `evm_revert`. Rulate de două ori, măsurătorile din tabelele 3-6 au ieșit identice.

Valorile diferă de cele din `docs/amm.md` §7: acolo sunt din `forge test --gas-report`, adică doar execuția funcției, fără cei 21 000, și au fost luate când comisioanele erau încă un stub.

## 2. Clonă sau contract nou

Factory-ul nu copiază tot codul pentru fiecare piață. Creează o clonă **EIP-1167**, un contract minim care trimite toate apelurile cu `delegatecall` la o singură implementare.

| | Clonă | Contract nou |
|---|---:|---:|
| Mărimea codului (bytes) | 45 | 8 157 |
| Gaz pentru creare | **41 255** | **1 690 985** |

**Cum am măsurat:** mărimea cu `eth_getCode`. Gazul cu `gasleft()` înainte și după `Clones.clone(implementation)`, respectiv `new PredictionMarket()`, dintr-un contract de test trimis pe anvil. E doar crearea, fără `initialize`.

- Clona e de aproximativ **41 de ori** mai ieftină, adică 1 649 730 gaz mai puțin la fiecare piață.
- Diferența vine aproape toată din cod: fiecare byte salvat on-chain costă 200 de gaz, deci 8 157 bytes înseamnă 1 631 400 gaz.
- Implementarea se plătește o singură dată, la deploy: **1 843 598** gaz (receipt-ul din `DeployLocal`).

**Ce plătim în schimb:** fiecare apel trece prin clonă. Am trimis `feeBps()` ca tranzacție: 26 149 gaz prin clonă și 23 483 direct pe implementare, deci **2 666** gaz în plus. O piață ar avea nevoie de aproximativ 619 apeluri ca să piardă ce a economisit la creare.

## 3. Costul pe operație

| Operație | Gaz | Situația măsurată |
|---|---:|---|
| `createMarket` | 417 090 | 10 ETH, fără CID |
| `createMarket` | 483 411 | 10 ETH, CID de 59 de caractere |
| `buy`, prima | 153 764 | 1 ETH pe DA, prima cumpărare din sistem |
| `buy`, a doua | 85 364 | același utilizator, tot 1 ETH pe DA |
| `sell` | 92 938 | jumătate din acțiuni |
| `sell` | 78 538 | toate acțiunile |
| `addLiquidity` | 81 335 | LP nou, 2 ETH, piață la 50% |
| `addLiquidity` | 147 773 | LP nou, 2 ETH, după cele două cumpărări |
| `addLiquidity` | 93 673 | același LP, a doua depunere |
| `removeLiquidity` | 70 864 | jumătate, piață la 50% |
| `removeLiquidity` | 174 322 | jumătate, după cele două cumpărări |
| `removeLiquidity` | 169 522 | tot, după cele două cumpărări |
| `claimFees` | 65 938 | după cele două cumpărări |
| `resolve` | de completat | după P3-07 |
| `redeem` | de completat | după P3-07 |

- **`createMarket`** e cea mai scumpă, pentru că scrie toată starea inițială a pieței. CID-ul costă 66 321 gaz în plus, fiindcă textul se salvează în storage.
- **Lichiditatea pe o piață dezechilibrată** costă mai mult decât la 50%. LP-ul primește și tokenuri (`mint`), iar comisioanele strânse schimbă `feeDebt` și, la retragere, `claimable`.
- **`sell` și `removeLiquidity` pentru tot** sunt mai ieftine decât pentru jumătate, pentru că EVM dă înapoi o parte din gaz când un slot ajunge la 0.

## 4. De ce prima cumpărare e mai scumpă

Un slot de storage care trece de la **0 la o valoare** costă 22 100 gaz. Unul care are deja o valoare și o schimbă costă 5 000. Diferența e de **17 100** gaz per slot.

La prima cumpărare, patru sloturi sunt încă 0:

1. balanța de DA a utilizatorului;
2. supply-ul de DA al pieței;
3. supply-ul total din `OutcomeToken`, comun pentru toate piețele;
4. `accFeePerShare`, pentru că până atunci nu s-a strâns niciun comision.

`153 764 − 85 364 = 68 400 = 4 × 17 100`, exact diferența măsurată.

| Cumpărare de 1 ETH | Gaz | Sloturi noi |
|---|---:|---:|
| prima din sistem | 153 764 | 4 |
| prima dintr-o a doua piață | 136 664 | 3, supply-ul total există deja |
| același utilizator, prima dată pe NU | 119 597 | 2, balanța și supply-ul de NU |
| alt utilizator, prima dată pe DA | 102 464 | 1, doar balanța lui |
| același utilizator, din nou pe DA | 85 364 | 0 |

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
| `createMarket` (fără CID) | 417 090 | 463 474 | **46 384** |
| `buy`, a doua | 85 364 | 89 270 | **3 906** |
| `sell`, jumătate | 92 938 | 96 836 | **3 898** |
| `addLiquidity`, LP nou, după cumpărări | 147 773 | 149 741 | **1 968** |
| `removeLiquidity`, jumătate, după cumpărări | 174 322 | 174 294 | −28 |
| `claimFees` | 65 938 | 65 938 | 0 |

- La creare se scrie un singur slot în loc de patru (`winningOutcome` nu se scrie la creare).
- `buy` și `sell` au nevoie de `state`, `expiry` și `feeBps`. Pachetate, vin dintr-o singură citire în loc de trei.
- `addLiquidity` citește două dintre ele, iar `removeLiquidity` doar `state`, deci acolo nu câștigă nimic. Cele 28 de gaz în plus sunt extragerea valorii din slot.
- Codul pachetat e puțin mai mare, deci implementarea costă cu 26 189 gaz mai mult la deploy (1 843 598 față de 1 817 409). Se recuperează de la prima piață creată.

## 7. Costul pe Sepolia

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

## 8. TODO pentru P2-10

- `resolve` și `redeem` în tabelul din §3, după P3-07.
- Testele de gaz în repo (clonă față de `new`, `claimFees` cu 1 și 20 de LP-uri) și `.gas-snapshot`. Deocamdată măsurătorile sunt făcute cu scripturi din afara repo-ului.
- Costurile de pe Sepolia, după P3-12.

**De ce `forge test` poate da alte valori decât anvil.** Cu `isolate` pornit, Foundry rulează fiecare apel sau creare din test ca o tranzacție separată, deci `gasleft()` prinde și costurile de bază ale tranzacției. În 1.8.5 `isolate` e pornit implicit, în 1.7.1 e oprit. Aceeași măsurătoare din §2, făcută într-un test:

| Foundry | `isolate` | Clonă | Contract nou |
|---|---|---:|---:|
| 1.8.5 și 1.7.1 | oprit | 41 255 | 1 690 985 |
| 1.8.5 și 1.7.1 | pornit | 95 139 | 1 877 953 |

Cu `isolate` oprit, ambele versiuni dau exact valorile de pe anvil. Pentru testele de gaz:

- comparația clonă / contract nou se rulează cu `FOUNDRY_ISOLATE=false` și `FOUNDRY_DYNAMIC_TEST_LINKING=false`. Cu `dynamic_test_linking` pornit (implicit în 1.8.5), Foundry înlocuiește `new` din teste și ies doar 3 012 gaz;
- `isolate` se setează explicit, ca rezultatul să nu depindă de valoarea implicită a versiunii;
- toată echipa folosește aceeași versiune de Foundry pentru `.gas-snapshot`, altfel apar diferențe fără să se fi schimbat codul.
