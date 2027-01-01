// urc json ul pe ipfs prin pinata si intorc cid ul
export async function uploadJson(obj) {
  const res = await fetch("https://api.pinata.cloud/pinning/pinJSONToIPFS", {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      // orice variabila VITE_ ajunge in browser, deci cheia e doar pt demo
      Authorization: `Bearer ${import.meta.env.VITE_PINATA_JWT}`,
    },
    // cid v1 are mereu 59 de caractere, pe lungimea asta estimez gazul in CreateMarketForm
    body: JSON.stringify({ pinataContent: obj, pinataOptions: { cidVersion: 1 } }),
  }).catch(() => null);
  if (!res?.ok) throw new Error("Upload-ul pe IPFS a esuat. Incearca din nou sau creeaza piata fara descriere.");
  const data = await res.json();
  return data.IpfsHash;
}

// un cid are mereu acelasi continut, deci pot tine raspunsul in memorie
const cache = new Map();

// intorc null daca nu merge, ca o piata fara metadata sa nu strice toata lista
export async function fetchMetadata(cid) {
  if (!cid) return null;
  if (cache.has(cid)) return cache.get(cid);
  try {
    const res = await fetch(`https://gateway.pinata.cloud/ipfs/${cid}`);
    if (!res.ok) return null;
    const data = await res.json();
    cache.set(cid, data);
    return data;
  } catch {
    return null;
  }
}
