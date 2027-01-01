import Photos
import SwiftUI
import UIKit

struct VideoCompressView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    let asset: PHAsset?
    @State private var preset: CompressPreset = .p1080
    @State private var deleteOriginal = true
    @State private var isCompressing = false
    @State private var progress: Double = 0
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    @State private var result: CompressResult?
    @State private var originalSize: Int64 = 0

    // When opened without a single asset (from Bersih hub), show biggest videos list
    @State private var largeVideos: [(asset: PHAsset, size: Int64)] = []
    @State private var selectedVideo: PHAsset?
    @State private var isLoadingList = false

    private var targetAsset: PHAsset? {
        asset ?? selectedVideo
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if let target = targetAsset {
                    singleCompressView(for: target)
                } else {
                    largeVideosListView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Kompres Video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(selectedVideo != nil && asset == nil ? "Kembali" : "Tutup") {
                        if selectedVideo != nil && asset == nil && !isCompressing {
                            selectedVideo = nil
                            result = nil
                            errorMessage = nil
                        } else {
                            dismiss()
                        }
                    }
                }
            }
        }
        .onAppear {
            if let asset {
                store.loadMetadata(for: asset) { meta in
                    self.originalSize = meta.size
                }
            } else {
                loadLargeVideos()
            }
        }
    }

    private func singleCompressView(for video: PHAsset) -> some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Kecilkan video tanpa hapus kenangan")
                    .font(.headline)
                    .foregroundColor(.white)
                Text("Ukuran asli: \(MediaFormatters.bytes(originalSize)) · Durasi: \(MediaFormatters.duration(video.duration)) · \(video.pixelWidth)×\(video.pixelHeight)")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 0.75))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))

            Picker("Target Resolusi", selection: $preset) {
                ForEach(CompressPreset.allCases) { p in
                    Text(p.rawValue).tag(p)
                }
            }
            .pickerStyle(.segmented)
            .disabled(isCompressing)

            Text(preset.hint)
                .font(.caption)
                .foregroundColor(Theme.textSecondary)

            Toggle("Pindahkan video asli ke Recently Deleted setelah berhasil", isOn: $deleteOriginal)
                .font(.caption.weight(.medium))
                .tint(Theme.keep)
                .disabled(isCompressing)
                .padding(12)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: 12))

            if isCompressing {
                VStack(spacing: 8) {
                    ProgressView(value: progress)
                        .tint(.white)
                    Text("Mengompres video… \(Int((progress * 100).rounded()))% (offline)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                }
                .padding(14)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if let result {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 32, weight: .light))
                        .foregroundColor(Theme.keep)
                    Text("Hemat \(MediaFormatters.bytes(result.savedBytes))")
                        .font(.title3.bold().monospacedDigit())
                        .foregroundColor(.white)
                    Text("\(MediaFormatters.bytes(result.originalBytes)) → \(MediaFormatters.bytes(result.newBytes))")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(16)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.keep.opacity(0.45), lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(Theme.destructive)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Theme.destructive.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            Spacer()

            if result == nil {
                Button {
                    startCompress(video)
                } label: {
                    Text(isCompressing ? "Memproses…" : "Mulai Kompres (\(preset.rawValue))")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(isCompressing ? Theme.surfaceElevated : Color(white: 0.94))
                        .foregroundColor(isCompressing ? Theme.textSecondary : .black)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(PressableScaleStyle())
                .disabled(isCompressing)
            } else {
                Button("Selesai") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color(white: 0.94))
                    .foregroundColor(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(14)
    }

    private var largeVideosListView: some View {
        VStack(spacing: 10) {
            if isLoadingList {
                Spacer()
                ProgressView().tint(.white)
                Text("Mencari video terbesar…")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
                Spacer()
            } else if largeVideos.isEmpty {
                Spacer()
                Text("Tidak ada video besar ditemukan")
                    .font(.headline)
                    .foregroundColor(.white)
                Spacer()
            } else {
                List {
                    ForEach(largeVideos, id: \.asset.localIdentifier) { item in
                        Button {
                            selectedVideo = item.asset
                            originalSize = item.size
                            result = nil
                            errorMessage = nil
                        } label: {
                            HStack(spacing: 12) {
                                VideoRowThumb(asset: item.asset)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(MediaFormatters.bytes(item.size))
                                        .font(.subheadline.bold().monospacedDigit())
                                        .foregroundColor(.white)
                                    Text("\(MediaFormatters.duration(item.asset.duration)) · \(item.asset.pixelWidth)×\(item.asset.pixelHeight) · \(MediaFormatters.date(item.asset.creationDate))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundColor(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundColor(Theme.textTertiary)
                            }
                        }
                        .listRowBackground(Theme.surface)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private func loadLargeVideos() {
        isLoadingList = true
        Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            let fetched = PHAsset.fetchAssets(with: options)
            var list: [(asset: PHAsset, size: Int64)] = []
            fetched.enumerateObjects { a, _, _ in
                let sz = MediaFormatters.fileSize(for: a)
                if sz >= 15 * 1024 * 1024 {
                    list.append((a, sz))
                }
            }
            list.sort { $0.size > $1.size }
            let top = Array(list.prefix(60))
            await MainActor.run {
                self.largeVideos = top
                self.isLoadingList = false
            }
        }
    }

    private func startCompress(_ video: PHAsset) {
        isCompressing = true
        progress = 0
        errorMessage = nil
        Task {
            do {
                let res = try await VideoCompressService.compress(
                    asset: video,
                    preset: preset,
                    deleteOriginal: deleteOriginal
                ) { p in
                    self.progress = p
                }
                await MainActor.run {
                    self.isCompressing = false
                    self.result = res
                    store.totalBytesFreed += res.savedBytes
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            } catch {
                await MainActor.run {
                    self.isCompressing = false
                    self.errorMessage = error.localizedDescription
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        }
    }
}

private struct VideoRowThumb: View {
    @EnvironmentObject private var store: PhotoStore
    let asset: PHAsset
    @State private var img: UIImage?

    var body: some View {
        ZStack {
            Theme.surfaceElevated
            if let img {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .onAppear {
            _ = store.requestThumbnail(for: asset, targetSize: CGSize(width: 120, height: 120)) { image in
                DispatchQueue.main.async { self.img = image }
            }
        }
    }
}
