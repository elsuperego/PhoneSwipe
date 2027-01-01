import Photos
import SwiftUI

struct CleanHubView: View {
    @EnvironmentObject private var store: PhotoStore

    let onOpenPreset: (MediaFilter, SortOption, SizeFilter, MainTab, Bool) -> Void
    let onOpenAlbums: () -> Void
    let onOpenSimilar: () -> Void
    let onOpenBlur: () -> Void
    let onOpenReceipts: () -> Void
    let onOpenStats: () -> Void

    @State private var videoCount: Int = 0
    @State private var recCount: Int = 0
    @State private var shortVideoCount: Int = 0
    @State private var screenshotCount: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Asymmetric typographic hero — no bulky dashboard card
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.totalBytesFreed > 0 ? MediaFormatters.bytes(store.totalBytesFreed) : "Siap")
                        .font(.system(size: 38, weight: .bold).monospacedDigit())
                        .tracking(-1.0)
                        .foregroundColor(.white)

                    Text("\(store.totalItemsDeleted.formatted()) item dihapus · \(store.reviewedIds.count.formatted()) direview")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle()
                                .fill(Color(white: 0.14))
                                .frame(height: 2)
                            Rectangle()
                                .fill(store.dailyGoalRatio >= 1.0 ? Theme.keep : Color.white)
                                .frame(width: geo.size.width * store.dailyGoalRatio, height: 2)
                                .animation(Theme.spring, value: store.dailyGoalRatio)
                        }
                    }
                    .frame(height: 2)
                    .padding(.top, 8)

                    HStack {
                        Text("Hari ini \(store.todayProgressCount) / \(store.dailyGoal)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        if store.dailyGoalRatio >= 1.0 {
                            Text("Tercapai")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(Theme.keep)
                        } else {
                            Text("Pengaturan")
                                .font(.caption2)
                                .foregroundColor(Theme.textTertiary)
                        }
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 14)
                .overlay(Rectangle().fill(Theme.hairline).frame(height: 0.5), alignment: .bottom)
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpenStats)

                // Hemat Terbesar ledger
                sectionLabel("HEMAT TERBESAR")
                ledgerGroup {
                    ledgerRow(
                        icon: "externaldrive",
                        title: "Video ≥ 50 MB",
                        subtitle: "Urut paling besar",
                        trailing: videoCount > 0 ? "\(videoCount.formatted())" : nil
                    ) {
                        onOpenPreset(.all, .largestSize, .over50MB, .grid, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "record.circle",
                        title: "Screen Recording",
                        subtitle: "Rekaman layar",
                        trailing: recCount > 0 ? "\(recCount.formatted())" : nil
                    ) {
                        onOpenPreset(.screenRecordings, .largestSize, .any, .grid, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "bolt",
                        title: "Video < 3 dtk",
                        subtitle: "Klip kepencet",
                        trailing: shortVideoCount > 0 ? "\(shortVideoCount.formatted())" : nil
                    ) {
                        onOpenPreset(.shortVideos, .newest, .any, .grid, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "rectangle.dashed",
                        title: "Screenshot Lama",
                        subtitle: "Urut dari paling lama",
                        trailing: screenshotCount > 0 ? "\(screenshotCount.formatted())" : nil
                    ) {
                        onOpenPreset(.screenshots, .oldest, .any, .grid, false)
                    }
                    ledgerDivider
                    ledgerRow(
                        icon: "square.on.square",
                        title: "Savean / Non-Kamera",
                        subtitle: "WA, meme & unduhan",
                        trailing: "Filter"
                    ) {
                        onOpenPreset(.nonCamera, .newest, .any, .grid, false)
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
                        icon: "square.on.square.dashed",
                        title: "Foto Mirip & Duplikat",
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

                // Resume Swipe CTA
                Button {
                    onOpenPreset(.all, .newest, .any, .swipe, true)
                } label: {
                    HStack {
                        Text(store.swipeIndex > 0 ? "Lanjutkan Swipe (#\((store.swipeIndex + 1).formatted()))" : "Mulai Review Fokus (Baru)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(Color(white: 0.05))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Color(white: 0.94))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PressableScaleStyle(scale: 0.97))
                .padding(.horizontal, 14)
                .padding(.top, 2)
                .padding(.bottom, 16)
            }
        }
        .onAppear(perform: loadCounts)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundColor(Theme.textTertiary)
            .padding(.horizontal, 16)
            .padding(.top, 4)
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

            let vc = PHAsset.fetchAssets(with: v).count
            let rc = PHAsset.fetchAssets(with: r).count
            let sc = PHAsset.fetchAssets(with: s).count
            let shc = PHAsset.fetchAssets(with: sh).count

            await MainActor.run {
                self.videoCount = vc
                self.recCount = rc
                self.shortVideoCount = sc
                self.screenshotCount = shc
            }
        }
    }
}
