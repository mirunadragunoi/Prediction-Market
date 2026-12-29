import { useCallback, useRef, useState } from "react";
import { estimateTx } from "../lib/gas.js";
import { decodeError, isRejected } from "../lib/errors.js";
import { useWallet } from "./useWallet.js";

const IDLE = { status: "idle", hash: null, receipt: null, error: null };
const BUSY = ["estimating", "awaiting-signature", "pending"];

async function waitForReceipt(tx) {
  try {
    return await tx.wait();
  } catch (err) {
    // aceeasi tx, trimisa din nou din metamask cu un pret de gaz mai mare
    if (err.code === "TRANSACTION_REPLACED" && !err.cancelled && err.receipt?.status === 1) return err.receipt;
    throw err;
  }
}

// receipt ul nu spune de ce a esuat tx, deci o rulez din nou ca citire si iau eroarea de acolo
async function findReason(provider, tx, err) {
  if (!tx || err.receipt?.status !== 0) return err;
  try {
    const { from, to, data, value } = tx;
    await provider.call({ from, to, data, value, blockTag: err.receipt.blockNumber });
    return err;
  } catch (reason) {
    return reason;
  }
}

// starea unei tranzactii: idle -> estimating -> awaiting-signature -> pending -> confirmed
// sau rejected / failed, cu mesajul in error
//
// send(fn, args, { overrides, onSuccess }) estimeaza gazul si trimite:
//   tx.send(market.redeem, [], { onSuccess: refresh })
// run(sendFn, { onSuccess }) cand gazul e deja estimat, de ex. din GasInfo:
//   tx.run(() => market.buy(outcome, minOut, { value, ...txOverrides }), { onSuccess: refresh })
// contractul trebuie sa fie legat la signer: contract.connect(signer)
export function useTx() {
  const { provider, refreshBalance } = useWallet();
  const [state, setState] = useState(IDLE);
  const running = useRef(false);

  const run = useCallback(
    async (sendFn, { estimate, onSuccess } = {}) => {
      // un dublu click nu trebuie sa trimita doua tx
      if (running.current) return null;
      running.current = true;
      let tx = null;
      let receipt = null;
      try {
        let txOverrides = {};
        if (estimate) {
          setState({ ...IDLE, status: "estimating" });
          ({ txOverrides } = await estimate());
        }
        setState({ ...IDLE, status: "awaiting-signature" });
        tx = await sendFn(txOverrides);
        setState({ ...IDLE, status: "pending", hash: tx.hash });
        receipt = await waitForReceipt(tx);
        setState({ ...IDLE, status: "confirmed", hash: receipt.hash, receipt });
      } catch (err) {
        const status = isRejected(err) ? "rejected" : "failed";
        const error = decodeError(await findReason(provider, tx, err));
        setState({ ...IDLE, status, hash: tx?.hash ?? null, error });
      } finally {
        running.current = false;
      }
      // si o tx esuata consuma gaz
      if (tx) refreshBalance();
      if (receipt) onSuccess?.(receipt);
      return receipt;
    },
    [provider, refreshBalance],
  );

  const send = useCallback(
    (fn, args = [], { overrides = {}, onSuccess } = {}) =>
      run((txOverrides) => fn(...args, { ...overrides, ...txOverrides }), {
        estimate: () => estimateTx(provider, fn, args, overrides),
        onSuccess,
      }),
    [run, provider],
  );

  const reset = useCallback(() => {
    if (!running.current) setState(IDLE);
  }, []);

  return { ...state, isBusy: BUSY.includes(state.status), run, send, reset };
}
