import Photos
import SwiftUI

struct SmartCleanupCounts {
    var totalVideos: Int = 0
    var screenRecordings: Int = 0
    var shortVideos: Int = 0
    var screenshots: Int = 0
}

struct SmartCleanupView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    let onApplyPreset: (MediaFilter, SortOption, SizeFilter, AppMode, Bool) -> Void
    let onOpenAlbums: () -> Void
    let onOpenSimilar: () -> Void
    let onOpenBlur: () -> Void
    let onOpenReceipts: () -> Void

    @State private var counts = SmartCleanupCounts()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bingung mulai dari mana?")
                            .font(.headline)
                            .foregroundColor(Theme.textPrimary)
                        Text("Pilih jalur paling cepat hemat storage atau paling gampang disortir, jadi gak pusing lihat \(store.itemCount.formatted()) item sekaligus.")
                            .font(.caption)
                            .foregroundColor(Theme.textSecondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))

                    sectionHeader("Paling Cepat Hemat Storage")

                    actionCard(
                        icon: "externaldrive.fill.badge.plus",
                        color: Theme.destructive,
                        title: "File Raksasa (≥ 50 MB)",
                        subtitle: "\(counts.totalVideos.formatted()) video · Urut ukuran terbesar",
                        badge: "Hemat GB"
                    ) {
                        onApplyPreset(.all, .largestSize, .over50MB, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "record.circle",
                        color: Theme.destructive,
                        title: "Screen Recording",
                        subtitle: "\(counts.screenRecordings.formatted()) rekaman layar",
                        badge: "Cepat"
                    ) {
                        onApplyPreset(.screenRecordings, .largestSize, .any, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "bolt.circle.fill",
                        color: Theme.caution,
                        title: "Video Kepencet (< 3 dtk)",
                        subtitle: "\(counts.shortVideos.formatted()) klip pendek · 1 menit beres",
                        badge: "Ringan"
                    ) {
                        onApplyPreset(.shortVideos, .newest, .any, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "photo.on.rectangle",
                        color: Theme.accent,
                        title: "Savean / Non-Kamera",
                        subtitle: "Pisahkan gambar WA, meme & download dari foto kamera",
                        badge: "Pintar"
                    ) {
                        onApplyPreset(.nonCamera, .newest, .any, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "folder.fill",
                        color: Theme.caution,
                        title: "Bersihin per Album",
                        subtitle: "WhatsApp, Instagram, TikTok & album custom",
                        badge: "Album"
                    ) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onOpenAlbums()
                        }
                    }

                    sectionHeader("Scan Otomatis (100% Offline)")

                    actionCard(
                        icon: "doc.text.viewfinder",
                        color: Theme.accent,
                        title: "Struk, QRIS & OTP (OCR)",
                        subtitle: "Deteksi screenshot pembayaran & kode kadaluarsa",
                        badge: "OCR"
                    ) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onOpenReceipts()
                        }
                    }

                    actionCard(
                        icon: "square.on.square.dashed",
                        color: Theme.accent,
                        title: "Foto Mirip & Bandingkan",
                        subtitle: "Vision Revision-1 + filter rasio + zoom sinkron",
                        badge: "Akurat"
                    ) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onOpenSimilar()
                        }
                    }

                    actionCard(
                        icon: "camera.metering.none",
                        color: Theme.caution,
                        title: "Foto Blur / Goyang",
                        subtitle: "Urut dari paling kabur buat dihapus massal",
                        badge: "Scan"
                    ) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onOpenBlur()
                        }
                    }

                    sectionHeader("Beresin Santai")

                    actionCard(
                        icon: "rectangle.stack.fill",
                        color: Theme.keep,
                        title: "Mode Fokus Swipe (Baru)",
                        subtitle: "Hanya item belum direview · Target \(store.dailyGoal)/hari",
                        badge: "Harian"
                    ) {
                        onApplyPreset(.all, .newest, .any, .swipe, true)
                        dismiss()
                    }
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Bantu Pilih")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
        .onAppear(perform: loadCounts)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundColor(Theme.textSecondary)
            .padding(.top, 4)
            .padding(.horizontal, 4)
    }

    private func actionCard(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        badge: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusInner))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(Theme.textPrimary)
                        Text(badge)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.16))
                            .foregroundColor(color)
                            .clipShape(Capsule())
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(Theme.textTertiary)
            }
            .padding(12)
            .background(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
        }
        .buttonStyle(.plain)
    }

    private func loadCounts() {
        Task.detached(priority: .utility) {
            let videos = PHFetchOptions()
            videos.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)

            let recs = PHFetchOptions()
            recs.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.video.rawValue,
                PHAssetMediaSubtype.videoScreenRecording.rawValue
            )

            let shorts = PHFetchOptions()
            shorts.predicate = NSPredicate(
                format: "mediaType == %d AND duration > 0 AND duration <= 3.0",
                PHAssetMediaType.video.rawValue
            )

            let shots = PHFetchOptions()
            shots.predicate = NSPredicate(
                format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                PHAssetMediaType.image.rawValue,
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )

            let result = SmartCleanupCounts(
                totalVideos: PHAsset.fetchAssets(with: videos).count,
                screenRecordings: PHAsset.fetchAssets(with: recs).count,
                shortVideos: PHAsset.fetchAssets(with: shorts).count,
                screenshots: PHAsset.fetchAssets(with: shots).count
            )

            await MainActor.run {
                self.counts = result
            }
        }
    }
}
