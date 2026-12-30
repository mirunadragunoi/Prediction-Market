import { parseUnits } from "ethers";

// "1,5" sau "1.5" -> bigint cu atatea zecimale, null daca nu e un numar pozitiv
export function parseAmount(text, decimals = 18) {
  const clean = text.trim().replace(",", ".");
  if (!/^(\d+\.?\d*|\.\d+)$/.test(clean)) return null;
  try {
    const value = parseUnits(clean, decimals);
    return value > 0n ? value : null;
  } catch {
    // prea multe zecimale
    return null;
  }
}
