<p align="center">
  <img width="160" src="apps/weblibre/assets/icon/icon.png" alt="Flux Browser logo">
</p>

<h1 align="center">Flux Browser</h1>

<p align="center">
  <strong>Browser Android yang bisa diprogram oleh manusia maupun AI.</strong>
</p>

<p align="center">
  <a href="COPYING">
    <img alt="License: AGPL-3.0" src="https://img.shields.io/badge/license-AGPL--3.0-blue">
  </a>
  <img alt="Platform: Android" src="https://img.shields.io/badge/platform-Android-green">
  <img alt="Package: id.satirr.flux" src="https://img.shields.io/badge/package-id.satirr.flux-orange">
  <img alt="Status: Alpha" src="https://img.shields.io/badge/status-alpha-red">
</p>

<p align="center">
  <a href="#tentang">Tentang</a> •
  <a href="#fitur">Fitur</a> •
  <a href="#instalasi">Instalasi</a> •
  <a href="#build-dari-source">Build dari Source</a> •
  <a href="#struktur-proyek">Struktur Proyek</a> •
  <a href="#lisensi">Lisensi</a>
</p>

---

## Tentang

**Flux Browser** adalah browser Android berbasis **GeckoView** (mesin
render Mozilla, sama seperti Firefox Android) yang merupakan fork dari
[WebLibre](https://github.com/FaFre/WebLibre).

Yang membuat Flux berbeda dari browser biasa:

- **Konfigurasi deklaratif berbasis XML.** Tampilan dan perilaku
  browser (posisi address bar, tema, proteksi privasi, gesture, dan
  lainnya) hidup di file XML yang bisa dibaca dan diubah langsung —
  tanpa perlu rebuild aplikasi.
- **AI Agent bawaan.** Cukup ketik perintah bahasa sehari-hari seperti
  *"buat minimalis: address bar di bawah, sembunyikan tombol navigasi,
  tema gelap"*, dan agent akan menerjemahkannya menjadi perubahan
  konfigurasi yang **tervalidasi skema**, bisa **di-preview dan dilihat
  diff-nya** dulu, dan selalu bisa **di-rollback**.

## Fitur

- 🌐 Browser lengkap dari WebLibre: tab, bookmark, riwayat, unduhan,
  ekstensi, PWA, dan mode privat
- 🧩 Mesin konfigurasi XML dengan validasi skema (XSD), patch, diff,
  preview, hot reload, dan riwayat rollback atomik
- 🤖 **Flux Agent** (Settings → Flux Agent): panel perintah dengan
  parser intent Bahasa Indonesia & Inggris yang bekerja offline
- 🎛️ **Mapping toolbar asli**: `ui.xml` benar-benar mengubah chrome
  browser — posisi tab/address bar, tema gelap/terang, mode tab
  list/grid, visibilitas tombol back/forward/reload
- 🛡️ **Flux Shield** (Settings → Flux Shield): statistik pemblokiran
  tracker asli dari Gecko dan kontrol level proteksi pelacakan
  (Off / Standard / Strict)
- 📦 **Profil import/export (zip)**: bagikan konfigurasi antar
  pengguna tanpa kredensial; impor divalidasi ketat sebelum diterapkan
- 🔌 **AI provider-agnostic**: OpenAI-compatible, Anthropic-compatible,
  endpoint lokal/custom; API key hanya disimpan sebagai referensi
  Android Keystore, tidak pernah teks biasa
- 🔒 **Keamanan agent**: level izin Read/Modify/Sensitive dan hierarki
  instruksi anti prompt-injection — konten web tidak bisa menyuruh
  agent

> **Catatan kejujuran:** tab carousel, address bar floating, dan tema
> glass sebagai tema browser belum didukung oleh chrome WebLibre.
> Panel Flux melaporkan hal ini apa adanya, tidak dipalsukan.

## Instalasi

Belum ada rilis publik. Build alpha terbaru tersedia sebagai artifact
di GitHub Actions:

1. Buka tab **Actions** di repo ini, pilih workflow
   **Flux APK (arm64)**.
2. Pilih run terakhir yang berhasil, unduh artifact
   **`flux-apk-arm64`**.
3. Ekstrak zip-nya, lalu pasang file `.apk` di perangkat Android
   (arm64, Android 8.0+). Aktifkan "install dari sumber tidak dikenal"
   bila diminta.

APK ditandatangani dengan kunci sekali pakai khusus build (throwaway
key), jadi build ini hanya untuk pengujian, bukan distribusi.

## Build dari Source

Jalur yang terverifikasi untuk repo ini adalah GitHub Actions
(workflow di atas). Untuk build lokal, kebutuhan dan versinya
mengikuti pipeline upstream:

| Kebutuhan | Versi |
|---|---|
| JDK (Temurin) | 17 |
| Go | 1.27.4 |
| Flutter | 3.47.8 (stable) |
| Node.js | 26.13.1 |
| Android SDK | platform android-37, build-tools 36 |
| Android NDK | sesuai `weblibre.ndkVersion` di `apps/weblibre/android/gradle.properties` |

```bash
# 1. Bootstrap workspace
dart pub global activate melos 7.8.1
melos bootstrap

# 2. Aset eksternal + komponen web
melos run update-assets --no-select
melos run build-components --no-select

# 3. Runtime Go (sing-box + IPtProxy, versi terpaku di
#    native/go_mobile_runtime/pins.env — clone dulu kedua repo itu,
#    lalu arahkan env SING_BOX_SOURCE dan IPTPROXY_SOURCE ke sana)
melos run build-go-runtime --no-select

# 4. Build APK
cd apps/weblibre
flutter build apk --release --flavor githubAlpha \
  --target-platform android-arm64 --no-tree-shake-icons
```

Verifikasi mesin Flux tanpa build aplikasi:

```bash
python3 flux/scripts/validate_configs.py   # 29 config vs XSD + aturan keamanan
cd packages/flux_core && dart test         # unit test mesin Flux
```

## Struktur Proyek

```
.
├── apps/weblibre/        # Aplikasi Flutter (WebLibre + fitur Flux)
│   └── lib/features/flux/  # Integrasi Flux di aplikasi
├── packages/flux_core/   # Mesin Flux (Dart murni): parser XML,
│                         # validator, agent, registry, profil
├── flux/
│   ├── config/           # 29 file konfigurasi XML bawaan
│   ├── schema/           # Skema XSD v1
│   ├── docs/             # Dokumentasi pengguna, developer, agent
│   └── PRD.md            # Dokumen kebutuhan produk (acuan implementasi)
└── native/               # Runtime Go (gomobile) dari upstream
```

Detail teknis dan status implementasi per pasal PRD:
[`flux/README.md`](flux/README.md).

## Kredit

Flux dibangun di atas [WebLibre](https://github.com/FaFre/WebLibre)
oleh **FaFre** dan para kontributornya, memakai **GeckoView** dari
Mozilla. README asli WebLibre tersimpan di
[`README.upstream.md`](README.upstream.md). Kode upstream diubah
seperlunya saja untuk integrasi Flux agar tetap bisa mengikuti
pembaruan upstream.

## Lisensi

[AGPL-3.0](COPYING) — mengikuti lisensi upstream WebLibre.
