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
            VStack(alignment: .leading, spacing: 18) {
                // Hero Daily Goal & Storage Freed Card
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Theme.surfaceElevated, lineWidth: 7.5)
                            .frame(width: 72, height: 72)
                        Circle()
                            .trim(from: 0, to: store.dailyGoalRatio)
                            .stroke(
                                store.dailyGoalRatio >= 1.0 ? Theme.keep : Color.white,
                                style: StrokeStyle(lineWidth: 7.5, lineCap: .round)
                            )
                            .frame(width: 72, height: 72)
                            .rotationEffect(.degrees(-90))
                            .animation(Theme.spring, value: store.dailyGoalRatio)
                        VStack(spacing: 0) {
                            Text("\(store.todayProgressCount)")
                                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundColor(Theme.textPrimary)
                            Text("/\(store.dailyGoal)")
                                .font(.system(size: 9.5).monospacedDigit())
                                .foregroundColor(Theme.textSecondary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.totalBytesFreed > 0 ? "\(MediaFormatters.bytes(store.totalBytesFreed)) dihemat" : "Siap dibersihkan")
                            .font(.system(size: 20, weight: .bold).monospacedDigit())
                            .foregroundColor(Theme.textPrimary)
                        Text("\(store.totalItemsDeleted.formatted()) item dihapus · \(store.reviewedIds.count.formatted()) direview")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                        if store.dailyGoalRatio >= 1.0 {
                            Label("Target harian tercapai", systemImage: "checkmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.keep)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .overlay(Capsule().stroke(Theme.keep.opacity(0.45), lineWidth: 0.75))
                                .padding(.top, 2)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.hairline, lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
                .onTapGesture(perform: onOpenStats)

                // Quick-win storage queues
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("HEMAT TERBESAR")
                    VStack(spacing: 0) {
                        hubRow(
                            icon: "externaldrive",
                            title: "Video ≥ 50 MB",
                            subtitle: "Urut dari paling besar",
                            trailing: videoCount > 0 ? "\(videoCount.formatted())" : nil
                        ) {
                            onOpenPreset(.all, .largestSize, .over50MB, .gallery, false)
                        }
                        hairlineDivider
                        hubRow(
                            icon: "record.circle",
                            title: "Screen Recording",
                            subtitle: "Rekaman layar biasanya cepat dibersihkan",
                            trailing: recCount > 0 ? "\(recCount.formatted())" : nil
                        ) {
                            onOpenPreset(.screenRecordings, .largestSize, .any, .gallery, false)
                        }
                        hairlineDivider
                        hubRow(
                            icon: "bolt",
                            title: "Video < 3 detik",
                            subtitle: "Klip kepencet & pendek",
                            trailing: shortVideoCount > 0 ? "\(shortVideoCount.formatted())" : nil
                        ) {
                            onOpenPreset(.shortVideos, .newest, .any, .gallery, false)
                        }
                        hairlineDivider
                        hubRow(
                            icon: "photo.on.rectangle",
                            title: "Screenshot Lama",
                            subtitle: "Urut dari paling lama",
                            trailing: screenshotCount > 0 ? "\(screenshotCount.formatted())" : nil
                        ) {
                            onOpenPreset(.screenshots, .oldest, .any, .gallery, false)
                        }
                        hairlineDivider
                        hubRow(
                            icon: "square.on.square",
                            title: "Savean / Non-Kamera",
                            subtitle: "Gambar WA, meme & unduhan",
                            trailing: "Filter"
                        ) {
                            onOpenPreset(.nonCamera, .newest, .any, .gallery, false)
                        }
                        hairlineDivider
                        hubRow(
                            icon: "folder",
                            title: "Bersihin per Album",
                            subtitle: "WhatsApp, Instagram, TikTok & lainnya",
                            trailing: store.availableAlbums.isEmpty ? nil : "\(store.availableAlbums.count)"
                        ) {
                            onOpenAlbums()
                        }
                    }
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.hairline, lineWidth: 0.75))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
                }

                // Offline Vision scanners
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("DETEKSI OTOMATIS (OFFLINE)")
                    VStack(spacing: 0) {
                        hubRow(
                            icon: "square.on.square.dashed",
                            title: "Foto Mirip & Duplikat",
                            subtitle: "Bandingkan side-by-side dengan zoom sinkron",
                            trailing: "Scan"
                        ) {
                            onOpenSimilar()
                        }
                        hairlineDivider
                        hubRow(
                            icon: "camera.metering.none",
                            title: "Foto Blur / Goyang",
                            subtitle: "Urut dari paling kabur",
                            trailing: "Scan"
                        ) {
                            onOpenBlur()
                        }
                        hairlineDivider
                        hubRow(
                            icon: "doc.text.viewfinder",
                            title: "Struk, QRIS & OTP",
                            subtitle: "OCR lokal tanpa internet",
                            trailing: "Scan"
                        ) {
                            onOpenReceipts()
                        }
                    }
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.hairline, lineWidth: 0.75))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
                }

                // Resume daily review button
                Button {
                    onOpenPreset(.all, .newest, .any, .review, true)
                } label: {
                    HStack {
                        Image(systemName: "rectangle.stack")
                            .font(.subheadline.weight(.semibold))
                        Text("Lanjutkan Review Fokus (Baru)")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                }
                .buttonStyle(PressableScaleStyle(scale: 0.97))
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .onAppear(perform: loadCounts)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(0.5)
            .foregroundColor(Theme.textTertiary)
            .padding(.horizontal, 4)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 0.5)
            .padding(.leading, 54)
    }

    private func hubRow(
        icon: String,
        title: String,
        subtitle: String,
        trailing: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(Color(white: 0.9))
                    .frame(width: 30, height: 30)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.hairlineStrong, lineWidth: 0.75))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(Theme.textPrimary)
                    Text(subtitle)
                        .font(.caption)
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
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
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
