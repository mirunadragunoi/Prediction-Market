#!/usr/bin/env bash
# copiez abi urile si adresele din contracts in frontend
# folosesc node in loc de jq, pt ca il are deja oricine ruleaza frontend ul
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -d contracts/out ]; then
  echo "lipseste contracts/out, ruleaza intai: cd contracts && forge build" >&2
  exit 1
fi

node - <<'JS'
const fs = require("fs");

fs.mkdirSync("frontend/src/abi", { recursive: true });
fs.mkdirSync("frontend/src/config", { recursive: true });
const write = (path, value) => fs.writeFileSync(path, JSON.stringify(value, null, 2) + "\n");
const read = (path) => JSON.parse(fs.readFileSync(path, "utf8"));

for (const name of ["MarketFactory", "PredictionMarket", "OutcomeToken", "MockPriceFeed"]) {
  write(`frontend/src/abi/${name}.json`, read(`contracts/out/${name}.sol/${name}.json`).abi);
}
for (const file of fs.readdirSync("contracts/deployments").filter((f) => f.endsWith(".json"))) {
  write(`frontend/src/config/addresses.${file}`, read(`contracts/deployments/${file}`));
}
JS
echo "abi si adrese copiate"
