# Teks & Dialog Setelah End Game (Mode Mancing Bebas)

File ini berisi seluruh dialog karakter dan teks Bahasa Indonesia yang muncul setelah tamat (**Mode Mancing Bebas**). Silakan edit langsung kalimatnya jika ingin menyesuaikan gaya bahasa; placeholder di dalam kurung kurawal seperti `{reward}`, `{count}`, `{fish}`, `{spot}`, `{duel}`, `{dream}`, `{need}`, `{bonus}` tetap dipertahankan.

---

## 1. Kartu Pembuka Mode Mancing Bebas (Setelah Kredit)

- **JUDUL (`story.story_postgame_unlock.01`):** MODE MANCING BEBAS TERBUKA
- **ISI 1 (`story.story_postgame_unlock.02`):** Utangnya sudah lunas. / Tapi sayangnya ikan-ikan itu masih di sini.
- **ISI 2 (`story.story_postgame_unlock.03`):** BUKU UTANG sekarang jadi TABUNGAN KELUARGA.
- **ISI 3 (`story.story_postgame_unlock.04`):** Teruslah memancing, lengkapi Buku Ikan, upgrade peralatan, kejar rekor, atau cukup duduk di tepi danau sebentar.
- **TOMBOL (`story.story_postgame_unlock.05`):** KEMBALI KE DANAU

---

## 2. Dialog Perayaan Target Impian "Tabungan Keluarga"

### Impian 1 — Rp 250.000: Benerin atap dapur yang bocor (`postgame.dream.dream_roof.title`)
- **RINI (`postgame.dream.roof.line1`):** Tadi malam hujan deras, Mas... tapi dapur kita nggak bocor setetes pun!
- **DARTO (`postgame.dream.roof.line2`):** Syukurlah. Air yang pingin aku lihat cukup di danau saja.

---

### Impian 2 — Rp 500.000: Layangan baru & perlengkapan sekolah Nisa (`postgame.dream.dream_nisa.title`)
- **NISA (`postgame.dream.nisa.line1`):** Yah! Lihat! Layangan Nisa terbang paling tinggi se-sekolah!
- **DARTO (`postgame.dream.nisa.line2`):** Pegang benangnya erat-erat, ya. Jangan sampai putus kayak senar pancing Ayah.

---

### Impian 3 — Rp 1.000.000: Servis besar motor tua Darto (`postgame.dream.dream_bike.title`)
- **DARTO (`postgame.dream.bike.line1`):** Piston baru, ban baru, oli baru. Ikan Hampala nggak bisa ngejek knalpot saya lagi.
- **RINI (`postgame.dream.bike.line2`):** Lho... kok pas distarter nggak batuk-batuk lagi?!

---

### Impian 4 — Rp 2.000.000: Bantu renovasi Warung Bu Yati (`postgame.dream.dream_warung.title`)
- **BU YATI (`postgame.dream.warung.line1`):** Cat baru, atap rapi, timbangan mengilap! Tetap jujur seperti biasa, Darto.
- **DARTO (`postgame.dream.warung.line2`):** Ibu yang bantu kami waktu lagi susah. Sudah seharusnya kami balas budi.

---

### Impian 5 — Rp 3.500.000: Liburan sekeluarga ke pantai (`postgame.dream.dream_vacation.title`)
- **RINI (`postgame.dream.vacation.line1`):** Akhir pekan beneran di pantai, Mas. Tanpa penagih, tanpa terburu-buru. Cuma kita bertiga.
- **NISA (`postgame.dream.vacation.line2`):** Boleh nggak Nisa bikin istana pasir yang lebih gede dari Don Arwana, Yah?!
- **DARTO (`postgame.dream.vacation.line3`):** Segede apa pun boleh, Nak. Hari ini... jorannya Ayah tinggal di rumah dulu.

---

## 3. Dialog Juara Tantangan 5 Legenda (Di Warung Bu Yati)

- **BU YATI (`postgame.gauntlet.bu_yati_line`):** Lima ikan Legenda sekaligus?! Sekampung langsung heboh! Ini hadiah juara {reward} buat kamu, Darto!
- **DARTO (`postgame.gauntlet.darto_line`):** Tangan saya rasanya udah lembek kayak mie rebus, Bu... tapi bilang ke mereka, saya siap ronde berikutnya.

---

## 4. Dialog Penagih CepatCash Setelah Utang Lunas

### Di Danau / Sungai / Waduk / Muara
- **PENAGIH CEPATCASH (`fishing.event.collector.free.them`):** Pak Darto! Mau pinjam lagi? Bunga super rendah!
- **DARTO (`fishing.event.collector.free.darto`):** Gak. Enggak lagi. Gak bakalan lagi.
- **PENAGIH CEPATCASH (`fishing.event.collector.free.them2`):** Minggu depan kami mampir lagi ya!

---

### Di Dermaga Mawar
- **PENAGIH CEPATCASH (`fishing.event.pier_collector.free.them`):** Pak Darto! Utang lunas ya? Mau kredit kapal pesiar lewat CepatCash?
- **DARTO (`fishing.event.pier_collector.free.darto`):** Beli umpan aja mikir dua kali, apalagi kapal pesiar.
- **PENAGIH CEPATCASH (`fishing.event.pier_collector.free.them2`):** Dipikir-pikir dulu pak! Tiap Selasa kami patroli dermaga!

---

## 5. Teks UI & Notifikasi Mode Mancing Bebas

