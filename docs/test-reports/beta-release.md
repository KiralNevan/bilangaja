# Beta Releases — GitHub Pre-release

## v0.1.0-beta.3 (2026-12-26)

**Tag:** `v0.1.0-beta.3`
**URL:** https://github.com/KiralNevan/bilangaja/releases/tag/v0.1.0-beta.3
**Commit dasar:** `ff97a65` (`main`)

### Artefak

- APK: `bilangaja-0.1.0-beta.3.apk` (73.410.985 byte / 73,4 MB)
- Checksum: `bilangaja-0.1.0-beta.3.apk.sha256`
- Package: `com.bilangaja.app`
- Version: `0.1.0-beta.3` (versionCode `3`)
- Signer: `CN=bilangaja.com` (release key), APK Signature Scheme v2
- Certificate SHA-256:
  `8dd438518b7b33c76b88205104c6b5f710b5bc5dd75fbf2ebf94a8e2bc881191`
- File SHA-256:
  `d03971771ae9d64b1e36c3bb7bb21d1ed711537c06e4fde5859b79475a93d4ce`

### Perubahan

- Kartu `Akun tertaut` di Ringkasan tidak lagi menampilkan teks "Data bisa
  dipakai di perangkat lain.".
- Menu **Profil** ditambahkan di paling atas Pengaturan (status akun +
  tombol Tautkan untuk akun anonim; ikon centang untuk akun tertaut).
- Copy onboarding/login diarahkan ke `Pengaturan > Profil`.
- Sudah mencakup seluruh isi beta.2 (wallet rules, parse-v4, migrasi Drift
  v4→v5, URL privacy policy baru).

### Verifikasi build

- `flutter clean` → `flutter pub get` → `dart run build_runner build` →
  `flutter analyze` (bersih) → `flutter test` (**227 tests passed**).
- Build: `flutter build apk --release --flavor prod --obfuscate
  --split-debug-info=build/symbols --dart-define-from-file=env/prod.local.json
  --build-name=0.1.0-beta.3 --build-number=3`.
- `apksigner verify`: **Verifies** (v2, 1 signer, cert SHA-256 di atas).
- `aapt2 dump badging`: package `com.bilangaja.app`, versionCode `3`,
  versionName `0.1.0-beta.3`, label `BilangAja`.
- String di `libapp.so`: URL privacy baru ada, URL lama tidak ada; teks
  "Data bisa dipakai di perangkat lain." tidak ada; copy `Pengaturan > Profil`
  ada.
- Simbol crash disimpan di `~/.bilangaja/symbols/0.1.0-beta.3` (beta.2 juga
  diarsipkan di `~/.bilangaja/symbols/0.1.0-beta.2`).
- Asset release GitHub terunggah dan cocok dengan file lokal.
- Uji manual di HP terhadap beta.3: **lulus oleh pengguna (2026-12-26)** —
  pengguna menyatakan hasil pengecekan aman.

## v0.1.0-beta.2 (2026-12-26)

**Tag:** `v0.1.0-beta.2`
**URL:** https://github.com/KiralNevan/bilangaja/releases/tag/v0.1.0-beta.2
**Commit dasar:** `841be37` (`main`)

### Artefak

- APK: `bilangaja-0.1.0-beta.2.apk` (73.410.985 byte / 73,4 MB)
- Checksum: `bilangaja-0.1.0-beta.2.apk.sha256`
- Package: `com.bilangaja.app`
- Version: `0.1.0-beta.2` (versionCode `2`)
- Signer: `CN=bilangaja.com` (release key), APK Signature Scheme v2
- Certificate SHA-256:
  `8dd438518b7b33c76b88205104c6b5f710b5bc5dd75fbf2ebf94a8e2bc881191`
- File SHA-256:
  `ed7e6edc825c717b3bc1f95af2efa8afe9ff11ce238fe8c4e357d1cc2f5770ee`

### Perubahan

- Belajar rule dompet dari koreksi user (dialog "Selalu untuk ...?" di sheet
  edit), tersimpan lokal + server (`wallet_rules`) dan dipakai sebelum alias.
