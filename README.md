# AutoPay — recurring payments without a bot

**Reactive Omni Buildathon — Track B: "Set It and Forget It"**

Set up a payment plan once, fund the vault, and walk away. Every ~2 minutes
(Cron100 on Reactive Lasna) the reactive contract checks for due plans and
requests a cross-chain callback to Ethereum Sepolia, where the vault pays ETH
to the payee. No keeper, no off-chain bot, no polling. Without Reactive,
zero payments happen.

## The problem

Recurring payments (salary, rent, subscriptions, DCA) on-chain today need
either a trusted keeper bot or manual transactions every period. A keeper is
a central point of failure; manual payments get forgotten. AutoPay moves the
schedule itself on-chain: the timing lives in the reactive contract, the
money lives in the vault.

## How it works

```
Owner creates plan once                Cron100 tick (~2 min, Lasna)
  payee, amount, interval,                │
  max payments                            ▼
  (ReactiveAutoPay, Lasna)      react() finds due plans
  ▲                                 │
  │                                 ▼
  │                         requestCallback → Sepolia
  │                                 │
  │                                 ▼
  └─────────────────── AutoPayVault.executePayment()
                        pays ETH to the payee
```

1. **Create a plan** — `createPlan(payee, amount, interval, maxPayments)` on
   `ReactiveAutoPay` (Lasna). Only the owner can create plans: anyone else
   could create a plan paying themselves out of the vault.
2. **Tick** — the system contract calls `react()` on every Cron100 event.
   Due plans get their schedule advanced optimistically and a callback
   requested.
3. **Pay** — the Sepolia callback proxy calls `executePayment()` on
   `AutoPayVault`, which transfers ETH to the payee. If the vault is
   underfunded it emits `PaymentSkipped` and returns instead of reverting
   (a reverting callback is still billed in full).

## Contracts

| Contract | Chain | Role |
|---|---|---|
| `ReactiveAutoPay` | Reactive Lasna (5318007) | Owns plans, ticks on Cron100, requests callbacks |
| `AutoPayVault` | Ethereum Sepolia (11155111) | Holds ETH, pays the payee on callback |

- `src/ReactiveAutoPay.sol` — plans (create / cancel / pause / resume),
  Cron subscription, `react()`, `setCallbackRecipient`, `coverDebt`.
- `src/AutoPayVault.sol` — `executePayment()` (double-guarded:
  `onlyServiceProvider` + `onlyCallbackSender`), `withdraw`, `coverDebt`.
- Max 8 active plans. Minimum interval 60s. `maxPayments` bounds payment
  *attempts*: if the vault skips a payment, the plan moves on.

## Funding (both sides must stay funded)

Debt on either side silently stops execution, so both contracts are funded
at deploy time:

- **Reactive side (Lasna):** `ReactiveAutoPay` is deployed with lREACT
  (`RC_FUND_WEI`, default 5 lREACT). It pays for `react()` executions.
  Top up with `depositTo()` on the system contract, or call `coverDebt()`.
- **Callback side (Sepolia):** `AutoPayVault` is deployed with ETH
  (`VAULT_FUND_WEI`, default 0.01 ETH). It pays for callbacks *and* the
  payments themselves. Top up by sending ETH to it.

## Deploy

```bash
cp .env.example .env   # fill in DEPLOYER_PRIVATE_KEY (testnet only)
forge install          # reactive-lib-omni + forge-std
forge build
forge test             # 20 tests, local
forge test --fork-url https://lasna-rpc.rnk.dev/   # same suite on a Lasna fork
```

Deploy order (the vault needs the reactive address, the reactive contract
needs the vault address):

```bash
source .env
# 1. Reactive contract to Lasna (CALLBACK_RECIPIENT=0x0000... first)
forge script script/DeployReactive.s.sol --rpc-url $LASNA_RPC_URL \
  --broadcast --verify --verifier sourcify
# 2. Vault to Sepolia (CALLBACK_SENDER=<reactive address>)
forge script script/DeployVault.s.sol --rpc-url $SEPOLIA_RPC_URL \
  --broadcast --verify --verifier sourcify
# 3. Point the reactive contract at the vault
cast send <REACTIVE> "setCallbackRecipient(address)" <VAULT> \
  --rpc-url $LASNA_RPC_URL --private-key $DEPLOYER_PRIVATE_KEY
# 4. Demo plan: 0.001 ETH every 5 minutes, max 5 payments, payee = deployer
cast send <REACTIVE> "createPlan(address,uint256,uint256,uint256)" \
  $DEMO_PAYEE $DEMO_AMOUNT_WEI $DEMO_INTERVAL_SECONDS $DEMO_MAX_PAYMENTS \
  --rpc-url $LASNA_RPC_URL --private-key $DEPLOYER_PRIVATE_KEY
```

Then watch the full loop on-chain: Cron tick → `PaymentRequested` on Lasna
→ `PaymentExecuted` on Sepolia. Each leg is visible in the explorers
([Lasna](https://lasna.reactscan.net/) / [Sepolia](https://sepolia.etherscan.io)).

## Tests

`forge test` — 19 tests: plan lifecycle (create / validate / max 8 /
pause / resume / cancel), `react()` routing (Cron-only, system-only,
callback payload exactness via a mocked system contract), vault auth
(proxy-only, sender-only), underfunded skip, withdraw. One fork test
(`test/AutoPayFork.t.sol`) deploys on a Lasna fork and proves the real
system contract accepts the subscription and the callback request.

## Security notes

- `createPlan` is owner-only (the vault trusts this contract completely).
- `executePayment` requires **both** guards: the caller must be the Sepolia
  callback proxy, and the injected sender must be the authorized reactive
  contract. Either check alone would be bypassable.
- `react()` never reverts as a filter; unmatched logs fall through.
- The vault never reverts for business reasons (underfunded / failing
  payee): it skips and emits, so funds are never burned on a failed
  callback.
- The ETH transfer to the payee is the last state-changing step and there is
  no accounting state after it; a reentrant payee cannot re-enter
  `executePayment` (it requires the proxy as `msg.sender`).
- Testnet only. No mainnet deployment, no real funds.

## Judge criteria

- **Execution** — full loop runs on testnet: Cron tick → reactive tx →
  callback → payment, all visible on-chain.
- **Integration** — the reactive contract does the real work (scheduling +
  callback requests). Remove it and nothing ever pays.
- **Usefulness** — recurring payments are a real need (salary, rent,
  subscriptions) that today depends on a bot or memory.
- **Craft** — readable code, docs, deploy scripts, and a test suite that
  runs locally and on a Lasna fork.

## Links

- Docs: https://dev.reactive.network/
- Library: https://github.com/Reactive-Network/reactive-lib-omni
- DoraHacks: https://dorahacks.io/hackathon/reactive-omni-buildathon
