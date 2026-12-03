# Laporan Kepatuhan Toko — 1.0.0-rc.1

GDD Section 186.11, 187, 188. Diperiksa 14 November 2026. Bagian yang hanya bisa dijawab di Play Console atau dasbor itch.io ditandai **tugas pemilik**.

## Pemeriksaan persyaratan (Section 186.11)

| Item | Hasil | Sumber |
|---|---|---|
| Tanggal pemeriksaan | 14 November 2026 | — |
| Target API Google Play | Android 16 / API 36 untuk app baru dan setiap update, berlaku sejak 31 Agustus 2026. Preset memakai `target_sdk=36`. Belum ada tanggal resmi untuk API 37. Periksa ulang di Play Console saat submission. | developer.android.com/google/play/requirements/target-sdk; support.google.com/googleplay/android-developer/answer/11926878 |
| Aset pratinjau Google Play | Ikon 512×512 PNG, feature graphic 1024×500 tanpa alpha, minimal 2 screenshot; project menyediakan 5 screenshot portrait 1080×1920 (Section 186.5) | GDD 186.5 |
| Data Safety | wajib diisi untuk setiap app; jawaban yang dimaksud di bawah | GDD 187.4 |
| Rating konten | kuesioner IARC di Play Console, jawaban berdasarkan isi nyata (di bawah) | GDD 188 |
| Batas HTML5 itch.io | total ekstrak ≤ 500 MB, file tunggal ≤ 200 MB, jumlah file ≤ 1.000 (sumber komunitas tidak seragam soal jumlah file; paket kita hanya 9 file) | GDD 186.9; forum itch.io |
| Versi Godot | 4.7.2 stable | `godot --version` |
| Versi template export | 4.7.2.stable (Web dan Android tersedia) | `%APPDATA%/Godot/export_templates/4.7.2.stable` |

## Paket Web / itch.io

| | Nilai | Batas |
|---|---|---|
| File di ZIP | 9 | ≤ 1.000 |
| Ukuran ZIP | 11,2 MB | — |
| Ukuran setelah ekstrak | 43,6 MB | ≤ 500 MB (anggaran internal Section 190.12 jauh lebih ketat) |
| File terbesar | `index.wasm` 39,5 MB | ≤ 200 MB |
| `index.html` di root ZIP | ya | wajib |
| Nama file | ASCII, huruf kecil, relatif | UTF-8, case-correct |
| Thread | tidak (single-threaded) | menghindari kebutuhan COOP/COEP |

Smoke test Chromium (Chrome headless, WebGL 2 lewat SwiftShader): halaman memuat, Main Menu tampil, NEW GAME membuka prolog, tidak ada exception di console. Firefox dan Safari belum diuji (**tugas pemilik**, Section 195.11).

## Identitas dan listing (Section 186)

| | |
|---|---|
| Judul | Catch and Brawl |
| Application ID | `com.catchandbrawl.game` |
| Label launcher | Catch and Brawl (Section 186.4). Launcher ponsel bisa memotong label panjang; cek di perangkat. |
| Versi | 1.0.0-rc.1, versionCode 9901 |
| Orientasi Android | portrait |
| Arsitektur | arm64-v8a, armeabi-v7a |
| Permission | `INTERNET` (khusus Google AdMob; `com.google.android.gms.permission.AD_ID` digabung otomatis oleh SDK GMA saat Gradle build). Semua permission lain (kamera, mikrofon, lokasi, kontak, getar) tetap mati. |

Teks listing Google Play dan itch.io harus konsisten dengan build ini: semua fitur yang disebut sudah ada, termasuk Free Fishing setelah cerita, tanpa IAP/pembelian dalam aplikasi, serta iklan Rewarded opsional & Interstitial terbatas di versi mobile (Google AdMob).

Data publisher (`publisher_display_name`, `publisher_support_email`, `privacy_policy_https_url`) **belum diisi** — tidak boleh dikarang (Section 186.10). Isi `release/publisher_metadata.json` dari contoh `release/publisher_metadata.example.json`. `tools/release/release_tool.gd --validate` sengaja gagal sampai ini dan email di kebijakan privasi diisi.

## Privasi, Iklan (Google AdMob), dan Data Safety (Section 187)

Diverifikasi terhadap kode:

