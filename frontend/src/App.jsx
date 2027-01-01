import { useMemo, useState } from "react";
import CreateMarketForm from "./components/CreateMarketForm.jsx";
import DemoPanel from "./components/DemoPanel.jsx";
import Header from "./components/Header.jsx";
import MarketList from "./components/MarketList.jsx";
import MarketPage from "./components/MarketPage.jsx";
import { LOCAL_CHAIN_ID, explorerLink } from "./config/networks.js";
import { WalletContext, useWalletState } from "./hooks/useWallet.js";
import { getContracts, getMarket } from "./lib/contracts.js";

const HOME = { page: "list", marketAddress: null };

function ContractLinks({ chainId, contracts, marketAddress }) {
  const links = [
    ["Factory", contracts.addresses.factory],
    ["Tokenuri", contracts.addresses.outcomeToken],
    ["Piata deschisa", marketAddress],
  ].filter(([, address]) => address && explorerLink(chainId, "address", address));
  if (links.length === 0) return null;

  return (
    <footer className="app-footer">
      Contracte pe Etherscan:
      {links.map(([label, address]) => (
        <a key={label} href={explorerLink(chainId, "address", address)} target="_blank" rel="noreferrer">
          {label}
        </a>
      ))}
    </footer>
  );
}

// navigare fara router, pagina deschisa sta in stare
function Main({ wallet }) {
  const { provider, account, chainId, isSupported } = wallet;
  const [{ page, marketAddress }, setView] = useState(HOME);
  // hook urile din lista si pagina pietei recitesc cand se schimba contractele, deci trebuie sa fie stabile
  const contracts = useMemo(() => (provider ? getContracts(chainId, provider) : null), [provider, chainId]);

  const pages = [
    { id: "list", label: "Piete" },
    { id: "create", label: "Creeaza o piata" },
    ...(chainId === LOCAL_CHAIN_ID ? [{ id: "demo", label: "Demo" }] : []),
  ];
  const data = {
    factory: contracts?.factory,
    token: contracts?.token,
    feedLabels: contracts?.feedLabels,
    provider,
    getMarket,
  };

  return (
    <>
      <Header pages={pages} current={page} onNavigate={(id) => setView({ page: id, marketAddress: null })} />
      <main>
        {isSupported && !contracts && <p className="banner">Contractele nu sunt inca puse pe reteaua asta.</p>}
        {page === "list" && (
          <MarketList {...data} onSelect={(address) => setView({ page: "market", marketAddress: address })} />
        )}
        {page === "market" && (
          <MarketPage
            {...data}
            address={marketAddress}
            deployBlock={contracts?.deployBlock}
            account={account}
            onBack={() => setView(HOME)}
          />
        )}
        {page === "create" && (
          <section className="page">
            <h1>Creeaza o piata</h1>
            {contracts && (
              <CreateMarketForm
                contracts={contracts}
                onCreated={(address) => setView({ page: "market", marketAddress: address })}
              />
            )}
          </section>
        )}
        {page === "demo" && contracts && <DemoPanel feeds={contracts.feeds} />}
      </main>
      {contracts && <ContractLinks chainId={chainId} contracts={contracts} marketAddress={marketAddress} />}
    </>
  );
}

export default function App() {
  const wallet = useWalletState();
  return (
    <WalletContext value={wallet}>
      {/* alta retea = alte piete, deci o iau de la lista */}
      <Main key={wallet.chainId} wallet={wallet} />
    </WalletContext>
  );
}
