import AVKit
import Photos
import SwiftUI
import UIKit

struct AssetPreviewView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    @State var currentAsset: PHAsset
    var allowNavigation: Bool = true

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var playbackRate: Float = 1.0
    @State private var fileSizeBytes: Int64 = 0
    @State private var fileName: String = ""
    @State private var isFavorite: Bool = false
    @State private var isLoading = true
    @State private var zoomScale: CGFloat = 1.0
    @State private var resetZoomToken: Int = 0
    @State private var currentIndex: Int?
    @State private var showCompressSheet = false

    init(asset: PHAsset, allowNavigation: Bool = true) {
        _currentAsset = State(initialValue: asset)
        self.allowNavigation = allowNavigation
    }

    private var isVideo: Bool { currentAsset.mediaType == .video }
    private var isScreenRecording: Bool {
        currentAsset.mediaSubtypes.contains(.videoScreenRecording)
    }

    private var canGoPrev: Bool {
        guard let idx = currentIndex else { return false }
        return idx > 0
    }

    private var canGoNext: Bool {
        guard let idx = currentIndex else { return false }
        return idx + 1 < store.itemCount
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Media stage
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.radiusCard)
                        .fill(Theme.surface)

                    if isVideo {
                        if let player {
                            VideoPlayer(player: player)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
                        } else if isLoading {
                            ProgressView().tint(.white)
                        }
                    } else if let image {
                        ZoomableImageView(
                            image: image,
                            maxZoomScale: 5.0,
                            resetToken: resetZoomToken,
                            onZoomChange: { scale in
                                zoomScale = scale
                            }
                        )
                        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
                    } else if isLoading {
                        ProgressView().tint(.white)
                    }

                    // Overlay controls (zoom badge / playback speed / prev-next)
                    VStack {
                        HStack {
                            if isVideo && player != nil {
                                HStack(spacing: 6) {
                                    Button {
                                        cycleSpeed()
                                    } label: {
                                        Text(speedLabel)
                                            .font(.caption2.weight(.bold).monospacedDigit())
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(Color.black.opacity(0.68))
                                            .overlay(Capsule().stroke(Theme.hairlineStrong, lineWidth: 1))
                                            .clipShape(Capsule())
                                    }

                                    Button {
                                        stopVideo()
                                        showCompressSheet = true
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                                .font(.system(size: 9, weight: .bold))
                                            Text("Kompres")
                                                .font(.caption2.weight(.bold))
                                        }
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(Color.black.opacity(0.68))
                                        .overlay(Capsule().stroke(Theme.hairlineStrong, lineWidth: 1))
                                        .clipShape(Capsule())
                                    }
                                }
                                .padding(10)
                            }
                            Spacer()
                            if !isVideo && zoomScale > 1.05 {
                                Text(String(format: "%.1f×", zoomScale))
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.7))
                                    .clipShape(Capsule())
                                    .padding(10)
                                    .transition(.opacity)
                            }
                        }
                        Spacer()
                    }

                    // Subtle side nav chevrons for fast browsing without closing Preview
                    if allowNavigation && currentIndex != nil && zoomScale <= 1.05 {
                        HStack {
                            if canGoPrev {
                                Button { navigate(delta: -1) } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.white)
                                        .frame(width: 32, height: 48)
                                        .background(Color.black.opacity(0.45))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .padding(.leading, 8)
                            }
                            Spacer()
                            if canGoNext {
                                Button { navigate(delta: 1) } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(.white)
                                        .frame(width: 32, height: 48)
                                        .background(Color.black.opacity(0.45))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .padding(.trailing, 8)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.radiusCard)
                        .stroke(Theme.hairline, lineWidth: 1)
                        .padding(.horizontal, 12)
                        .allowsHitTesting(false)
                )

                if !fileName.isEmpty {
                    Text(fileName)
                        .font(.caption.weight(.medium))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                }

                // Metadata grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metaCard(title: "Ukuran", value: MediaFormatters.bytes(fileSizeBytes))
                    metaCard(
                        title: isVideo ? "Durasi" : "Tipe",
                        value: isVideo
                            ? MediaFormatters.duration(currentAsset.duration)
                            : (isScreenRecording ? "Screen Rec" : "Foto")
                    )
                    metaCard(title: "Resolusi", value: "\(currentAsset.pixelWidth) × \(currentAsset.pixelHeight)")
                    metaCard(title: "Tanggal", value: MediaFormatters.date(currentAsset.creationDate))
                }
                .padding(.horizontal, 12)

                // Actions
                HStack(spacing: 10) {
                    Button {
                        store.markSelected(currentAsset, selected: false)
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        if allowNavigation && canGoNext {
                            navigate(delta: 1)
                        } else {
                            dismiss()
                        }
                    } label: {
                        Text(allowNavigation && canGoNext ? "Simpan ›" : "Simpan")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(Theme.keep)
                            .background(Theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: Theme.radiusSheet)
                                    .stroke(Theme.keep.opacity(0.65), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                    }

                    Button {
                        store.markSelected(currentAsset, selected: true)
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        if allowNavigation && canGoNext {
                            navigate(delta: 1)
                        } else {
                            dismiss()
                        }
                    } label: {
                        Text(allowNavigation && canGoNext ? "Hapus ›" : "Tandai Hapus")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundColor(.white)
                            .background(Theme.destructive)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle(navigationTitleText)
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
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        if !isVideo && zoomScale > 1.05 {
                            Button("Reset") {
                                resetZoomToken += 1
                            }
                        }
                        Button {
                            store.toggleFavorite(for: currentAsset) { ok in
                                if ok { isFavorite.toggle() }
                            }
                        } label: {
                            Image(systemName: isFavorite ? "heart.fill" : "heart")
                                .foregroundColor(isFavorite ? Theme.caution : .white)
                        }
                        .accessibilityLabel("Favorit")
                    }
                }
            }
        }
        .onAppear {
            if allowNavigation {
                currentIndex = store.position(of: currentAsset.localIdentifier)
            }
            loadMedia()
        }
        .onDisappear(perform: stopVideo)
        .sheet(isPresented: $showCompressSheet) {
            VideoCompressView(asset: currentAsset)
                .environmentObject(store)
        }
    }

    private var navigationTitleText: String {
        if allowNavigation, let idx = currentIndex {
            return "\(idx + 1) / \(store.itemCount.formatted())"
        }
        return isScreenRecording ? "Screen Recording" : (isVideo ? "Preview Video" : "Preview Foto")
    }

    private var speedLabel: String {
        if playbackRate == 1.0 { return "1×" }
        if playbackRate == 1.5 { return "1.5×" }
        return "2×"
    }

    private func cycleSpeed() {
        let next: Float
        if playbackRate == 1.0 {
            next = 1.5
        } else if playbackRate == 1.5 {
            next = 2.0
        } else {
            next = 1.0
        }
        playbackRate = next
        player?.rate = next
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func navigate(delta: Int) {
        guard let idx = currentIndex else { return }
        let nextIdx = idx + delta
        guard let nextAsset = store.asset(at: nextIdx) else { return }
        stopVideo()
        zoomScale = 1.0
        resetZoomToken += 1
        currentIndex = nextIdx
        withAnimation(Theme.softEase) {
            currentAsset = nextAsset
        }
        loadMedia()
    }

    private func stopVideo() {
        player?.pause()
        player = nil
    }

    private func metaCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundColor(Theme.textSecondary)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func loadMedia() {
        let targetId = currentAsset.localIdentifier
        isFavorite = currentAsset.isFavorite
        isLoading = true
        image = nil
        playbackRate = 1.0

        store.loadMetadata(for: currentAsset) { meta in
            if self.currentAsset.localIdentifier == targetId {
                self.fileSizeBytes = meta.size
                self.fileName = meta.name
            }
        }

        if isVideo {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .automatic
            PHImageManager.default().requestPlayerItem(forVideo: currentAsset, options: options) { item, _ in
                DispatchQueue.main.async {
                    guard self.currentAsset.localIdentifier == targetId else { return }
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
                for: currentAsset,
                targetSize: CGSize(width: maxSide, height: maxSide),
                contentMode: .aspectFit,
                options: options
            ) { img, _ in
                DispatchQueue.main.async {
                    guard self.currentAsset.localIdentifier == targetId else { return }
                    self.isLoading = false
                    self.image = img
                }
            }
        }
    }
}
