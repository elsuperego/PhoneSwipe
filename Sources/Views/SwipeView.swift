import AVKit
import Photos
import SwiftUI
import UIKit

struct SwipeView: View {
    @EnvironmentObject private var store: PhotoStore
    let onPreview: (PHAsset) -> Void

    @State private var dragOffset: CGSize = .zero
    @State private var cardImage: UIImage?
    @State private var cardMeta: AssetMeta?
    @State private var loadedAssetId: String = ""
    @State private var player: AVPlayer?
    @State private var isMuted: Bool = true
    @State private var loopObserver: NSObjectProtocol?
    @State private var cardZoomScale: CGFloat = 1.0
    @State private var resetZoomToken: Int = 0

    private let swipeThreshold: CGFloat = 95

    private var currentAsset: PHAsset? {
        store.asset(at: store.swipeIndex)
    }

    private var currentAssetId: String {
        currentAsset?.localIdentifier ?? ""
    }

    private var nextAsset: PHAsset? {
        store.asset(at: store.swipeIndex + 1)
    }

    private var progress: Double {
        guard store.itemCount > 0 else { return 0 }
        return min(1.0, Double(store.swipeIndex) / Double(store.itemCount))
    }

    var body: some View {
        VStack(spacing: 10) {
            // Progress bar + counter
            VStack(spacing: 5) {
                HStack {
                    Text("\(min(store.swipeIndex + 1, max(store.itemCount, 1)).formatted()) / \(store.itemCount.formatted())")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(store.sortOption.rawValue)
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.blue)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color(white: 0.16))
                            .frame(height: 4)
                        Capsule()
                            .fill(Color.blue)
                            .frame(width: geo.size.width * progress, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 16)

            if let asset = currentAsset {
                // Card stack
                ZStack {
                    if nextAsset != nil {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(Color(white: 0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(Color(white: 0.22), lineWidth: 1)
                            )
                            .scaleEffect(0.94)
                            .offset(y: 12)
                    }

                    swipeCard(for: asset)
                        .offset(x: dragOffset.width, y: dragOffset.height * 0.18)
                        .rotationEffect(.degrees(Double(dragOffset.width / 22)))
                        .gesture(
                            DragGesture(minimumDistance: 12)
                                .onChanged { value in
                                    guard cardZoomScale <= 1.03 else { return }
                                    dragOffset = value.translation
                                }
                                .onEnded { value in
                                    guard cardZoomScale <= 1.03 else { return }
                                    if value.translation.width < -swipeThreshold {
                                        completeSwipe(markForDelete: true)
                                    } else if value.translation.width > swipeThreshold {
                                        completeSwipe(markForDelete: false)
                                    } else {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                            dragOffset = .zero
                                        }
                                    }
                                }
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)

                // Action controls: Back/Undo, Delete, Keep, Preview/Play
                HStack(spacing: 22) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            dragOffset = .zero
                            store.undoLastSwipe()
                        }
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(store.canUndoSwipe ? .white : .gray)
                            .frame(width: 48, height: 48)
                            .background(Color(white: 0.15))
                            .overlay(Circle().stroke(Color(white: 0.28), lineWidth: 1))
                            .clipShape(Circle())
                    }
                    .disabled(!store.canUndoSwipe)
                    .accessibilityLabel("Kembali ke sebelumnya")

                    Button {
                        completeSwipe(markForDelete: true)
                    } label: {
                        Image(systemName: "trash.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.red)
                            .frame(width: 62, height: 62)
                            .background(Color.red.opacity(0.16))
                            .overlay(Circle().stroke(Color.red, lineWidth: 1.8))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Tandai hapus")

                    Button {
                        completeSwipe(markForDelete: false)
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.green)
                            .frame(width: 62, height: 62)
                            .background(Color.green.opacity(0.16))
                            .overlay(Circle().stroke(Color.green, lineWidth: 1.8))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Simpan")

                    Button {
                        stopVideo()
                        onPreview(asset)
                    } label: {
                        Image(systemName: asset.mediaType == .video ? "play.fill" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 48, height: 48)
                            .background(Color(white: 0.15))
                            .overlay(Circle().stroke(Color(white: 0.28), lineWidth: 1))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Preview penuh")
                }
                .padding(.top, 4)

                Text("← Geser kiri: hapus  ·  Geser kanan: simpan →")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.bottom, store.selectedIds.isEmpty ? 12 : 84)
            } else {
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 52))
                    .foregroundColor(.green)
                Text("Semua item di filter ini sudah direview!")
                    .font(.headline)
                    .foregroundColor(.white)
                Button("Kembali ke Awal") {
                    store.swipeIndex = 0
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
                Spacer()
            }
        }
        .onChange(of: currentAssetId) { _ in
            loadCurrentAsset()
        }
        .onChange(of: store.isIndexing) { indexing in
            if !indexing {
                loadCurrentAsset()
            }
        }
        .onAppear(perform: loadCurrentAsset)
        .onDisappear(perform: stopVideo)
    }

    private func swipeCard(for asset: PHAsset) -> some View {
        let isVideo = asset.mediaType == .video
        let isRec = asset.mediaSubtypes.contains(.videoScreenRecording)
        let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)
        let deleteOpacity = min(1.0, max(0.0, Double(-dragOffset.width / swipeThreshold)))
        let keepOpacity = min(1.0, max(0.0, Double(dragOffset.width / swipeThreshold)))

        return ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(white: 0.1))

            if isVideo, let player, loadedAssetId == asset.localIdentifier {
                VideoPlayer(player: player)
                    .disabled(true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .onTapGesture {
                        stopVideo()
                        onPreview(asset)
                    }
            } else if let cardImage, loadedAssetId == asset.localIdentifier {
                ZoomableImageView(
                    image: cardImage,
                    maxZoomScale: 5.0,
                    resetToken: resetZoomToken,
                    onSingleTap: {
                        if cardZoomScale <= 1.03 {
                            stopVideo()
                            onPreview(asset)
                        }
                    },
                    onZoomChange: { scale in
                        cardZoomScale = scale
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20))
            } else {
                ProgressView()
                    .tint(.white)
            }

            // Zoom badge & quick reset when zoomed directly in Swipe card
            if !isVideo && cardZoomScale > 1.05 {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            resetZoomToken += 1
                        } label: {
                            Text(String(format: "%.1f× · Reset", cardZoomScale))
                                .font(.caption2.weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.black.opacity(0.72))
                                .clipShape(Capsule())
                        }
                        .padding(12)
                    }
                    Spacer()
                }
            }

            // Mute/Unmute toggle for autoplaying video
            if isVideo {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            isMuted.toggle()
                            player?.isMuted = isMuted
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .padding(9)
                                .background(Color.black.opacity(0.6))
                                .clipShape(Circle())
                        }
                        .padding(12)
                    }
                    Spacer()
                }
            }

            // Swipe Stamps
            VStack {
                HStack {
                    Text("SIMPAN")
                        .font(.title3.weight(.heavy))
                        .foregroundColor(.green)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.45))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.green, lineWidth: 2.5))
                        .rotationEffect(.degrees(-12))
                        .opacity(keepOpacity)

                    Spacer()

                    Text("HAPUS")
                        .font(.title3.weight(.heavy))
                        .foregroundColor(.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.45))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.red, lineWidth: 2.5))
                        .rotationEffect(.degrees(12))
                        .opacity(deleteOpacity)
                }
                .padding(18)

                Spacer()

                // Metadata strip at bottom of card
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if isRec {
                            badge("REC", color: .red)
                        } else if isScreenshot {
                            badge("SCREENSHOT", color: .orange)
                        } else if isVideo {
                            badge("VIDEO · \(MediaFormatters.duration(asset.duration))", color: .blue)
                        }
                        if let meta = cardMeta, meta.size > 0 {
                            badge(MediaFormatters.bytes(meta.size), color: Color(white: 0.3))
                        }
                        Spacer()
                        if store.isSelected(asset) {
                            badge("DITANDAI HAPUS", color: .red)
                        }
                    }

                    if let name = cardMeta?.name, !name.isEmpty {
                        Text(name)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }

                    Text("\(MediaFormatters.date(asset.creationDate)) · \(asset.pixelWidth)×\(asset.pixelHeight)")
                        .font(.caption2)
                        .foregroundColor(Color(white: 0.8))
                }
                .padding(12)
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.82)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(
                    deleteOpacity > 0.1
                        ? Color.red.opacity(deleteOpacity)
                        : (keepOpacity > 0.1 ? Color.green.opacity(keepOpacity) : Color(white: 0.22)),
                    lineWidth: (deleteOpacity > 0.1 || keepOpacity > 0.1) ? 2.5 : 1
                )
        )
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.88))
            .clipShape(Capsule())
    }

    private func completeSwipe(markForDelete: Bool) {
        let generator = UIImpactFeedbackGenerator(style: markForDelete ? .medium : .light)
        generator.impactOccurred()

        stopVideo()
        let targetX: CGFloat = markForDelete ? -460 : 460
        withAnimation(.easeIn(duration: 0.2)) {
            dragOffset = CGSize(width: targetX, height: 24)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19) {
            store.recordSwipeDecision(markForDelete: markForDelete)
            dragOffset = .zero
        }
    }

    private func stopVideo() {
        if let loopObserver {
            NotificationCenter.default.removeObserver(loopObserver)
            self.loopObserver = nil
        }
        player?.pause()
        player = nil
    }

    private func loadCurrentAsset() {
        stopVideo()
        cardZoomScale = 1.0
        resetZoomToken += 1
        guard let asset = currentAsset else {
            cardImage = nil
            cardMeta = nil
            loadedAssetId = ""
            return
        }
        let targetId = asset.localIdentifier
        loadedAssetId = targetId
        cardImage = nil
        cardMeta = store.cachedMetadata(for: asset)

        store.loadMetadata(for: asset) { meta in
            if self.loadedAssetId == targetId {
                self.cardMeta = meta
            }
        }

        // Always load poster/image first for instant visual feedback
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        let side = max(UIScreen.main.bounds.width, UIScreen.main.bounds.height) * 0.9 * UIScreen.main.scale
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: side, height: side),
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            DispatchQueue.main.async {
                if self.loadedAssetId == targetId, let image {
                    self.cardImage = image
                }
            }
        }

        // Autoplay muted video inside swipe card
        if asset.mediaType == .video {
            let videoOpts = PHVideoRequestOptions()
            videoOpts.isNetworkAccessAllowed = true
            videoOpts.deliveryMode = .automatic
            PHImageManager.default().requestPlayerItem(forVideo: asset, options: videoOpts) { item, _ in
                DispatchQueue.main.async {
                    guard self.loadedAssetId == targetId, let item else { return }
                    let avPlayer = AVPlayer(playerItem: item)
                    avPlayer.isMuted = self.isMuted
                    self.player = avPlayer
                    self.loopObserver = NotificationCenter.default.addObserver(
                        forName: .AVPlayerItemDidPlayToEndTime,
                        object: item,
                        queue: .main
                    ) { _ in
                        avPlayer.seek(to: .zero)
                        avPlayer.play()
                    }
                    avPlayer.play()
                }
            }
        }
    }
}
