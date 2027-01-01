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

    let onApplyPreset: (MediaFilter, SortOption, AppMode, Bool) -> Void
    let onOpenSimilar: () -> Void
    let onOpenBlur: () -> Void

    @State private var counts = SmartCleanupCounts()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bingung mulai dari mana?")
                            .font(.headline)
                            .foregroundColor(.white)
                        Text("Pilih kategori paling gampang & hemat banyak storage dulu, jadi gak pusing lihat \(store.itemCount.formatted()) item sekaligus.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(white: 0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    sectionHeader("Paling Cepat Hemat Storage")

                    actionCard(
                        icon: "externaldrive.fill.badge.plus",
                        color: .red,
                        title: "Video Terbesar",
                        subtitle: "\(counts.totalVideos.formatted()) video · Urut dari ukuran paling besar",
                        badge: "Hemat GB"
                    ) {
                        onApplyPreset(.videos, .largestSize, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "record.circle",
                        color: .pink,
                        title: "Screen Recording",
                        subtitle: "\(counts.screenRecordings.formatted()) rekaman layar · Biasanya banyak yang gak kepake",
                        badge: "Cepat"
                    ) {
                        onApplyPreset(.screenRecordings, .largestSize, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "bolt.circle.fill",
                        color: .yellow,
                        title: "Video Kepencet (< 3 dtk)",
                        subtitle: "\(counts.shortVideos.formatted()) klip pendek · Beresin dalam 1 menit",
                        badge: "Ringan"
                    ) {
                        onApplyPreset(.shortVideos, .newest, .grid, false)
                        dismiss()
                    }

                    actionCard(
                        icon: "rectangle.dashed",
                        color: .orange,
                        title: "Screenshot Lama",
                        subtitle: "\(counts.screenshots.formatted()) screenshot · Urut dari paling lama (struk/chat lama)",
                        badge: "Gampang"
                    ) {
                        onApplyPreset(.screenshots, .oldest, .grid, false)
                        dismiss()
                    }

                    sectionHeader("Deteksi Otomatis (Offline)")

                    actionCard(
                        icon: "square.on.square.dashed",
                        color: .blue,
                        title: "Foto Mirip & Duplikat",
                        subtitle: "Vision Revision-1 + filter rasio · tampil % kemiripan",
                        badge: "Akurat"
                    ) {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            onOpenSimilar()
                        }
                    }

                    actionCard(
                        icon: "camera.metering.none",
                        color: .purple,
                        title: "Foto Blur / Goyang",
                        subtitle: "Cari foto paling kabur buat dihapus massal",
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
                        color: .green,
                        title: "Mode Fokus Swipe (Baru)",
                        subtitle: "Hanya tampilkan item yang belum pernah direview",
                        badge: "Harian"
                    ) {
                        onApplyPreset(.all, .newest, .swipe, true)
                        dismiss()
                    }
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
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
            .foregroundColor(.secondary)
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
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(color)
                    .frame(width: 40, height: 40)
                    .background(color.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 11))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                        Text(badge)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.22))
                            .foregroundColor(color)
                            .clipShape(Capsule())
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(Color(white: 0.45))
            }
            .padding(12)
            .background(Color(white: 0.1))
            .clipShape(RoundedRectangle(cornerRadius: 14))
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