- Kode gameplay & runtime sendiri (`scripts/`, `autoload/`, `scenes/`) tidak memakai kelas jaringan (`HTTPRequest`, `HTTPClient`, socket, WebSocket, WebRTC, `JavaScriptBridge`, `OS.shell_open`) dan tidak memuat URL — dikunci oleh `release.test_runtime_code_has_no_network_access`.
- Iklan mobile menggunakan **Poing Studios Godot AdMob Plugin v5.1.0** + **Google Mobile Ads SDK** + **Google UMP (User Messaging Platform)** hanya pada Android/iOS. Versi Web/Desktop dan perangkat offline tidak melakukan permintaan iklan dan game tetap 100% bisa dimainkan offline.
- Rating konten iklan diset maksimal `PG` (`RequestConfiguration.MAX_AD_CONTENT_RATING_PG`). Build debug selalu memakai Google Test Ad Unit IDs (`ca-app-pub-3940256099942544/...`).
- Preset Android hanya mengaktifkan `permissions/internet=true` (dan `gradle_build/use_gradle_build=true`) — dikunci oleh `release.test_export_presets_follow_the_release_contract`.
- Save, setting, statistik, Fish Book, dan cerita disimpan lokal (`user://`); di Web lewat storage browser. Settings di Web menampilkan peringatan bahwa menghapus data situs menghapus save.
- Layar **Settings → PRIVACY AND LICENSES**: ringkasan lima baris (jujur menyatakan iklan Google AdMob opsional & terbatas + 100% bisa offline), kebijakan lengkap, tombol **AD PRIVACY OPTIONS** (tampil otomatis bila UMP mewajibkannya di wilayah EEA/UK/CH), serta lisensi engine, font, dan Poing AdMob.

Jawaban Google Play Console yang perlu disiapkan (**tugas pemilik**):
- **Ads declaration**: **Yes, my app contains ads** (Google AdMob).
- **Advertising ID declaration**: **Yes** (Advertising or marketing — Google Mobile Ads SDK).
- **Data Safety**:
  - Data dikumpulkan/dibagikan oleh SDK pihak ketiga (Google Mobile Ads SDK): **Device or other IDs** (Advertising ID), **Approximate location** (berbasis IP), **App activity** (interaksi iklan), dan **App info and performance** (diagnostik/crash SDK) — untuk tujuan *Advertising or marketing*, *Analytics (SDK)*, dan *Fraud prevention*.
  - Semua data yang dikirim SDK dienkripsi saat transit (HTTPS).
  - Pengembang sendiri tidak mengumpulkan data, tidak ada akun, dan tidak ada server pengembang.
  - Pasang file `app-ads.txt` di domain developer/website yang terdaftar di Google Play Listing.

Tersisa sebelum rilis publik: email dukungan di `PRIVACY_POLICY.md`, `release/privacy_policy.html`, dan teks dalam game `privacy.policy.contact.body`; URL HTTPS publik untuk kebijakan privasi; serta mengisi **AdMob App ID** & **Ad Unit IDs** produksi (lihat `README_BUILD.md`).

## Rating konten (Section 188)

Jawaban kuesioner berdasarkan isi build ini:

| Kategori | Jawaban |
|---|---|
| Kekerasan | Ya, ringan dan kartun: ikan bertinju dengan Darto, panco, silat, pose KO berlebihan. Tanpa darah, luka realistis, senjata, atau kekerasan antar manusia. |
| Judi | Referensi naratif ke kecanduan judi online Darto di masa lalu dan akibatnya. Tidak ada taruhan, kasino, slot, mata uang taruhan, loot box, atau uang sungguhan. Wheel of Fate hanya memilih minigame tanpa biaya dan tanpa hadiah ekonomi. |
| Bahasa | Ejekan ringan, tanpa kata kasar. |
| Seksual | Tidak ada. Nisa anak-anak dan tidak pernah disensualisasi. |
| Obat/alkohol/rokok | Tidak ada. Herbal Tonic dan Black Coffee adalah item biasa. |
| Horor | Tidak ada. |
| Interaksi pengguna | Tidak ada chat, UGC, profil, atau multiplayer. |
| Pembelian & Iklan | Tidak ada IAP atau mata uang berbayar. Mengandung iklan (Google AdMob: Rewarded Video opsional & Interstitial terbatas). |
| Lokasi / data sensitif | Tidak ada izin lokasi perangkat; Google AdMob dapat memperkirakan lokasi kasar dari IP sesuai kebijakan privasi. |

Target audiens 13+ (Section 188.4). Rating akhir ditentukan IARC dan bisa berbeda per wilayah.

## Lisensi (Section 187.8)

Tidak ada aset visual, musik, atau audio pihak ketiga. Pustaka pihak ketiga terbatas pada Godot Engine (MIT), dua font berlisensi terbuka (Fredoka SIL OFL 1.1 dan Chewy Apache 2.0), serta Poing Studios Godot AdMob Plugin (MIT) + Google Mobile Ads SDK. `LICENSES.md` dan layar LICENSES di dalam game memuat semua atribusi dan teks lisensi lengkap.
