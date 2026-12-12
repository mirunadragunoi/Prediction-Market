# Prediction Market cu AMM

Proiect Blockchain, grupa 344.

O platformă de piețe de predicție binare (DA/NU) pe prețul unor active, de exemplu „ETH > 4000$ la 31 ianuarie?”. Fiecare piață are un pool AMM în care se tranzacționează acțiuni DA și NU. Furnizorii de lichiditate câștigă comisioane, iar rezolvarea se face automat prin Chainlink price feed.

## Structura repo-ului

```
prediction-market/
├── contracts/   # smart contracts (Foundry)
│   ├── src/         # contractele
│   ├── test/        # teste + mock-uri
│   └── script/      # scripturi de deploy
├── frontend/    # aplicatia web (React + Vite + ethers v6)
└── README.md
```

---

## 1. Ce trebuie instalat

Toată lumea are nevoie de:

| Unealtă | La ce folosește |
|---|---|
| Git | clonare, commit, push |
| Foundry (`forge`, `cast`, `anvil`) | compilare, teste, rețea locală, deploy |
| Node.js (versiunea LTS) și npm | frontend-ul |
| VS Code | editor |
| MetaMask (extensie de browser) | conectarea la aplicație |

Urmează **doar secțiunea pentru sistemul tău**.

### 1A. Windows (prin WSL)

Pe Windows lucrăm **în WSL (Ubuntu)**, nu direct în Windows. Toate comenzile de mai jos (în afară de primul pas) se rulează în terminalul Ubuntu.

**1. Instalează WSL.** Deschide **PowerShell ca administrator** și rulează:

```powershell
wsl --install
```

Repornește calculatorul. La prima deschidere, Ubuntu îți cere un username și o parolă pentru Linux. Ține minte parola, o să-ți trebuiască la `sudo`.

**2. Instalează pachetele de bază** (în terminalul Ubuntu):

```bash
sudo apt update
sudo apt install -y git curl build-essential jq
```

**3. Instalează Foundry:**

```bash
curl -L https://foundry.paradigm.xyz | bash
source ~/.bashrc
foundryup
```

**4. Instalează Node.js** (prin nvm):

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
source ~/.bashrc
nvm install --lts
```

**5. Instalează VS Code** în Windows, de pe https://code.visualstudio.com. Apoi, în VS Code, instalează extensiile **WSL** (de la Microsoft) și **Solidity** (de la Nomic Foundation).

**6. Verifică.** Toate comenzile de mai jos trebuie să afișeze o versiune:

```bash
git --version
forge --version
node -v
npm -v
```

### 1B. macOS

Comenzile se rulează în aplicația **Terminal**.

**1. Instalează Command Line Tools** (aduce și git):

```bash
xcode-select --install
```

**2. Instalează Foundry:**

```bash
curl -L https://foundry.paradigm.xyz | bash
```

La final, scriptul îți spune ce comandă `source ...` să rulezi, de obicei `source ~/.zshenv`. Rulează comanda aceea, sau închide și redeschide Terminalul. Apoi:

```bash
foundryup
```

**3. Instalează Node.js** (prin nvm):

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
```

Închide și redeschide Terminalul, apoi:

```bash
nvm install --lts
```

**4. jq** (îl folosim la copierea ABI-urilor). Verifică dacă îl ai cu `jq --version`. Dacă nu îl ai și folosești Homebrew, rulează `brew install jq`.

**5. Instalează VS Code** de pe https://code.visualstudio.com și extensia **Solidity** (de la Nomic Foundation).

**6. Verifică:**

```bash
git --version
forge --version
node -v
npm -v
```

---

## 2. Acces la GitHub

1. Trimite-i Mirunei username-ul tău de GitHub, ca să te adauge la repo (Settings → Collaborators). Acceptă apoi invitația primită pe mail.
2. La primul `git push`, GitHub **nu acceptă parola contului**. Îți faci un token de acces astfel:
   - GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic) → Generate new token
   - bifezi `repo`, generezi și copiezi tokenul
   - când git îți cere parola, lipești tokenul

   Ca să nu-l introduci de fiecare dată, rulează o singură dată:
   - Windows/WSL: `git config --global credential.helper store`
   - macOS: `git config --global credential.helper osxkeychain`

3. Setează-ți numele și mail-ul, care apar la commit-uri:

```bash
git config --global user.name "Numele Tau"
git config --global user.email "mailul@tau.com"
```

---

## 3. Clonarea proiectului

**Windows (WSL):** cel mai bine e să clonezi în folderul tău din Linux (`~`). Acolo `forge` și `npm` merg mult mai repede decât pe `C:`.

```bash
cd ~
git clone https://github.com/mirunadragunoi/Prediction-Market.git prediction-market
cd prediction-market
code .
```

VS Code se deschide conectat la WSL. În colțul din stânga-jos trebuie să scrie `WSL: Ubuntu`.

Dacă totuși clonezi pe discul Windows (`/mnt/c/...`), rulează o dată în folderul proiectului `git config core.fileMode false`. Altfel git vede toate fișierele ca modificate.

**macOS:**

```bash
cd ~
git clone https://github.com/mirunadragunoi/Prediction-Market.git prediction-market
cd prediction-market
code .
```

Dacă `code .` nu merge pe Mac, deschide VS Code, apasă Cmd+Shift+P, alege **Shell Command: Install 'code' command in PATH** și reîncearcă.

