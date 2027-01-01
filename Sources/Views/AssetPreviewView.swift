import AVKit
import Photos
import SwiftUI
import UIKit

struct AssetPreviewView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    let asset: PHAsset

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var fileSizeBytes: Int64 = 0
    @State private var fileName: String = ""
    @State private var isLoading = true

    private var isVideo: Bool { asset.mediaType == .video }
    private var isScreenRecording: Bool {
        asset.mediaSubtypes.contains(.videoScreenRecording)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Media stage
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Color(white: 0.08))

                    if isVideo {
                        if let player {
                            VideoPlayer(player: player)
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        } else if isLoading {
                            ProgressView()
                                .tint(.white)
                        }
                    } else if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else if isLoading {
                        ProgressView()
                            .tint(.white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)

                if !fileName.isEmpty {
                    Text(fileName)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                }

                // Metadata grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metaCard(title: "Ukuran", value: MediaFormatters.bytes(fileSizeBytes))
                    metaCard(
                        title: isVideo ? "Durasi" : "Tipe",
                        value: isVideo
                            ? MediaFormatters.duration(asset.duration)
                            : (isScreenRecording ? "Screen Rec" : "Foto")
                    )
                    metaCard(title: "Resolusi", value: "\(asset.pixelWidth) × \(asset.pixelHeight)")
                    metaCard(title: "Tanggal", value: MediaFormatters.date(asset.creationDate))
                }
                .padding(.horizontal, 12)

                // Actions
                HStack(spacing: 10) {
                    Button {
                        store.markSelected(asset, selected: false)
                        dismiss()
                    } label: {
                        Text("Simpan")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(.green)
                            .background(Color(white: 0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.green.opacity(0.8), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        store.markSelected(asset, selected: true)
                        dismiss()
                    } label: {
                        Text("Tandai Hapus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(.white)
                            .background(Color.red)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(isScreenRecording ? "Screen Recording" : (isVideo ? "Preview Video" : "Preview Foto"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                            Text("Kembali")
                        }
                    }
                }
            }
        }
        .onAppear(perform: loadMedia)
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private func metaCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(white: 0.11))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func loadMedia() {
        store.loadMetadata(for: asset) { meta in
            self.fileSizeBytes = meta.size
            self.fileName = meta.name
        }

        if isVideo {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .automatic
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
                DispatchQueue.main.async {
                    self.isLoading = false
                    if let item {
                        let avPlayer = AVPlayer(playerItem: item)
                        self.player = avPlayer
                        avPlayer.play()
                    }
                }
            }
        } else {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            let maxSide = max(UIScreen.main.bounds.width, UIScreen.main.bounds.height) * UIScreen.main.scale
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: CGSize(width: maxSide, height: maxSide),
                contentMode: .aspectFit,
                options: options
            ) { img, _ in
                DispatchQueue.main.async {
                    self.isLoading = false
                    self.image = img
                }
            }
        }
    }
}
