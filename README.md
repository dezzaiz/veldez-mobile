# Veldez Mobile

Aplikasi AI Agent resmi untuk ponsel yang terhubung secara eksklusif ke **Veldez API (`https://veldez.eu.cc`)**.

Cukup masukkan API key Veldez (`vd_...`) milikmu. Daftar model beserta status maintenance disinkronkan otomatis dari `GET /api/stats`, sisa kuota dipantau langsung dari `GET /api/me`, dan setiap pembukaan aplikasi menampilkan animasi **120fps Mist Glass** lengkap dengan audio sintetis.

## Unduh & Pilih File

Unduh rilis terbaru di halaman [Releases](https://github.com/dezzaiz/veldez-mobile/releases):

| File | Keterangan | Rekomendasi |
|---|---|---|
| `veldez-mobile-universal.apk` | Mendukung semua HP Android (32-bit `armeabi-v7a`, 64-bit `arm64-v8a`, `x86_64`), **lolos Google Play Protect** | **Direkomendasikan (Semua HP)** |
| `veldez-mobile-arm64.apk` | Khusus Android 64-bit modern (`arm64-v8a`), ukuran lebih hemat, **lolos Play Protect** | HP 64-bit |
| `veldez-mobile-arm32.apk` | Ringan (~45 MB) khusus HP Android 32-bit / Android Go / memori terbatas | HP 32-bit / RAM kecil |
| `veldez-mobile-full-agent-arm64.apk` | Edisi *Full Accessibility Screen Control* — matikan Play Protect saat instalasi bila ingin kontrol layar aksesibilitas penuh tanpa Shizuku | Power User |
| `veldez-mobile-ios-unsigned.ipa` | Paket iOS unsigned untuk sideload melalui **SideStore / AltStore / Sideloadly / TrollStore / ESign / Feather** | iOS |
| `veldez_mobile_intro_120fps.mp4` | Video opening animasi Mist Glass 120fps (`1080x1920`) dengan audio | Preview |

> **Catatan upgrade dari versi lama:** Hapus instalasi Veldez versi lama (debug-signed) terlebih dahulu sebelum memasang rilis `v1.0.0` yang ditandatangani dengan release keystore produksi (`id.veldez.mobile`).

## Cara Pakai

1. Unduh dan pasang file APK yang sesuai (disarankan `veldez-mobile-universal.apk`).
2. Buka **Veldez Mobile**.
3. Masukkan API key Veldez (`vd_...`) kamu dari [`https://veldez.eu.cc`](https://veldez.eu.cc).
4. Aplikasi akan memverifikasi key melalui `/api/me`, memuat daftar model aktif dari `/api/stats`, dan siap digunakan.

## Build Otomatis (GitHub Actions)

Workflow CI/CD berada di [`.github/workflows/build-veldez.yml`](.github/workflows/build-veldez.yml) dan membangun:
- `veldez-mobile-universal.apk`, `veldez-mobile-arm64.apk`, `veldez-mobile-arm32.apk`, dan `veldez-mobile-full-agent-arm64.apk` (release signed v1 + v2 + v3 dengan sertifikat `CN=Veldez Mobile`)
- `veldez_mobile_intro_120fps.mp4`
- `veldez-mobile-ios-unsigned.ipa` (job `macos-latest`)

Semua artifact dilengkapi checksum SHA-256 (`SHA256SUMS.txt` dan file `.sha256`).

## Lisensi

Lihat [LICENSE](LICENSE) dan [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
