// retelele suportate
export const NETWORKS = {
  31337: {
    name: "Anvil",
    hexChainId: "0x7a69",
    rpcUrl: "http://127.0.0.1:8545",
    explorer: null,
  },
  11155111: {
    name: "Sepolia",
    hexChainId: "0xaa36a7",
    rpcUrl: "https://ethereum-sepolia-rpc.publicnode.com",
    explorer: "https://sepolia.etherscan.io",
  },
};
export const LOCAL_CHAIN_ID = 31337;
export const DEFAULT_CHAIN_ID = LOCAL_CHAIN_ID;

// type = "tx" sau "address", null pe retelele fara explorer
export function explorerLink(chainId, type, value) {
  const explorer = NETWORKS[chainId]?.explorer;
  return explorer ? `${explorer}/${type}/${value}` : null;
}
