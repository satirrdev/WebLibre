# Flux Browser

**Browser Android yang bisa diprogram oleh manusia maupun AI.**

Flux adalah fork dari [WebLibre](https://github.com/FaFre/WebLibre)
(browser Android berbasis GeckoView dari Mozilla) yang menambahkan dua
hal besar: **konfigurasi deklaratif berbasis XML** yang bisa diubah
tanpa rebuild, dan **AI Agent** yang menerjemahkan perintah bahasa
sehari-hari menjadi perubahan konfigurasi yang tervalidasi, bisa
di-preview, dan bisa di-rollback.

- **Package:** `id.satirr.flux`
- **Platform:** Android (arm64)
- **Lisensi:** AGPL-3.0 (mengikuti upstream WebLibre)
- **Status:** alpha, dalam pengembangan aktif

## Kenapa Flux?

Browser biasa dikunci oleh menu Settings yang dibuat developer. Di
Flux, tampilan dan perilaku browser hidup di file XML yang:

- bisa dibaca dan diubah pengguna langsung,
- bisa diubah oleh AI agent lewat perintah seperti *"buat minimalis:
  address bar di bawah, sembunyikan tombol navigasi, tema gelap"*,
- selalu melewati validasi skema (XSD) dan aturan keamanan sebelum
  diterapkan,
- selalu bisa dilihat dulu (preview + diff), dan selalu bisa
  dibatalkan (rollback ke versi sebelumnya).

## Fitur yang sudah jadi

- **Mesin konfigurasi XML** (`packages/flux_core`, Dart murni):
  parser XML aman (menolak DTD/ENTITY dan elemen berbahaya seperti
  `execute`/`script`/`shell`), validasi skema, patch, diff, preview,
  hot reload, dan riwayat dengan rollback atomik.
- **Flux Agent** (Settings → Flux Agent): panel perintah dengan
  parser intent Bahasa Indonesia/Inggris yang bekerja offline.
  Setiap usul perubahan tampil sebagai kartu berisi preview, diff,
  dan tingkat risiko sebelum diterapkan.
- **Mapping toolbar asli**: konfigurasi `ui.xml` benar-benar mengubah
  chrome WebLibre (posisi tab/address bar, tema gelap/terang, mode
  daftar tab list/grid, visibilitas tombol back/forward/reload)
  melalui jalur settings resmi WebLibre sendiri.
- **Flux Shield** (Settings → Flux Shield): statistik pemblokiran
  asli dari Gecko (total + 7 hari terakhir, per kategori) dan kontrol
  level proteksi pelacakan (Off/Standard/Strict) yang menulis ke
  mesin Gecko sekaligus ke `privacy.xml`. Angka yang tidak punya
  sumber asli (iklan/malicious) tidak ditampilkan, bukan dikarang.
- **Profil import/export (zip)**: bagikan konfigurasi antar pengguna
  tanpa kredensial — `ai.xml` tidak pernah ikut. Impor bersifat
  defensif: batas jumlah/ukuran file, penolakan path traversal, dan
  semua config wajib lolos validator sebelum bisa diterapkan.
- **AI provider-agnostic**: adapter OpenAI-compatible dan
  Anthropic-compatible, endpoint lokal/custom, routing multi-model.
  API key tidak pernah disimpan sebagai teks biasa — hanya referensi
  ke Android Keystore. Browser tetap berfungsi penuh tanpa AI.
- **Keamanan agent**: 15 tools dengan level izin Read/Modify/
  Sensitive (perubahan privasi selalu Sensitive dan butuh konfirmasi),
  dan hierarki instruksi anti prompt-injection — konten web tidak
  akan pernah bisa menyuruh agent.

Yang **belum** didukung dan dilaporkan apa adanya di panel (tidak
dipalsukan): tab carousel, address bar floating, tema glass sebagai
tema browser, posisi tab terpisah dari address bar.

## Build

Cara resmi dan yang dipakai saat ini adalah GitHub Actions:

1. Push ke branch `flux` (atau jalankan manual dari tab Actions).
2. Workflow **Flux APK (arm64)** (`.github/workflows/flux-apk.yml`)
   menjalankan urutan yang sama dengan pipeline rilis upstream:
   bootstrap melos → aset eksternal → komponen → runtime Go
   (sing-box + IPtProxy, versi terpaku di
   `native/go_mobile_runtime/pins.env`) → `flutter build apk`
   flavor `githubAlpha` untuk arm64.
3. APK ditandatangani kunci sekali pakai (throwaway key) dan tersedia
   sebagai artifact workflow, siap diunduh dan dipasang.

Build lokal juga bisa (JDK 17, Go, Flutter 3.47.8, Android SDK +
NDK sesuai pin di `.github/workflows/build.yml`), tapi CI adalah
jalur yang terverifikasi untuk repo ini.

## Struktur repo

| Path | Isi |
|---|---|
| `apps/weblibre/` | Aplikasi Flutter (upstream WebLibre + fitur Flux di `lib/features/flux/`) |
| `packages/flux_core/` | Mesin Flux: parser, validator, agent, registry, profil (Dart murni, teruji unit) |
| `flux/config/` | 29 file konfigurasi XML bawaan (ui, browser, privacy, ai, gestures, downloads, tabs, tema, profil) |
| `flux/schema/` | Skema XSD v1 untuk validasi konfigurasi |
| `flux/docs/` | Dokumentasi pengguna, developer, dan agent |
| `flux/PRD.md` | Dokumen kebutuhan produk (PRD) yang menjadi acuan implementasi |

Detail teknis dan status implementasi per pasal PRD ada di
[`flux/README.md`](flux/README.md).

Verifikasi mesin:

```bash
python3 flux/scripts/validate_configs.py   # 29 config vs XSD + aturan keamanan
cd packages/flux_core && dart test         # unit test mesin Flux
```

## Kredit

Flux dibangun di atas [WebLibre](https://github.com/FaFre/WebLibre)
oleh FaFre dan kontributornya, memakai GeckoView dari Mozilla.
README asli WebLibre tersimpan di
[`README.upstream.md`](README.upstream.md). Kode upstream tidak
diubah di luar kebutuhan integrasi Flux agar tetap bisa mengikuti
pembaruan upstream. Seluruh proyek berlisensi **AGPL-3.0** — lihat
[`COPYING`](COPYING).