### Tabungan Keluarga
- `market.savings.title`: TABUNGAN KELUARGA
- `market.savings.total`: Tersimpan
- `market.savings.deposit`: TABUNG {amount}
- `market.savings.deposit_all`: TABUNG SEMUA
- `market.savings.terms`: Tabung demi impian keluarga. Setiap target membuka momen hangat bersama Rini, Nisa, dan Bu Yati.
- `postgame.dream.list_title`: TARGET IMPIAN KELUARGA
- `postgame.dream.next_goal`: Impian berikutnya: {dream} (kurang {need})
- `postgame.dream.all_done`: Semua Impian Keluarga sudah terwujud!
- `postgame.dream.done_tag`: TERWUJUD

### Pesanan Mobil Boks Putih
- `postgame.order.heading`: PESANAN MOBIL BOKS PUTIH
- `postgame.order.subtitle`: Pesanan rutin restoran. Menangkan duel untuk selesaikan kontrak dan klaim bonus tunai!
- `postgame.order.desc.catch_fish`: Tangkap {count}x {fish} ({spot})
- `postgame.order.desc.big_catch`: Dapat {count} Ikan Besar di {spot}
- `postgame.order.desc.duel_wins`: Menang {count}x duel {duel}
- `postgame.order.desc.spot_catches`: Tangkap {count} ikan di {spot}
- `postgame.order.claim`: KLAIM +{reward}
- `postgame.order.reroll_ad`: GANTI PESANAN (IKLAN)
- `postgame.order.completed_toast`: Pesanan beres! {order} - klaim {reward} di Warung!
- `postgame.order.claimed_hint`: Pesanan terkirim! +{reward} diterima.
- `postgame.order.rerolled_hint`: Pesanan diganti dengan kontrak baru!

### Tantangan 5 Legenda
- `postgame.gauntlet.card_title`: TANTANGAN 5 LEGENDA
- `postgame.gauntlet.card_desc`: Hadapi 5 Ikan Legenda beruntun di duel andalan masing-masing! Hadiah: {reward}.
- `postgame.gauntlet.clears`: Gelar Juara diraih: {count}x
- `postgame.gauntlet.start`: MULAI TANTANGAN 5 LEGENDA
- `postgame.gauntlet.stage_win`: TANTANGAN {stage}/{total} - {fish} TUMBANG!
- `postgame.gauntlet.stage_loss`: TANTANGAN TERHENTI DI BABAK {stage}/{total}
- `postgame.gauntlet.next`: LEGENDA BERIKUTNYA ({next}/{total})
- `postgame.gauntlet.champion.title`: JUARA 5 LEGENDA!
- `postgame.gauntlet.champion.detail`: SEMUA 5 LEGENDA TUMBANG - HADIAH {reward} MENUNGGU DI WARUNG!
- `postgame.gauntlet.claim_prize`: AMBIL HADIAH DI WARUNG
- `postgame.gauntlet.claimed_hint`: Hadiah Juara 5 Legenda! +{reward} masuk!

### Buku Ikan, Bonus Jual & Hasil Duel
- `market.book.summary`: Ikan {discovered}/{total}  •  Legenda {legends}/{total_legends}  •  Mahkota {crowns}
- `market.book.mastery_note`: Spot Master: {mastered}/{total_spots} (Ikan dari spot Master laku +15%)
- `market.book.spot_master`: MASTER +15%
- `market.book.crown`: MAHKOTA
- `market.sell.mastery_bonus`: Spot Master +{bonus}
- `market.sell.streak_bonus`: Rentetan x{count} (+{bonus})
- `market.receipt.postgame_bonus`: Bonus Mastery & Rentetan
- `result.detail.streak`: RENTETAN MENANG x{count}!
- `result.detail.order_done`: PESANAN MOBIL BOKS SIAP DIKLAIM DI WARUNG!

### Rekor & 15 Lencana / Gelar
- `records.badges_title`: LENCANA & GELAR ({unlocked}/{total})
- `records.stats_title`: STATISTIK SEUMUR HIDUP
- `records.badge_unlocked`: TERBUKA
- `records.best_duel_streak`: Rentetan menang terbaik
- `records.orders_completed`: Pesanan Mobil Boks selesai
- `records.legend_gauntlet_clears`: Juara Tantangan 5 Legenda

| Lencana | Nama | Deskripsi |
| --- | --- | --- |
| `first_catch` | Tangkapan Pertama | Daratkan ikan pertamamu. |
| `debt_free` | Bebas CepatCash | Lunasi utang Rp 2.000.000 dan buka Mode Mancing Bebas. |
| `five_spots` | Jelajah 5 Perairan | Kunjungi semua 5 lokasi mancing dari Danau sampai Dermaga. |
| `fish_book_half` | Kolektor Setengah Jalan | Catat 13 spesies ikan di Buku Ikan. |
| `fish_book_all` | Empu Buku Ikan | Lengkapi seluruh 26 spesies ikan di semua lokasi. |
| `crown_hunter` | Pemburu Mahkota | Raih 5 Mahkota Emas dari tangkapan Ikan Besar. |
| `all_legends` | Penakluk 5 Legenda | Kalahkan kelima Ikan Legenda minimal sekali. |
| `gauntlet` | Juara Tantangan Legenda | Tuntaskan Tantangan 5 Legenda secara beruntun. |
| `koplo_king` | Raja Joget Koplo | Menangkan 5 duel Adu Joget. |
| `silat_master` | Pendekar Kali Kenanga | Menangkan 5 duel Silat. |
| `streak_5` | Tak Terhentikan | Capai rentetan 5 kemenangan duel beruntun. |
| `orders_5` | Pemasok Andalan | Selesaikan 5 Pesanan Mobil Boks Putih. |
| `sandal_collector` | Pejuang Kebersihan | Angkut 10 sampah dari perairan. |
| `dream_family` | Keluarga Bahagia | Wujudkan seluruh 5 Target Impian Keluarga di Tabungan. |
| `millionaire` | Juragan Ikan | Raih total pendapatan Rp 5.000.000 sepanjang masa. |
