# Scenariul de demo

> **Ciornă** (parte din P3-14). Pașii marcați cu *P1* sau *P2* folosesc panouri care nu trimit încă tranzacții. Restul au fost rulați automat pe anvil, cu un portofel simulat; mai trebuie trecuți o dată cu MetaMask.

## Pregătire (înainte de prezentare)

1. Pornești anvil, faci deploy, `sync-frontend.sh` și `npm run dev` (vezi `docs/deploy.md` §1).
2. În MetaMask ai rețeaua Anvil și două conturi importate din lista afișată de anvil: contul 1 (**Alice**) și contul 2 (**Bob**). Contul 0 e cel care a făcut deploy-ul.
3. Dacă anvil a fost repornit: Settings → Advanced → Clear activity tab data, pentru ambele conturi.
4. Deschizi http://localhost:5173 și verifici că vezi piața „ETH/USD ≥ 3500 $”.

Anvil nu merge înapoi în timp. Dacă repeți demo-ul, îl repornești și faci din nou deploy.

## Fluxul principal

| # | Cine | Ce faci | Ce se vede |
|---|---|---|---|
| 1 | Alice | Conectează portofelul | adresa, balanța și rețeaua în header |
| 2 | Alice | Deschide piața | DA 50%, 10 ETH lichiditate |
| 3 | Alice | *P1:* cumpără DA cu 1 ETH | ~1.8725 DA, probabilitatea urcă la 54.7%, activitatea apare live |
| 4 | Alice | Încearcă din nou și **respinge** în MetaMask | „Ai respins cererea in MetaMask.” |
| 5 | Bob | *P1:* cumpără NU cu 1 ETH | probabilitatea coboară |
| 6 | Bob | *P2:* adaugă lichiditate | prețul nu se schimbă |
| 7 | oricine | Demo → **+7 zile** | ora din lanț trece de expirare |
| 8 | oricine | Deschide piața (filtrul Expirate) | „Se asteapta primul pret Chainlink dupa expirare” |
| 9 | oricine | Demo → preț **4000** → Publică | round-ul crește |
| 10 | oricine | Demo → preț **3000** → Publică | al doilea round de după expirare |
| 11 | oricine | Deschide piața | „Pretul care decide: 4000 $”, deci primul round, nu ultimul |
| 12 | oricine | **Rezolvă piața** | „Rezolvata: DA” |
| 13 | Alice | **Răscumpără** | primește 1 ETH pentru fiecare DA |
| 14 | Bob | Deschide piața | acțiunile lui NU nu au câștigat |

Pașii 9-11 merită explicați: chiar dacă prețul a scăzut între timp, contractul acceptă doar **primul** round de după expirare, deci nimeni nu poate alege un preț convenabil.

**Până când P1 activează butoanele din `TradePanel`**, pașii 3 și 5 se pot înlocui cu „Avansat → Împarte” (1 ETH devine 1 DA + 1 NU) sau se cumpără din terminal:

```bash
cast send <piata> "buy(uint8,uint256)" 0 0 --value 1ether --rpc-url http://127.0.0.1:8545 --private-key <cheia lui Alice>
```

## Anularea

Pe o piață expirată fără niciun preț publicat după expirare:

1. Demo → **+3 zile**, apoi deschizi piața;
2. apeși **Anulează piața**;
3. fiecare acțiune, DA sau NU, se răscumpără cu 0.5 ETH.

## Dacă ceva nu merge

| Problemă | Soluție |
|---|---|
| „Nu am putut citi pietele” | anvil e oprit sau nu s-a făcut deploy după repornire |
| tranzacția rămâne în așteptare | Clear activity tab data în MetaMask |
| nu apare „Rezolvă piața” | nu s-a publicat un preț **după** expirare; apoi „Verifică din nou” |
| „piata se poate doar anula” | primul preț a venit la mai mult de o zi după expirare |
