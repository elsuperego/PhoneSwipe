# PhoneSwipe

App iOS native (**SwiftUI**, iOS 16.0+) untuk membersihkan ±20.000 foto & video di iPhone dengan cepat, aman, dan 100% offline — dibuild tanpa Mac lewat **GitHub Actions `macos-latest`** lalu di-sideload dari Windows lewat **Sideloadly**.

- **Versi terbaru:** `v1.1.1` (build `17`)
- **Bundle ID:** `com.elsuperego.phoneswipe` *(tetap — update tidak memakan kuota 10 App ID / 7 hari)*
- **Direct download `.ipa`:** https://github.com/elsuperego/PhoneSwipe/releases/latest/download/PhoneSwipe.ipa
- **Halaman Releases:** https://github.com/elsuperego/PhoneSwipe/releases/latest

## Fitur Utama

### 1. Quiet Darkroom UI (3 Area + Smart Swap Bar)
- **Swipe (default):** fokus 1 kartu besar (`aspectFit` depan & belakang agar tidak loncat ukuran), gestur swipe 1:1 mengikuti jari, preview blur foto berikutnya yang menajam saat digeser, zoom bebas (`UIScrollView` focal-point pinch & double-tap) langsung di kartu, autoplay video muted + loop + mute toggle.
- **Grid:** pinch-to-zoom **1–5 kolom**, drag-to-select horizontal otomatis saat sudah ada item dipilih, tab kategori garis bawah (`Semua`, `Foto`, `Video`, `Screenshot`, `Rec`, `< 3 dtk`, `Savean`, `Live`, `Favorit`), chip filter aktif (`×`).
- **Bersih (Hub):** angka total storage dihemat, **bar kapasitas iPhone asli** + pengingat *Recently Deleted*, **7-day activity dots (streak)**, pilihan bebas **`Sesi 30 Item`** atau **`Swipe Bebas`**, serta **`Hari Ini di Tahun Lalu`** (nostalgia).
- **Smart Swap Bottom Bar:** saat ada item dipilih, bar `X dipilih · ~Y MB` + `Hapus (X)` otomatis **menggantikan** switcher bawah (tidak pernah menumpuk 2 bar).

### 2. Pembersihan Pintar (100% Offline)
- **Duplikat Persis (Hash):** cocokin ukuran byte, dimensi, durasi & SHA-256 hash (`CryptoKit`) untuk foto + video kembar.
- **Foto Mirip & Bandingkan:** `VNGenerateImageFeaturePrintRequest` (Revision 1 + filter rasio aspek + `% mirip`) dan layar **`Bandingkan`** side-by-side dengan zoom sinkron.
- **Foto Blur / Goyang:** skor ketajaman Laplacian variance (CoreGraphics), urut dari paling kabur.
- **Struk, QRIS & OTP (OCR):** `VNRecognizeTextRequest` untuk mendeteksi screenshot pembayaran & kode kadaluarsa.
- **Kompres Video Besar:** `AVAssetExportSession` offline (**4K → 1080p / 720p**), menyimpan salinan baru sambil menjaga tanggal/lokasi/favorit asli, lalu opsional memindahkan video lama ke *Recently Deleted*.
- **Album Browser & Filter Lanjutan:** bersihin per album (`WhatsApp`, `Instagram`, `TikTok`, Smart Album), per bulan, urutan (Terbaru/Terlama/Ukuran/Nama), ukuran (`≥ 20/50/100 MB`), dan filter `Baru` (sembunyikan item sudah direview).

### 3. Keamanan Data & Performa 20rb Item
- **Auto-sync hapus:** `PHPhotoLibraryChangeObserver` otomatis menghapus item dari app saat dihapus di PhoneSwipe maupun dari app Photos bawaan iOS.
- **Posisi tersimpan per ID foto (`localIdentifier`):** saat ada screenshot/foto baru masuk, posisi swipe tetap terkunci di foto yang sedang dilihat (tidak mundur 1 item).
- **State persisten (`phoneswipe_progress.json`):** `selectedIds` (keranjang hapus), `reviewedIds`, `swipePositions`, `totalBytesFreed`, `totalItemsDeleted`, `dailyGoal`, `activeDays`, `protectFavorites`.
- **Metadata cache persisten (`phoneswipe_meta_cache.json`):** mempercepat pengurutan ukuran/nama dan kalkulasi estimasi ukuran batch.
- **Proteksi Foto Favorit (❤️):** otomatis dilewati saat `Pilih` massal atau `Tandai Semua Duplikat` (bisa diatur di Statistik).
- **Instant Undo O(1):** sisip balik `rawIndex` langsung tanpa membangun ulang 19rb+ item.
- **Aman:** semua penghapusan masuk **Recently Deleted** (pulih 30 hari).

