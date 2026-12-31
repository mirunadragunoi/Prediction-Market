import { ethers } from "ethers";
import MarketAbi from "../abi/PredictionMarket.json";
import FactoryAbi from "../abi/MarketFactory.json";
import OutcomeTokenAbi from "../abi/OutcomeToken.json";

const ifaces = [MarketAbi, FactoryAbi, OutcomeTokenAbi].map((abi) => new ethers.Interface(abi));

// mesaje pe inteles pt erorile custom
const MESSAGES = {
  // piata
  InvalidOutcome: "Rezultatul ales nu exista, poate fi doar DA sau NU.",
  ZeroAmount: "Suma e zero, nu e nimic de trimis sau de rascumparat.",
  TradingClosed: "Piata a expirat, nu se mai poate tranzactiona.",
  WrongState: "Actiunea nu e permisa in starea curenta a pietei.",
  SlippageExceeded: "Pretul s-a miscat prea mult. Mareste toleranta sau incearca din nou.",
  NoLiquidity: "Piata nu mai are lichiditate, nu se poate tranzactiona.",
  InsufficientShares: "Nu ai destule shares de lichiditate sau suma e prea mica.",
  TooEarly: "Inca nu se poate, mai asteapta.",
  InvalidRound: "Pretul Chainlink ales nu e valid pentru rezolvare.",
  TransferFailed: "Transferul de ETH a esuat, adresa ta nu poate primi ETH.",
  NotImplemented: "Functia nu e implementata inca.",
  ReentrancyGuardReentrantCall: "Apel repetat blocat de contract.",
  InvalidInitialization: "Contractul e deja initializat.",
  // factory
  FeedNotAllowed: "Sursa de pret nu e permisa.",
  InvalidExpiry: "Data expirarii trebuie sa fie intre 1 ora si 365 de zile de acum.",
  InvalidStrike: "Pragul trebuie sa fie mai mare ca zero.",
  InsufficientLiquidity: "Lichiditatea initiala trebuie sa fie de cel putin 0.01 ETH.",
  OwnableUnauthorizedAccount: "Doar administratorul poate face asta.",
  // tokenuri
  NotMarketOwner: "Doar piata poate crea sau arde aceste tokenuri.",
  NotFactory: "Doar factory-ul poate inregistra piete.",
  AlreadyRegistered: "Piata e deja inregistrata.",
  ERC1155InsufficientBalance: "Nu ai destule actiuni.",
  ERC1155InvalidReceiver: "Adresa ta e un contract care nu poate primi actiuni.",
  ERC1155MissingApprovalForAll: "Nu ai voie sa muti actiunile altcuiva.",
};

const NO_FUNDS = "Fonduri insuficiente pentru valoare + gaz.";

// raspunsurile din metamask vin impachetate diferit, asa ca parcurg cauzele una cate una
function* causes(err) {
  const queue = [err];
  const seen = new Set();
  while (queue.length > 0) {
    const current = queue.shift();
    if (!current || typeof current !== "object" || seen.has(current)) continue;
    seen.add(current);
    yield current;
    queue.push(current.info, current.error, current.data, current.originalError, current.cause);
  }
}

function findRevertData(err) {
  for (const { data } of causes(err)) {
    if (ethers.isHexString(data) && data.length >= 10) return data;
  }
  return null;
}

function hasCode(err, ...codes) {
  for (const { code } of causes(err)) {
    if (codes.includes(code)) return true;
  }
  return false;
}

// metamask poate ascunde mesajul nodului intr-un "Internal JSON-RPC error", fara codul din ethers
function hasMessage(err, pattern) {
  for (const { message } of causes(err)) {
    if (pattern.test(message)) return true;
  }
  return false;
}

// { name, args } pt erorile din contracte, null daca nu e una
export function parseRevert(err) {
  // ethers v6 o decodeaza singur la citiri, daca e in abi ul contractului
  if (err?.revert) return { name: err.revert.name, args: err.revert.args };

  // la estimateGas nu, deci incerc manual cu toate abi urile
  const data = findRevertData(err);
  if (!data) return null;
  for (const iface of ifaces) {
    try {
      const parsed = iface.parseError(data);
      if (parsed) return { name: parsed.name, args: parsed.args };
    } catch {
      // nu e in abi ul asta
    }
  }
  return null;
}

export const isRejected = (err) => hasCode(err, "ACTION_REJECTED", 4001);

// orice eroare -> un mesaj pt utilizator
export function decodeError(err) {
  if (isRejected(err)) return "Ai respins cererea in MetaMask.";
  // metamask foloseste -32002 si cand rpc ul nu raspunde, deci ma uit si la mesaj
  if (hasCode(err, -32002)) {
    return /pending/i.test(err.message)
      ? "Ai deja o cerere deschisa in MetaMask, verifica extensia."
      : "Reteaua nu raspunde. Verifica daca merge si incearca din nou.";
  }
  if (hasCode(err, "INSUFFICIENT_FUNDS")) return NO_FUNDS;

  const revert = parseRevert(err);
  if (revert) {
    const { name, args } = revert;
    if (name === "Panic") return `Eroare Panic (cod 0x${args[0].toString(16)}), de ex. 0x11 = overflow.`;
    if (name === "Error") return `Contractul a refuzat: ${args[0]}`;
    return MESSAGES[name] ?? `${name}(${[...args].join(", ")})`;
  }

  if (hasMessage(err, /insufficient funds/i)) return NO_FUNDS;
  if (err?.code === "TRANSACTION_REPLACED") return "Tranzactia a fost anulata sau inlocuita din MetaMask.";
  if (hasCode(err, "NETWORK_ERROR")) return "Reteaua s-a schimbat sau nu raspunde. Incearca din nou.";
  if (hasCode(err, "CALL_EXCEPTION")) return "Contractul a refuzat tranzactia, fara un motiv.";
  return err?.shortMessage ?? err?.message ?? "Eroare necunoscuta.";
}
