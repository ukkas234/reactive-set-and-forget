# AutoPay Dashboard

A single static page (vanilla HTML + JS, ethers.js v6) that reads straight from the RPC —
no mocks, no backend, no build step.

## Running it

```bash
cd ~/workspace/reactive/build/frontend
python3 -m http.server 8000
# open http://localhost:8000/
```

It can also be opened directly as `file://...`, but the local static server above is
recommended (some browsers restrict `fetch` from `file://`).

## What it shows (all live from the RPC)

| Section | Source |
|---|---|
| ReactiveAutoPay address + balance + funding status | Lasna RPC `https://lasna-rpc.rnk.dev/` |
| Vault address + balance + coverage | Sepolia RPC `https://ethereum-sepolia-rpc.publicnode.com` |
| Plan list (`planCount` + `plans(i)`) | `ReactiveAutoPay` (Lasna) |
| History: `PaymentRequested` | Lasna, from deploy block 9543664 |
| History: `PaymentExecuted` / `PaymentSkipped` / `PaymentFailed` | Sepolia, from deploy block 12237455 |
| Create plan / pause / resume / cancel | User's wallet (MetaMask/Rabby) on chain Lasna 5318007, owner only |

Auto-refresh every 30 seconds. Ethers.js is loaded from the CDN
(`cdn.jsdelivr.net/npm/ethers@6.13.4`) with a local fallback to
`vendor/ethers.umd.min.js` if the CDN is unreachable.

## Without a wallet

If no wallet is detected, the dashboard shows the equivalent `cast` commands
for `createPlan` / `pausePlan` / `resumePlan` / `cancelPlan` (values follow the form).

## Verification (29 Nov 2026)

Run with a local static server + headless Chromium; the page showed from the RPC:

- Plan 1: payee `0xC816…48E17`, 0.001 ETH / 300 s, nextDue 1795964628,
  paidCount 2/5, active.
- ReactiveAutoPay: balance ~4.91 lREACT. Vault: balance ~0.008 ETH
  (dropping 0.001 ETH per successful payment).
- History: `PaymentRequested` Lasna block 9544001 (tx `0x15bb…6f94f`) and
  `PaymentExecuted` Sepolia block 12237483 (tx `0xef60…e3b67`) — the first loop;
  the second loop also showed (Lasna block 9544301 tx `0x4aec…f73cb`,
  Sepolia block 12237508 tx `0x206d…ff377`).
- Vault coverage displayed correctly: "≈ 7 active-plan cycles (0.001 ETH/cycle)".

## Notes

- Testnet only. Do not send mainnet funds to the addresses shown on the dashboard.
- `createPlan` / pause / resume / cancel can only be done by the contract owner
  (`0xC8165734A8a08E85a234b462D0a5710713A48E17`).
