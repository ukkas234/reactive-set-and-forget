# AutoPay Dashboard

Satu halaman statis (HTML + JS vanilla, ethers.js v6) yang membaca langsung dari RPC —
tidak ada mock, tidak ada backend, tidak ada build step.

## Menjalankan

```bash
cd ~/workspace/reactive/build/frontend
python3 -m http.server 8000
# buka http://localhost:8000/
```

Bisa juga dibuka langsung sebagai `file://...`, tapi server statis lokal di atas yang
direkomendasikan (beberapa browser membatasi `fetch` dari `file://`).

## Yang ditampilkan (semua live dari RPC)

| Seksi | Sumber |
|---|---|
| Alamat + saldo + status pendanaan ReactiveAutoPay | Lasna RPC `https://lasna-rpc.rnk.dev/` |
| Alamat + saldo + cakupan vault | Sepolia RPC `https://ethereum-sepolia-rpc.publicnode.com` |
| Daftar plan (`planCount` + `plans(i)`) | `ReactiveAutoPay` (Lasna) |
| Riwayat: `PaymentRequested` | Lasna, dari blok deploy 9543664 |
| Riwayat: `PaymentExecuted` / `PaymentSkipped` / `PaymentFailed` | Sepolia, dari blok deploy 12237455 |
| Buat plan / pause / resume / cancel | Wallet pengguna (MetaMask/Rabby) di chain Lasna 5318007, owner only |

Auto-refresh tiap 30 detik. Ethers.js dimuat dari CDN
(`cdn.jsdelivr.net/npm/ethers@6.13.4`) dengan fallback lokal ke
`vendor/ethers.umd.min.js` kalau CDN tidak terjangkau.

## Tanpa wallet

Kalau tidak ada wallet terdeteksi, dashboard menampilkan perintah `cast` yang setara
untuk `createPlan` / `pausePlan` / `resumePlan` / `cancelPlan` (nilai mengikuti form).

## Verifikasi (29 Nov 2026)

Dijalankan dengan server statis lokal + Chromium headless; halaman menampilkan dari RPC:

- Plan 1: payee `0xC816…48E17`, 0,001 ETH / 300 dtk, nextDue 1795964628,
  paidCount 2/5, aktif.
- ReactiveAutoPay: saldo ~4,91 lREACT. Vault: saldo ~0,008 ETH
  (berkurang 0,001 ETH per pembayaran yang berhasil).
- Riwayat: `PaymentRequested` blok Lasna 9544001 (tx `0x15bb…6f94f`) dan
  `PaymentExecuted` blok Sepolia 12237483 (tx `0xef60…e3b67`) — loop pertama;
  loop kedua juga tampil (Lasna blok 9544301 tx `0x4aec…f73cb`,
  Sepolia blok 12237508 tx `0x206d…ff377`).
- Cakupan vault tampil benar: "≈ 7 putaran plan aktif (0.001 ETH/putaran)".

## Catatan

- Testnet only. Jangan kirim dana mainnet ke alamat yang tampil di dashboard.
- `createPlan` / pause / resume / cancel hanya bisa dilakukan owner kontrak
  (`0xC8165734A8a08E85a234b462D0a5710713A48E17`).
