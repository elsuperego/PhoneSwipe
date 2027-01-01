import Photos
import SwiftUI

struct CleanHubView: View {
    @EnvironmentObject private var store: PhotoStore

    let onOpenPreset: (MediaFilter, SortOption, SizeFilter, MainTab, Bool, Bool) -> Void
    let onStartSession30: () -> Void
    let onOpenAlbums: () -> Void
    let onOpenExactDuplicates: () -> Void
    let onOpenSimilar: () -> Void
    let onOpenBlur: () -> Void
    let onOpenReceipts: () -> Void
    let onOpenCompress: () -> Void
    let onOpenStats: () -> Void

    @State private var storageInfo: DeviceStorageInfo?
    @State private var videoCount: Int = 0
    @State private var recCount: Int = 0
    @State private var shortVideoCount: Int = 0
    @State private var screenshotCount: Int = 0
    @State private var onThisDayCount: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Asymmetric typographic hero + live iPhone storage + 7-day dots
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.totalBytesFreed > 0 ? MediaFormatters.bytes(store.totalBytesFreed) : "Siap")
                        .font(.system(size: 38, weight: .bold).monospacedDigit())
                        .tracking(-1.0)
                        .foregroundColor(.white)

                    Text("\(store.totalItemsDeleted.formatted()) item dihapus · \(store.reviewedIds.count.formatted()) direview")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)

                    // 7-day activity dots + streak
                    HStack(spacing: 8) {
                        ForEach(Array(store.last7DaysActivity.enumerated()), id: \.offset) { _, day in
                            VStack(spacing: 3) {
                                Circle()
                                    .fill(day.isActive ? Theme.keep : Color(white: 0.18))
                                    .frame(width: 7, height: 7)
                                Text(day.label)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundColor(Theme.textTertiary)
                            }
                        }
                        Spacer()
                        if store.currentStreakDays > 0 {
                            Text("\(store.currentStreakDays) hari beruntun")
                                .font(.caption2.weight(.semibold).monospacedDigit())
                                .foregroundColor(Theme.keep)
                        }
                    }
                    .padding(.top, 6)

                    // Live iPhone storage bar
                    if let storage = storageInfo {
                        VStack(alignment: .leading, spacing: 4) {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Rectangle()
                                        .fill(Color(white: 0.14))
                                        .frame(height: 3)
                                    Rectangle()
                                        .fill(storage.usedRatio > 0.88 ? Theme.destructive : Color.white.opacity(0.85))
                                        .frame(width: geo.size.width * storage.usedRatio, height: 3)
                                }
                            }
                            .frame(height: 3)

                            HStack {
                                Text("iPhone terpakai \(MediaFormatters.bytes(storage.usedBytes)) / \(MediaFormatters.bytes(storage.totalBytes))")
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundColor(Theme.textSecondary)
                                Spacer()
                                Text("Sisa \(MediaFormatters.bytes(storage.availableBytes))")
                                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                    .foregroundColor(storage.usedRatio > 0.88 ? Theme.destructive : .white)
                            }
                        }
                        .padding(.top, 6)
                    }

                    if store.totalBytesFreed > 0 {
                        Text("Kosongkan Recently Deleted di app Photos untuk langsung membebaskan ruang.")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textTertiary)
                            .padding(.top, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 14)
                .overlay(Rectangle().fill(Theme.hairline).frame(height: 0.5), alignment: .bottom)
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpenStats)

                // Flexible session choices (user chooses freely: mini-session OR unlimited swipe)
                HStack(spacing: 8) {
                    Button(action: onStartSession30) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sesi 30 Item")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.black)
                            Text("±2 menit, santai")
                                .font(.caption2)
                                .foregroundColor(Color(white: 0.3))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color(white: 0.94))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(PressableScaleStyle(scale: 0.97))

                    Button {
                        onOpenPreset(.all, .newest, .any, .swipe, false, false)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Swipe Bebas")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                            Text("Lanjut #\((store.swipeIndex + 1).formatted())")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Theme.surface)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.hairlineStrong, lineWidth: 0.75))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(PressableScaleStyle(scale: 0.97))
                }
                .padding(.horizontal, 14)

                // Nostalgia quick session
                if onThisDayCount > 0 {
                    ledgerGroup {
                        ledgerRow(
                            icon: "clock.arrow.circlepath",
                            title: "Hari Ini di Tahun Lalu",
                            subtitle: "Beresin sambil nostalgia",
                            trailing: "\(onThisDayCount)"
                        ) {
                            onOpenPreset(.all, .newest, .any, .swipe, false, true)
                        }
                    }
                }

                // Hemat Terbesar ledger
                sectionLabel("HEMAT TERBESAR")
                ledgerGroup {
                    ledgerRow(
                        icon: "arrow.down.right.and.arrow.up.left",
                        title: "Kompres Video Besar",
                        subtitle: "4K → 1080p tanpa hapus kenangan",
                        trailing: "Hemat 60%"
                    ) {
                        onOpenCompress()
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "externaldrive",
                        title: "Video ≥ 50 MB",
                        subtitle: "Urut paling besar",
                        trailing: videoCount > 0 ? "\(videoCount.formatted())" : nil
                    ) {
                        onOpenPreset(.all, .largestSize, .over50MB, .grid, false, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "record.circle",
                        title: "Screen Recording",
                        subtitle: "Rekaman layar",
                        trailing: recCount > 0 ? "\(recCount.formatted())" : nil
                    ) {
                        onOpenPreset(.screenRecordings, .largestSize, .any, .grid, false, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "bolt",
                        title: "Video < 3 dtk",
                        subtitle: "Klip kepencet",
                        trailing: shortVideoCount > 0 ? "\(shortVideoCount.formatted())" : nil
                    ) {
                        onOpenPreset(.shortVideos, .newest, .any, .grid, false, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "rectangle.dashed",
                        title: "Screenshot Lama",
                        subtitle: "Urut dari paling lama",
                        trailing: screenshotCount > 0 ? "\(screenshotCount.formatted())" : nil
                    ) {
                        onOpenPreset(.screenshots, .oldest, .any, .grid, false, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "square.on.square",
                        title: "Savean / Non-Kamera",
                        subtitle: "WA, meme & unduhan",
                        trailing: "Filter"
                    ) {
                        onOpenPreset(.nonCamera, .newest, .any, .grid, false, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "folder",
                        title: "Bersihin per Album",
                        subtitle: "WhatsApp, Instagram, TikTok & lainnya",
                        trailing: store.availableAlbums.isEmpty ? nil : "\(store.availableAlbums.count)"
                    ) {
                        onOpenAlbums()
                    }
                }

                // Scan Offline ledger
                sectionLabel("SCAN OFFLINE")
                ledgerGroup {
                    ledgerRow(
                        icon: "doc.on.doc",
                        title: "Duplikat Persis (Hash)",
                        subtitle: "100% akurat untuk foto & video kembar",
                        trailing: "Scan"
                    ) {
                        onOpenExactDuplicates()
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "square.on.square.dashed",
                        title: "Foto Mirip & Bandingkan",
                        subtitle: "Bandingkan sinkron (Vision Rev-1)",
                        trailing: "Scan"
                    ) {
                        onOpenSimilar()
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "camera.metering.none",
                        title: "Foto Blur / Goyang",
                        subtitle: "Urut dari paling kabur",
                        trailing: "Scan"
                    ) {
                        onOpenBlur()
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "doc.text.viewfinder",
                        title: "Struk, QRIS & OTP",
                        subtitle: "OCR lokal tanpa internet",
                        trailing: "Scan"
                    ) {
                        onOpenReceipts()
                    }
                }

                Spacer(minLength: 10)
            }
            .padding(.bottom, 12)
        }
        .onAppear {
            storageInfo = DeviceStorageInfo.current()
            loadCounts()
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundColor(Theme.textTertiary)
            .padding(.horizontal, 16)
            .padding(.top, 2)
    }

    private func ledgerGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color(red: 0.045, green: 0.045, blue: 0.052))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.hairline, lineWidth: 0.75))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 14)
    }

    private var ledgerDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 0.5)
            .padding(.leading, 42)
    }

    private func ledgerRow(
        icon: String,
        title: String,
        subtitle: String,
        trailing: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundColor(Color(white: 0.88))
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if let trailing {
                    Text(trailing)
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Theme.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableScaleStyle(scale: 0.985))
    }

    private func loadCounts() {
        Task.detached(priority: .utility) {
            let v = PHFetchOptions()
            v.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)

            let r = PHFetchOptions()
            r.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.video.rawValue,
                PHAssetMediaSubtype.videoScreenRecording.rawValue
            )

            let s = PHFetchOptions()
            s.predicate = NSPredicate(
                format: "mediaType == %d AND duration > 0 AND duration <= 3.0",
                PHAssetMediaType.video.rawValue
            )

            let sh = PHFetchOptions()
            sh.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )

            let cal = Calendar.current
            let todayComps = cal.dateComponents([.year, .month, .day], from: Date())
            let all = PHAsset.fetchAssets(with: PHFetchOptions())
            var nostalgia = 0
            all.enumerateObjects { a, _, _ in
                guard let d = a.creationDate else { return }
                let dc = cal.dateComponents([.year, .month, .day], from: d)
                if dc.month == todayComps.month && dc.day == todayComps.day && dc.year != todayComps.year {
                    nostalgia += 1
                }
            }

            let vc = PHAsset.fetchAssets(with: v).count
            let rc = PHAsset.fetchAssets(with: r).count
            let sc = PHAsset.fetchAssets(with: s).count
            let shc = PHAsset.fetchAssets(with: sh).count

            await MainActor.run {
                self.videoCount = vc
                self.recCount = rc
                self.shortVideoCount = sc
                self.screenshotCount = shc
                self.onThisDayCount = nostalgia
            }
        }
    }
}
