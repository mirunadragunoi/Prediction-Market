import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react";
import { ethers } from "ethers";
import { DEFAULT_CHAIN_ID, NETWORKS } from "../config/networks.js";
import { decodeError } from "../lib/errors.js";

const ethereum = globalThis.window?.ethereum;

export const WalletContext = createContext(null);

// { provider, signer, account, chainId, balance, connect, switchNetwork, isSupported, refreshBalance,
//   hasWallet, connecting, error }
// provider exista si inainte de conectare, deci pietele se pot citi fara cont
export function useWallet() {
  const wallet = useContext(WalletContext);
  if (!wallet) throw new Error("useWallet merge doar in interiorul lui WalletContext");
  return wallet;
}

async function requestSwitch(chainId) {
  const { hexChainId, name, rpcUrl, explorer } = NETWORKS[chainId];
  try {
    await ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: hexChainId }] });
  } catch (err) {
    // 4902 = metamask nu stie reteaua, pe mobil codul e in originalError
    if (err.code !== 4902 && err.data?.originalError?.code !== 4902) throw err;
    await ethereum.request({
      method: "wallet_addEthereumChain",
      params: [
        {
          chainId: hexChainId,
          chainName: name,
          rpcUrls: [rpcUrl],
          nativeCurrency: { name: "Ether", symbol: "ETH", decimals: 18 },
          ...(explorer && { blockExplorerUrls: [explorer] }),
        },
      ],
    });
  }
}

// starea portofelului, se apeleaza o singura data, in App.jsx
// restul componentelor o iau cu useWallet
export function useWalletState() {
  const [chainId, setChainId] = useState(null);
  const [account, setAccount] = useState(null);
  const [balance, setBalance] = useState(null);
  const [connecting, setConnecting] = useState(false);
  const [error, setError] = useState(null);

  useEffect(() => {
    if (!ethereum) return;
    let active = true;
    const onAccounts = (accounts) => {
      if (active) setAccount(accounts.length > 0 ? ethers.getAddress(accounts[0]) : null);
    };
    const onChain = (hex) => {
      if (active) setChainId(Number(hex));
    };
    const onError = (err) => {
      if (active) setError(decodeError(err));
    };
    ethereum.on("accountsChanged", onAccounts);
    ethereum.on("chainChanged", onChain);
    // eth_accounts nu deschide metamask, intoarce contul doar daca e deja conectat
    ethereum.request({ method: "eth_chainId" }).then(onChain, onError);
    ethereum.request({ method: "eth_accounts" }).then(onAccounts, onError);
    return () => {
      active = false;
      ethereum.removeListener("accountsChanged", onAccounts);
      ethereum.removeListener("chainChanged", onChain);
    };
  }, []);

  // provider nou la fiecare retea, altfel ethers da eroare ca s a schimbat reteaua
  // polling = events prin eth_getLogs, nu toate rpc urile publice tin minte filtre
  const provider = useMemo(
    () => (chainId === null ? null : new ethers.BrowserProvider(ethereum, chainId, { polling: true })),
    [chainId],
  );
  const signer = useMemo(
    () => (provider && account ? new ethers.JsonRpcSigner(provider, account) : null),
    [provider, account],
  );

  const lastBalance = useRef(0);
  const refreshBalance = useCallback(async () => {
    const request = ++lastBalance.current;
    let value = null;
    try {
      if (provider && account) value = await provider.getBalance(account);
    } catch {
      // fara balanta aplicatia merge in continuare
    }
    // intre timp s a schimbat contul sau reteaua
    if (request === lastBalance.current) setBalance(value);
  }, [provider, account]);

  useEffect(() => {
    refreshBalance();
  }, [refreshBalance]);

  const connect = useCallback(async () => {
    setConnecting(true);
    setError(null);
    try {
      const accounts = await ethereum.request({ method: "eth_requestAccounts" });
      setAccount(ethers.getAddress(accounts[0]));
    } catch (err) {
      setError(decodeError(err));
    } finally {
      setConnecting(false);
    }
  }, []);

  const switchNetwork = useCallback(async (target = DEFAULT_CHAIN_ID) => {
    setError(null);
    try {
      await requestSwitch(target);
    } catch (err) {
      setError(decodeError(err));
    }
  }, []);

  return useMemo(
    () => ({
      provider,
      signer,
      account,
      chainId,
      balance,
      connect,
      switchNetwork,
      isSupported: chainId !== null && chainId in NETWORKS,
      refreshBalance,
      hasWallet: Boolean(ethereum),
      connecting,
      error,
    }),
    [provider, signer, account, chainId, balance, connect, switchNetwork, refreshBalance, connecting, error],
  );
}