- Peningkatan kategori/dompet: matcher deterministik lebih luas, prompt
  `parse-v4` 1.440–1.462 token, retry hanya timeout/5xx, timeout LLM 6 dtk.
- URL privacy policy baru:
  https://kiralnevan.github.io/bilangaja/privacy-policy.html
- Drift schema lokal v5 (tabel `wallet_rules`) dengan migrasi otomatis dari
  v4; data lama tidak dihapus.

### Verifikasi build

- `flutter clean` → `flutter pub get` → `dart run build_runner build` →
  `flutter analyze` (bersih) → `flutter test` (**225 tests passed**).
- Build: `flutter build apk --release --flavor prod --obfuscate
  --split-debug-info=build/symbols --dart-define-from-file=env/prod.local.json
  --build-name=0.1.0-beta.2 --build-number=2`.
- `apksigner verify`: **Verifies** (v2, 1 signer, cert SHA-256 di atas).
- `aapt2 dump badging`: package `com.bilangaja.app`, versionCode `2`,
  versionName `0.1.0-beta.2`, label `BilangAja`.
- String URL privacy di `libapp.so`: URL baru ada, URL lama tidak ada.
- Asset release GitHub terunggah dan cocok dengan file lokal.
- Uji manual di HP terhadap beta.2: digantikan beta.3; pengguna sudah
  mengecek beta.3 dan menyatakan aman (2026-12-26).

## v0.1.0-beta.1 (2026-12-12)

**Tag:** `v0.1.0-beta.1`
**URL:** https://github.com/KiralNevan/bilangaja/releases/tag/v0.1.0-beta.1

### Artefak

- APK: `bilangaja-0.1.0-beta.1.apk` (73,4 MB)
- Checksum: `bilangaja-0.1.0-beta.1.apk.sha256`
- Package: `com.bilangaja.app`
- Signer: `CN=bilangaja.com` (release key), APK Signature Scheme v2
- Certificate SHA-256:
  `8dd438518b7b33c76b88205104c6b5f710b5bc5dd75fbf2ebf94a8e2bc881191`
- File SHA-256:
  `d6c456fe14d42bd624c4bd2f4a956c1f58e4d91f86310986dca5f44414a8a66e`

### Konteks

- Play Console ($25 sekali bayar) **ditunda** atas keputusan pengguna.
- Distribusi gratis dipilih lewat **GitHub pre-release**.
- Backend produksi Supabase + Edge Functions sudah aktif dan diuji.
- App memakai publishable key; legacy anon/service_role sudah dimatikan
  dan legacy JWT secret sudah direvoke.

### Instalasi

1. Download APK dari release.
2. Izinkan install dari sumber tidak dikenal.
3. Uninstall versi BilangAja lain bila tanda tangannya berbeda.
4. Install dan buka.

### Insiden build

- Build release incremental sempat memakai snapshot Dart/AOT lama: aplikasi
  stuck di splash / “Gagal menyiapkan akun”, sementara build debug dan
  profile dengan backend yang sama berhasil.
- `flutter clean` + build ulang release memperbaiki; APK baru diuji di HP
  sampai layar onboarding dan menggantikan asset release.
- **Selalu `flutter clean` sebelum build AAB/APK rilis.**

### Batasan

- Bukan Play Store; tidak ada update otomatis.
- Bila nanti pindah ke Play Store dengan Play App Signing, tester mungkin
  perlu uninstall/reinstall.
- Uji install APK production di perangkat belum dilakukan karena adb
  terputus; verifikasi yang sudah ada: signature `apksigner`, checksum,
  dan endpoint produksi (auth/parse/delete) lulus.
- Repo di-rename dari `Catat` ke `bilangaja` (2026-12-18). URL privacy policy
  baru: https://kiralnevan.github.io/bilangaja/privacy-policy.html. APK
  beta.1 yang sudah terunduh masih menunjuk URL lama yang kini 404; beta.2
  sudah memakai URL baru.