## Struktur Proyek
```text
├── project.yml                           # Konfigurasi XcodeGen (iOS 16+, Swift 5.9, unsigned archive)
├── .github/workflows/build.yml           # CI macOS → build IPA → upload artifact + GitHub Release (latest)
└── Sources/
    ├── App.swift                         # Entry point SwiftUI (dark mode)
    ├── Assets.xcassets/AppIcon.appiconset/ # App icon monokrom line-art 1024×1024
    ├── Models/MediaFilter.swift          # Filter, SortOption, SizeFilter, MainTab, DeviceStorageInfo
    ├── Library/
    │   ├── PhotoStore.swift              # PHFetchResult lazy, caching, observer, swipe & session state
    │   └── ProgressStore.swift           # Persistensi JSON progress & metadata cache
    ├── Services/
    │   ├── ExactDuplicateService.swift   # Deteksi duplikat byte + SHA-256 (foto + video)
    │   ├── SimilarScanService.swift      # Vision Rev-1 similarity clustering
    │   ├── BlurScanService.swift         # Laplacian blur detection
    │   ├── ReceiptScanService.swift      # Offline Vision OCR (struk/QRIS/OTP)
    │   └── VideoCompressService.swift    # Offline AVAssetExportSession (1080p / 720p)
    └── Views/
        ├── Theme.swift                   # Palette obsidian, hairlines, motion springs
        ├── ContentView.swift             # 3-area shell, floating switcher, smart swap bar, grid
        ├── CleanHubView.swift            # Tab Bersih (storage bar, streak, Sesi 30, ledger)
        ├── SwipeView.swift               # Mode swipe 1:1, blurred next preview, autoplay video
        ├── AssetThumbnailCell.swift      # Cell grid lazy + fade-in + badge video/favorit/REC
        ├── AssetPreviewView.swift        # Preview penuh + Prev/Next + zoom + speed + tombol Kompres
        ├── ZoomableImageView.swift       # UIScrollView native focal-point pinch zoom
        ├── TrashBasketView.swift         # Keranjang hapus (review sebelum delete)
        ├── AlbumPickerView.swift         # Pemilih album iPhone
        ├── ExactDuplicateView.swift      # UI hasil scan duplikat persis
        ├── SimilarView.swift             # UI grup foto mirip
        ├── CompareView.swift             # Bandingkan 2 foto side-by-side (zoom sinkron)
        ├── BlurView.swift                # UI deteksi foto blur
        ├── ReceiptScanView.swift         # UI deteksi struk/QRIS/OTP
        ├── VideoCompressView.swift       # UI kompres video besar
        └── StatsView.swift               # Statistik, target harian & Lindungi Favorit
```

## Alur Build → Install (Windows → iPhone)
1. Push ke branch `main` (atau trigger manual di tab **Actions**).
2. GitHub Actions **`macos-latest`** membangun `PhoneSwipe.ipa` (~1 menit dengan cache `DerivedData`) lalu otomatis memperbarui **GitHub Release `latest`**.
3. Download langsung `PhoneSwipe.ipa` dari Safari iPhone atau browser Windows:
   https://github.com/elsuperego/PhoneSwipe/releases/latest/download/PhoneSwipe.ipa
4. Buka **Sideloadly** di Windows, gunakan Apple ID free, **pastikan opsi ganti/random Bundle ID dimatikan**, lalu install nimpa via USB.
5. Di iPhone (install pertama): aktifkan **Developer Mode** dan **Trust** sertifikat di *Settings → General → VPN & Device Management*.

> **Catatan:** Data review, keranjang hapus, statistik, dan metadata cache disimpan di container app. Selama install nimpa pakai Bundle ID & Apple ID yang sama, data tetap aman saat re-sign mingguan.
