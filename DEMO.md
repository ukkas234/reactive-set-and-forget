# Alur Demo — AutoPay (video < 3 menit)

**Target:** Track B "Set It and Forget It", Reactive Omni Buildathon.
**Durasi target:** ±2 menit 30 detik. **Bahasa:** Indonesia, narasi singkat.
**Yang direkam:** dashboard (`frontend/index.html`, dijalankan lokal) + explorer
(Lasna reactscan + Sepolia Etherscan) di browser.

## Bukti yang sudah jalan (pakai ini, jangan tunggu live baru)

Loop penuh pertama — Cron tick Lasna blok **9544001** → `PaymentRequested`
tx [`0x15bbc48d0be68b398972ad3353d119dad7e76be26c495f968f5e59d86576f94f`](https://lasna.reactscan.net/tx/0x15bbc48d0be68b398972ad3353d119dad7e76be26c495f968f5e59d86576f94f)
→ callback Sepolia blok **12237483** → `PaymentExecuted`
tx [`0xef607f3f5cb10ecf1f17bdc43d273febb3d340548f2dc26d951e9dd4246e3b67`](https://sepolia.etherscan.io/tx/0xef607f3f5cb10ecf1f17bdc43d273febb3d340548f2dc26d951e9dd4246e3b67)
— vault membayar **0,001 ETH** ke payee + fee relayer 3.026.808 wei.
Plan 1 sesudahnya: paidCount 1, nextDue 1795964628, aktif.

Loop kedua juga sudah terjadi saat pengujian dashboard (29 Nov ~15:04 WIB):
Cron tick Lasna blok **9544301** → `PaymentRequested`
tx [`0x4aecccf86af43c0314ca272179b8fb3fa8d0e28236d92d0bfa2fe6b24a4f73cb`](https://lasna.reactscan.net/tx/0x4aecccf86af43c0314ca272179b8fb3fa8d0e28236d92d0bfa2fe6b24a4f73cb)
→ callback Sepolia blok **12237508** → `PaymentExecuted`
tx [`0x206d29713947b38d26fad1b9c25ff87e6aa5a529443d09aa47f480a0492ff377`](https://sepolia.etherscan.io/tx/0x206d29713947b38d26fad1b9c25ff87e6aa5a529443d09aa47f480a0492ff377)
— 0,001 ETH lagi ke payee. Plan 1: paidCount 2/5.

## Shot demi shot

| # | Durasi | Visual | Narasi (ringkas) |
|---|---|---|---|
| 1 | 0:00–0:15 | Dashboard, judul "AutoPay — Set It and Forget It". Sorot dua kartu kontrak + saldo. | "Pembayaran berulang on-chain hari ini butuh bot keeper — atau dibayar manual. AutoPay menghilangkan keduanya." |
| 2 | 0:15–0:35 | Seksi "Cara kerja" (3 langkah). | "Buat plan sekali. Cron Reactive men-tick tiap dua menit. Vault di Sepolia membayar. Tanpa bot, tanpa polling." |
| 3 | 0:35–0:55 | Tabel plan: Plan 1 — 0,001 ETH / 300 detik, paidCount 1/5, aktif. | "Ini plan demo-nya: 0,001 ETH tiap 5 menit, maksimal 5 kali. Sudah terbayar sekali — otomatis." |
| 4 | 0:55–1:20 | Form "Buat plan baru": isi payee, amount, interval, max → hubungkan wallet (Lasna) → kirim `createPlan`. Tunjukkan tx terkonfirmasi di reactscan. | "Plan baru dibuat sekali dari wallet — owner saja. Setelah ini tidak ada lagi yang perlu dilakukan." |
| 5 | 1:20–1:50 | Tunggu tick: countdown "next due" di tabel plan berkurang → refresh → `PaymentRequested` baru muncul di riwayat. | "Sekarang kita tunggu. Cron tick tiap dua menit — tidak ada server yang jalan di belakang layar." |
| 6 | 1:50–2:20 | Riwayat: `PaymentExecuted` baru di Sepolia. Buka tx di Etherscan — tunjukkan transfer 0,001 ETH ke payee. Kembali ke dashboard: paidCount bertambah. | "Callback sampai di Sepolia, vault membayar. Ini buktinya di Etherscan — dan counter di dashboard ikut naik." |
| 7 | 2:20–2:30 | Kembali ke kartu pendanaan: saldo vault berkurang 0,001 ETH, saldo lREACT berkurang sedikit. Penutup + repo. | "Set it — and forget it." |

## Kalau tick live tidak datang saat rekaman (cadangan)

Shot 5–6 bisa diganti rekaman layar dari **loop pertama yang sudah terbukti**
(tx di atas): buka kedua tx explorer, tunjukkan `PaymentRequested` di Lasna lalu
`PaymentExecuted` di Sepolia dengan timestamp berurutan. Jangan klaim live kalau
yang ditampilkan rekaman lama — beri teks "rekaman loop pertama, 29 Nov 2026".

## Checklist sebelum rekam

- [ ] Dashboard jalan di `http://localhost:8000/` dan data plan + riwayat tampil (bukan mock).
- [ ] Wallet owner terhubung di chain Lasna (5318007), saldo lREACT cukup untuk gas `createPlan`.
- [ ] Vault punya ETH cukup untuk ≥1 pembayaran plan baru (cek kartu "Cakupan" di dashboard).
- [ ] Plan baru pakai interval pendek (mis. 120–300 dtk) supaya tick tertangkap dalam durasi video.
- [ ] Siapkan tab explorer Lasna + Sepolia; matikan notifikasi; perbesar font browser (Ctrl +).
- [ ] Rekam 1080p, audio narasi bersih; subtitle Indonesia dibakar sejak awal.

## Yang masih kurang untuk submit

- Video demo ini sendiri (belum direkam).
- Submit DoraHacks (repo publik + alamat kontrak + tx hash full loop + video) —
  **bukan bagian tugas ini, jangan submit dari sini.**
- Deadline submit: **6 Des 2026 03:00 WIB**.
