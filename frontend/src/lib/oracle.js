// round urile dintr o faza chainlink sunt consecutive, iar timpul lor creste
// deci caut cu pasi dublati si apoi binar: ~20 de citiri in loc de cate una pt fiecare round

// un round inexistent da revert sau intoarce 0, in ambele cazuri null
async function readRound(feed, roundId) {
  try {
    const [, price, , updatedAt] = await feed.getRoundData(roundId);
    return updatedAt === 0n ? null : { roundId, price, updatedAt };
  } catch (err) {
    // o eroare de retea nu inseamna ca round ul lipseste
    if (err.code === "CALL_EXCEPTION") return null;
    throw err;
  }
}

// caut primul round publicat dupa expiry, singurul pe care il accepta resolve
// expiry si maxDelay sunt bigint, asa cum vin din contract
// { status: "waiting" }     inca nu exista pret dupa expiry
// { status: "ready", roundId, price, updatedAt }
// { status: "unavailable" } nu exista un round valid, piata se poate doar anula
export async function findResolutionRound(feed, expiry, maxDelay) {
  const [latestId, latestPrice, , latestAt] = await feed.latestRoundData();
  if (latestAt < expiry) return { status: "waiting" };

  // first e mereu dupa expiry, iar before e inainte sau nu exista
  let first = { roundId: latestId, price: latestPrice, updatedAt: latestAt };
  let before = null;
  for (let step = 1n; before === null; step *= 2n) {
    const roundId = first.roundId > step ? first.roundId - step : 0n;
    const round = roundId === 0n ? null : await readRound(feed, roundId);
    if (round && round.updatedAt >= expiry) first = round;
    else before = roundId;
  }
  while (first.roundId - before > 1n) {
    const middle = (first.roundId + before) / 2n;
    const round = await readRound(feed, middle);
    if (round && round.updatedAt >= expiry) first = round;
    else before = middle;
  }

  // aceleasi conditii ca in MarketResolution.resolve
  // la granita dintre faze round ul anterior nu exista
  const previous = before === 0n ? null : await readRound(feed, before);
  const isValid = previous && first.updatedAt <= expiry + maxDelay && first.price > 0n;
  return isValid ? { status: "ready", ...first } : { status: "unavailable" };
}
