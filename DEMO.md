# Demo Flow — AutoPay (video < 3 minutes)

**Target:** Track B "Set It and Forget It", Reactive Omni Buildathon.
**Target duration:** ~2 minutes 30 seconds. **Language:** English, short narration.
**What is recorded:** dashboard (`frontend/index.html`, run locally) + explorers
(Lasna reactscan + Sepolia Etherscan) in the browser.

## Evidence that already works (use this, don't wait for a new live loop)

First full loop — Lasna Cron tick block **9544001** → `PaymentRequested`
tx [`0x15bbc48d0be68b398972ad3353d119dad7e76be26c495f968f5e59d86576f94f`](https://lasna.reactscan.net/tx/0x15bbc48d0be68b398972ad3353d119dad7e76be26c495f968f5e59d86576f94f)
→ Sepolia callback block **12237483** → `PaymentExecuted`
tx [`0xef607f3f5cb10ecf1f17bdc43d273febb3d340548f2dc26d951e9dd4246e3b67`](https://sepolia.etherscan.io/tx/0xef607f3f5cb10ecf1f17bdc43d273febb3d340548f2dc26d951e9dd4246e3b67)
— the vault paid **0.001 ETH** to the payee + relayer fee 3,026,808 wei.
Plan 1 afterwards: paidCount 1, nextDue 1795964628, active.

The second loop also already happened during dashboard testing (29 Nov ~15:04 WIB):
Lasna Cron tick block **9544301** → `PaymentRequested`
tx [`0x4aecccf86af43c0314ca272179b8fb3fa8d0e28236d92d0bfa2fe6b24a4f73cb`](https://lasna.reactscan.net/tx/0x4aecccf86af43c0314ca272179b8fb3fa8d0e28236d92d0bfa2fe6b24a4f73cb)
→ Sepolia callback block **12237508** → `PaymentExecuted`
tx [`0x206d29713947b38d26fad1b9c25ff87e6aa5a529443d09aa47f480a0492ff377`](https://sepolia.etherscan.io/tx/0x206d29713947b38d26fad1b9c25ff87e6aa5a529443d09aa47f480a0492ff377)
— another 0.001 ETH to the payee. Plan 1: paidCount 2/5.

## Shot by shot

| # | Duration | Visual | Narration (concise) |
|---|---|---|---|
| 1 | 0:00–0:15 | Dashboard, title "AutoPay — Set It and Forget It". Highlight the two contract cards + balances. | "Recurring on-chain payments today need a keeper bot — or manual payment. AutoPay removes both." |
| 2 | 0:15–0:35 | "How it works" section (3 steps). | "Create a plan once. The Reactive Cron ticks every two minutes. The vault on Sepolia pays. No bot, no polling." |
| 3 | 0:35–0:55 | Plan table: Plan 1 — 0.001 ETH / 300 seconds, paidCount 1/5, active. | "This is the demo plan: 0.001 ETH every 5 minutes, max 5 times. Already paid once — automatically." |
| 4 | 0:55–1:20 | "Create new plan" form: fill payee, amount, interval, max → connect wallet (Lasna) → send `createPlan`. Show the confirmed tx in reactscan. | "A new plan is created once from the wallet — owner only. After this there is nothing left to do." |
| 5 | 1:20–1:50 | Wait for a tick: "next due" countdown in the plan table decreases → refresh → new `PaymentRequested` appears in history. | "Now we wait. The Cron ticks every two minutes — no server running behind the scenes." |
| 6 | 1:50–2:20 | History: new `PaymentExecuted` on Sepolia. Open the tx in Etherscan — show the 0.001 ETH transfer to the payee. Back to the dashboard: paidCount increased. | "The callback reaches Sepolia, the vault pays. Here is the proof on Etherscan — and the counter on the dashboard goes up too." |
| 7 | 2:20–2:30 | Back to the funding cards: vault balance down 0.001 ETH, lREACT balance down slightly. Closing + repo. | "Set it — and forget it." |

## If a live tick doesn't arrive during recording (fallback)

Shots 5–6 can be replaced with a screen recording of the **first proven loop**
(the txs above): open both explorer txs, show `PaymentRequested` on Lasna then
`PaymentExecuted` on Sepolia with sequential timestamps. Don't claim it's live if
showing old footage — add the text "first loop recording, 29 Nov 2026".

## Checklist before recording

- [ ] Dashboard running at `http://localhost:8000/` and plan + history data showing (not mock).
- [ ] Owner wallet connected on the Lasna chain (5318007), enough lREACT balance for `createPlan` gas.
- [ ] Vault holds enough ETH for ≥1 payment of the new plan (check the "Coverage" card on the dashboard).
- [ ] New plan uses a short interval (e.g. 120–300 s) so a tick is captured within the video duration.
- [ ] Prepare Lasna + Sepolia explorer tabs; turn off notifications; enlarge browser font (Ctrl +).
- [ ] Record 1080p, clean narration audio; English subtitles burned in from the start.

## Still missing for submission

- This demo video itself (not yet recorded).
- DoraHacks submission (public repo + contract addresses + full-loop tx hashes + video) —
  **not part of this task, do not submit from here.**
- Submission deadline: **6 Dec 2026 03:00 WIB**.