---

## 4. Instalarea dependințelor (o singură dată, după clonare)

Folderul `contracts/lib` nu e pus pe GitHub, așa că fiecare îl instalează local:

```bash
cd contracts
forge install foundry-rs/forge-std --no-git
forge install OpenZeppelin/openzeppelin-contracts@v5.7.0 --no-git
forge build
forge test -vv
```

Toate testele trebuie să apară cu `[PASS]`.

Apoi frontend-ul:

```bash
cd ../frontend
npm install
```

### Fișierul `.env`

Cheile pentru Sepolia stau în `contracts/.env`. Fișierul **nu se pune niciodată pe GitHub**: e deja în `.gitignore`.

```bash
cd ../contracts
cp .env.example .env
```

Completezi apoi în `.env`:

- `SEPOLIA_RPC_URL`: de la Alchemy sau Infura (cont gratuit)
- `PRIVATE_KEY`: cheia unui cont MetaMask **de test**, niciodată cel cu bani reali
- `ETHERSCAN_API_KEY`: de pe etherscan.io (cont gratuit)

Pentru lucrul local cu anvil nu ai nevoie de `.env`.

---

## 5. Rularea locală

Ai nevoie de **3 terminale** (în VS Code poți deschide mai multe cu `+`).

**Terminal 1: rețeaua locală**

```bash
cd contracts
anvil
```

Las-o să ruleze. La pornire afișează 10 conturi cu câte 10000 ETH și cheile lor private.

**Terminal 2: deploy** (după ce există scriptul `script/DeployLocal.s.sol`)

```bash
cd contracts
forge script script/DeployLocal.s.sol \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast \
  --private-key 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
```

Cheia de mai sus e contul 0 din anvil. E publică, deci o folosim **doar** local.

**Terminal 3: frontend**

```bash
cd frontend
npm run dev
```

Deschizi în browser http://localhost:5173.

### MetaMask cu anvil

1. MetaMask → Add network → Add a network manually:
   - Network name: `Anvil`
   - RPC URL: `http://127.0.0.1:8545`
   - Chain ID: `31337`
   - Currency symbol: `ETH`
2. Import account → lipești cheia privată a unui cont afișat de anvil (de exemplu contul 1 sau 2).
3. După ce repornești anvil, MetaMask poate da erori de „nonce”. Le rezolvi din MetaMask → Settings → Advanced → **Clear activity tab data**.

### Copierea ABI-urilor în frontend

După orice modificare la contracte, din rădăcina proiectului:

```bash
cd contracts && forge build && cd ..
for c in MarketFactory PredictionMarket OutcomeToken; do
  jq '.abi' contracts/out/$c.sol/$c.json > frontend/src/abi/$c.json
done
```

---

## 6. Cum lucrăm cu git

`main` trebuie să compileze mereu și să aibă testele trecute. Nu lucrăm direct pe el.

Când începi ceva nou:

```bash
git checkout main
git pull
git checkout -b feature/numele-taskului
```

Când ai terminat (sau la final de zi):

```bash
cd contracts && forge build && forge test && cd ..
git add .
git commit -m "ce am facut, pe scurt"
git push -u origin feature/numele-taskului
```

Pe GitHub deschizi apoi un **Pull Request** către `main`. Un coleg se uită peste el și face merge.

Dacă `main` s-a schimbat cât lucrai:

```bash
git checkout main
git pull
git checkout feature/numele-taskului
git merge main
```

---

## 7. Comenzi utile

| Comandă | Ce face |
|---|---|
| `forge build` | compilează contractele |
| `forge test -vv` | rulează testele |
| `forge test --match-test numeTest -vvvv` | un singur test, cu trace complet |
| `forge snapshot` | salvează costul de gaz pe teste în `.gas-snapshot` |
| `forge fmt` | formatează codul Solidity |
| `anvil` | pornește rețeaua locală |
| `cast call <adresa> "functie()(uint256)" --rpc-url http://127.0.0.1:8545` | citește din contract |
| `cast rpc evm_increaseTime 86400 --rpc-url http://127.0.0.1:8545` | sare o zi în timp pe anvil |
| `npm run dev` | pornește frontend-ul |

### Deploy pe Sepolia (mai târziu)

```bash
cd contracts
source .env
forge script script/Deploy.s.sol --rpc-url sepolia --broadcast --verify --private-key $PRIVATE_KEY
```

---

## 8. Probleme frecvente

| Problemă | Soluție |
|---|---|
| `forge: command not found` | închide și redeschide terminalul, sau rulează `source ~/.bashrc` (Windows) / `source ~/.zshenv` (Mac) |
| `forge build` nu găsește `@openzeppelin/...` | n-ai rulat comenzile `forge install` din secțiunea 4 |
| la `git push`: „Authentication failed” | pui tokenul, nu parola contului (secțiunea 2) |
| la `git push`: „rejected” | rulezi întâi `git pull`, apoi din nou `git push` |
| MetaMask nu se conectează la anvil | verifică dacă rulează `anvil` în terminal și dacă ești pe rețeaua Anvil (chainId 31337) |
| pe Windows, browserul nu ajunge la anvil | pornește anvil cu `anvil --host 0.0.0.0` |
| pagina nu se reîncarcă la modificări (Windows, proiect pe `/mnt/c`) | e deja setat `usePolling` în `vite.config.js`; dacă tot nu merge, repornește `npm run dev` |
