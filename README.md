# PhoneSwipe

App iOS native (SwiftUI) untuk membersihkan foto & video di iPhone dengan cepat dan aman — dibuild tanpa Mac lewat **GitHub Actions `macos-latest`** lalu di-sideload dari Windows lewat **Sideloadly**.

## Struktur
- `project.yml` — konfigurasi **XcodeGen** (bundle ID tetap: `com.elsuperego.phoneswipe`)
- `Sources/App.swift` — entry point SwiftUI (dark mode)
- `Sources/Models/MediaFilter.swift` — filter kategori + formatter ukuran/durasi
- `Sources/Library/PhotoStore.swift` — `PHFetchResult` lazy + `PHCachingImageManager` + batch delete ke *Recently Deleted*
- `Sources/Views/` — `ContentView`, `AssetThumbnailCell`, `AssetPreviewView` (`AVPlayer`)
- `.github/workflows/build.yml` — build unsigned `PhoneSwipe.ipa` otomatis

## Alur Build → Install (Windows → iPhone)
1. Push ke branch `main` (atau trigger manual di tab **Actions**).
2. Tunggu workflow **Build unsigned IPA** selesai (~5–8 menit build pertama, lebih cepat setelah cache aktif).
3. Download artifact **`PhoneSwipe-ipa`**, extract `PhoneSwipe.ipa`.
4. Buka **Sideloadly** di Windows, masukkan Apple ID free, **pastikan opsi ganti/random Bundle ID dimatikan**, lalu install via USB.
5. Di iPhone: aktifkan **Developer Mode** (iOS 16+) dan **Trust** sertifikat di *Settings → General → VPN & Device Management*.

> **Catatan:** Selama Bundle ID tetap `com.elsuperego.phoneswipe`, install ulang/update tidak memakan kuota 10 App ID per 7 hari.
