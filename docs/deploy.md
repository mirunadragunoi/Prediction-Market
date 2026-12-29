# Deploy local și pe Sepolia

> **Ciornă** (parte din P3-14). Adresele de pe Sepolia se completează după deploy-ul real (P3-12).

## 1. Local, pe anvil

Din rădăcina proiectului, cu dependințele instalate (README, secțiunea 4):

```bash
# terminal 1
anvil

# terminal 2, din radacina
cd contracts
forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
cd ..
./scripts/sync-frontend.sh

# terminal 3
cd frontend && npm run dev
```

Pe un anvil proaspăt, adresele ies mereu la fel. După ce repornești anvil, faci din nou deploy, iar în MetaMask: Settings → Advanced → Clear activity tab data.

## 2. `scripts/sync-frontend.sh`

Copiază ABI-urile din `contracts/out` în `frontend/src/abi` și adresele din `contracts/deployments` în `frontend/src/config/addresses.<chainId>.json`. Fișierele generate nu se editează de mână.

- Îl rulezi după orice deploy nou și după orice schimbare de ABI (cu `forge build` înainte).
- Are nevoie doar de Node, pe care îl ai deja pentru frontend. Pe Windows, dacă ai Node doar în Windows și nu și în WSL, îl rulezi din Git Bash.
- `lib/contracts.js` încarcă singur toate fișierele `addresses.*.json`, deci o rețea nouă nu cere cod nou.

## 3. Sepolia

**Ce îți trebuie** în `contracts/.env` (nu se pune niciodată pe GitHub):

- `SEPOLIA_RPC_URL`;
- `PRIVATE_KEY`, cheia unui cont **doar de test**. Nu folosi conturile din anvil: cheile lor sunt publice;
- `ETHERSCAN_API_KEY`.

Contul are nevoie de 0.05 ETH pentru lichiditatea primei piețe, plus gazul.

**Întâi o simulare**, care nu trimite nimic și nu scrie fișierul de adrese:

```bash
cd contracts
source .env
forge script script/Deploy.s.sol --rpc-url sepolia --private-key $PRIVATE_KEY
```

**Apoi deploy-ul:**

```bash
forge script script/Deploy.s.sol --rpc-url sepolia --private-key $PRIVATE_KEY \
  --broadcast --verify --slow --skip-simulation
cd ..
./scripts/sync-frontend.sh
```

**De ce `--slow --skip-simulation`.** Regulile de gaz de pe Sepolia s-au schimbat: crearea contractelor costă mult mai mult. Implementarea cere cam 16 milioane de gaz, iar Foundry 1.8.5, cu setările noastre, calculează local 2.25 milioane. Fără aceste opțiuni, tranzacția pleacă cu prea puțin gaz și eșuează. Cu `--skip-simulation`, limita o dă chiar rețeaua, iar `--slow` așteaptă confirmarea fiecărei tranzacții înainte de următoarea. Măsurat pe 29.12.2026, cu `cast estimate` pe Sepolia și cu un deploy complet pe un fork local.

Scriptul face, în ordine: implementarea, factory-ul (care creează `OutcomeToken`), permite feed-urile ETH/USD și BTC/USD și creează o piață de 7 zile cu pragul la prețul curent, rotunjit la 100 $. Adresele ajung în `contracts/deployments/11155111.json`, împreună cu `deployBlock`, blocul de la care frontend-ul caută events.

**De verificat după deploy:**

- [ ] pe Etherscan, factory-ul și implementarea au codul verificat;
- [ ] piața apare ca „Minimal Proxy” și are tab-ul „Read as Proxy”;
- [ ] `OutcomeToken` e creat din constructorul factory-ului, deci verifică separat că are codul publicat;
- [ ] frontend-ul, pe Sepolia, arată piața, iar pagina Demo nu apare;
- [ ] hash-urile tranzacțiilor ajung la P2, pentru `docs/gas.md` §7.

| Contract | Adresă |
|---|---|
| `MarketFactory` | de completat |
| `OutcomeToken` | de completat |
| `PredictionMarket` (implementare) | de completat |
| Feed ETH/USD | [`0x694A…5306`](https://sepolia.etherscan.io/address/0x694AA1769357215DE4FAC081bf1f309aDC325306) |
| Feed BTC/USD | [`0x1b44…Ee43`](https://sepolia.etherscan.io/address/0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43) |

## 4. Fork test

Testează rezolvarea pe feed-ul Chainlink real, cu round-uri deja publicate:

```bash
cd contracts
source .env && export SEPOLIA_RPC_URL
forge test --match-path test/Fork.t.sol -vv
```

Fără `SEPOLIA_RPC_URL`, testele se sar, deci `forge test` merge și fără internet.
