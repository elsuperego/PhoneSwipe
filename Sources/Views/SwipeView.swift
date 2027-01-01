import AVKit
import Photos
import SwiftUI
import UIKit

struct SwipeView: View {
    @EnvironmentObject private var store: PhotoStore
    let onPreview: (PHAsset) -> Void
    var onOpenBasket: (() -> Void)?

    @State private var dragOffset: CGSize = .zero
    @State private var cardImage: UIImage?
    @State private var nextCardImage: UIImage?
    @State private var nextLoadedAssetId: String = ""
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
        let deleteOpacity = min(1.0, max(0.0, Double(-dragOffset.width / swipeThreshold)))
        let keepOpacity = min(1.0, max(0.0, Double(dragOffset.width / swipeThreshold)))

        return ZStack {
            // Subtle directional edge tint reacting to drag intent
            if deleteOpacity > 0.02 {
                LinearGradient(
                    colors: [Theme.destructive.opacity(0.24 * deleteOpacity), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            } else if keepOpacity > 0.02 {
                LinearGradient(
                    colors: [.clear, Theme.keep.opacity(0.24 * keepOpacity)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }

            VStack(spacing: 10) {
                // Ultra-slim 1.5px progress line (counter lives cleanly in header)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color(white: 0.14))
                            .frame(height: 1.5)
                        Rectangle()
                            .fill(Color.white.opacity(0.85))
                            .frame(width: geo.size.width * progress, height: 1.5)
                            .animation(Theme.softEase, value: progress)
                    }
                }
                .frame(height: 1.5)
                .padding(.horizontal, 14)

                // Optional active session chip (hidden in free/unlimited swipe mode)
                if let target = store.sessionTarget {
                    HStack(spacing: 8) {
                        Text("Sesi \(min(store.sessionReviewedCount, target))/\(target)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundColor(.white)
                        Text("· \(store.sessionDeletedCount) ditandai")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Button {
                            store.endSession()
                        } label: {
                            HStack(spacing: 3) {
                                Text("Bebas")
                                Image(systemName: "xmark")
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(Theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.hairline, lineWidth: 0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 14)
                }

                // Batch reminder toast every 25 marked items
                if store.showBatchReminder {
                    HStack(spacing: 8) {
                        Image(systemName: "trash.circle.fill")
                            .foregroundColor(Theme.destructive)
                        Text("\(store.selectedIds.count) item siap dihapus (~\(MediaFormatters.bytes(store.selectedTotalBytes)))")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Button("Cek") {
                            store.showBatchReminder = false
                            onOpenBasket?()
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.accent)
                        Button {
                            withAnimation(Theme.snappy) {
                                store.showBatchReminder = false
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Theme.surfaceElevated)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.destructive.opacity(0.45), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let asset = currentAsset {
                    // Card stack strictly bounded by GeometryReader so tall/wide photos & videos
                    // NEVER push the header or bottom bar off-screen.
                    GeometryReader { cardGeo in
                        let cardW = cardGeo.size.width
                        let cardH = cardGeo.size.height

                        ZStack {
                            if nextAsset != nil {
                                let dragProgress = min(1.0, abs(dragOffset.width) / (swipeThreshold * 1.15))
                                let blurRadius: CGFloat = 10.0 * (1.0 - dragProgress)
                                ZStack {
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill(Theme.surface)
                                    if let nextCardImage {
                                        Image(uiImage: nextCardImage)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: cardW, height: cardH)
                                            .clipped()
                                            .blur(radius: blurRadius)
                                            .opacity(0.68 + (0.32 * Double(dragProgress)))
                                    }
                                }
                                .frame(width: cardW, height: cardH)
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20)
                                        .stroke(Theme.hairline, lineWidth: 1)
                                )
                                .scaleEffect(0.94 + (0.06 * dragProgress))
                                .offset(y: 12 - (12 * dragProgress))
                            }

                            swipeCard(for: asset, deleteOpacity: deleteOpacity, keepOpacity: keepOpacity)
                                .frame(width: cardW, height: cardH)
                                .offset(x: dragOffset.width, y: dragOffset.height * 0.14)
                                .rotationEffect(.degrees(Double(dragOffset.width / 18)))
                                .simultaneousGesture(
                                    DragGesture(minimumDistance: 6)
                                        .onChanged { value in
                                            guard cardZoomScale <= 1.03 else { return }
                                            var transaction = Transaction()
                                            transaction.disablesAnimations = true
                                            withTransaction(transaction) {
                                                dragOffset = value.translation
                                            }
                                        }
                                        .onEnded { value in
                                            guard cardZoomScale <= 1.03 else { return }
                                            if value.translation.width < -swipeThreshold {
                                                completeSwipe(markForDelete: true)
                                            } else if value.translation.width > swipeThreshold {
                                                completeSwipe(markForDelete: false)
                                            } else {
                                                withAnimation(Theme.spring) {
                                                    dragOffset = .zero
                                                }
                                            }
                                        }
                                )
                        }
                        .frame(width: cardW, height: cardH)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)

                    // Action bar: Undo, Delete, Skip, Keep, Preview
                    HStack(spacing: 14) {
                        circleAction(
                            icon: "arrow.uturn.backward",
                            size: 44,
                            color: store.canUndoSwipe ? .white : Theme.textTertiary,
                            fill: Theme.surfaceElevated,
                            stroke: Theme.hairlineStrong,
                            disabled: !store.canUndoSwipe
                        ) {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(Theme.spring) {
                                dragOffset = .zero
                                store.undoLastSwipe()
                            }
                        }

                        circleAction(
                            icon: "trash",
                            size: 58,
                            color: Theme.destructive,
                            fill: Theme.destructive.opacity(0.12),
                            stroke: Theme.destructive.opacity(0.8),
                            iconSize: 21
                        ) {
                            completeSwipe(markForDelete: true)
                        }

                        circleAction(
                            icon: "forward",
                            size: 42,
                            color: Theme.textSecondary,
                            fill: Color.clear,
                            stroke: Theme.hairlineStrong,
                            iconSize: 13
                        ) {
                            skipCard()
                        }

                        circleAction(
                            icon: "checkmark",
                            size: 58,
                            color: Theme.keep,
                            fill: Theme.keep.opacity(0.12),
                            stroke: Theme.keep.opacity(0.8),
                            iconSize: 21
                        ) {
                            completeSwipe(markForDelete: false)
                        }

                        circleAction(
                            icon: asset.mediaType == .video ? "play" : "arrow.up.left.and.arrow.down.right",
                            size: 44,
                            color: .white,
                            fill: Color.clear,
                            stroke: Theme.hairlineStrong
                        ) {
                            stopVideo()
                            onPreview(asset)
                        }
                    }
                    .padding(.top, 2)

                    Text("← Hapus  ·  Tengah: Skip  ·  Simpan →")
                        .font(.caption2)
                        .foregroundColor(Theme.textTertiary)
                        .padding(.bottom, 6)
                } else {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 52))
                        .foregroundColor(Theme.keep)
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
        .alert("Sesi \(store.sessionTarget ?? 30) Item Selesai", isPresented: $store.showSessionComplete) {
            Button("Lanjut 30 Lagi") {
                store.startSession(target: 30)
            }
            if !store.selectedIds.isEmpty {
                Button("Cek Keranjang (\(store.selectedIds.count))") {
                    store.endSession()
                    onOpenBasket?()
                }
            }
            Button("Swipe Bebas", role: .cancel) {
                store.endSession()
            }
        } message: {
            Text("Bagus! Kamu baru menandai \(store.sessionDeletedCount) item untuk dihapus di sesi ini. Lanjut santai atau istirahat dulu.")
        }
    }

    private func circleAction(
        icon: String,
        size: CGFloat,
        color: Color,
        fill: Color,
        stroke: Color,
        iconSize: CGFloat = 16,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .bold))
                .foregroundColor(color)
                .frame(width: size, height: size)
                .background(fill)
                .overlay(Circle().stroke(stroke, lineWidth: size >= 54 ? 1.7 : 1))
                .clipShape(Circle())
        }
        .disabled(disabled)
        .buttonStyle(PressableScaleStyle())
    }

    private func swipeCard(for asset: PHAsset, deleteOpacity: Double, keepOpacity: Double) -> some View {
        let isVideo = asset.mediaType == .video
        let isRec = asset.mediaSubtypes.contains(.videoScreenRecording)
        let isScreenshot = asset.mediaSubtypes.contains(.photoScreenshot)

        return ZStack {
            RoundedRectangle(cornerRadius: 20)
                .fill(Theme.surface)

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
                ProgressView().tint(.white)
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
                            Image(systemName: isMuted ? "speaker.slash" : "speaker.wave.2")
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

            // Zoom badge & reset
            if !isVideo && cardZoomScale > 1.05 {
                VStack {
                    HStack {
                        Spacer()
                        Button {
                            resetZoomToken += 1
                        } label: {
                            Text(String(format: "%.1f× · Reset", cardZoomScale))
                                .font(.caption2.weight(.bold).monospacedDigit())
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

            // Swipe Stamps
            VStack {
                HStack {
                    Text("SIMPAN")
                        .font(.title3.weight(.heavy))
                        .foregroundColor(Theme.keep)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.45))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.keep, lineWidth: 2.5))
                        .rotationEffect(.degrees(-12))
                        .opacity(keepOpacity)

                    Spacer()

                    Text("HAPUS")
                        .font(.title3.weight(.heavy))
                        .foregroundColor(Theme.destructive)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.45))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.destructive, lineWidth: 2.5))
                        .rotationEffect(.degrees(12))
                        .opacity(deleteOpacity)
                }
                .padding(18)

                Spacer()

                // Metadata strip at bottom of card
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if asset.isFavorite {
                            badge("FAVORIT", color: Theme.caution)
                        }
                        if isRec {
                            badge("REC", color: Theme.destructive)
                        } else if isScreenshot {
                            badge("SCREENSHOT", color: Theme.caution)
                        } else if isVideo {
                            badge("VIDEO · \(MediaFormatters.duration(asset.duration))", color: Theme.accent)
                        }
                        if let meta = cardMeta, meta.size > 0 {
                            badge(MediaFormatters.bytes(meta.size), color: Color(white: 0.28))
                        }
                        Spacer()
                        if store.isSelected(asset) {
                            badge("DITANDAI", color: Theme.destructive)
                        }
                    }

                    if let name = cardMeta?.name, !name.isEmpty {
                        Text(name)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }

                    Text("\(MediaFormatters.date(asset.creationDate)) · \(asset.pixelWidth)×\(asset.pixelHeight)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(Color(white: 0.78))
                }
                .padding(12)
                .background(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.84)],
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
                        ? Theme.destructive.opacity(deleteOpacity)
                        : (keepOpacity > 0.1 ? Theme.keep.opacity(keepOpacity) : Theme.hairlineStrong),
                    lineWidth: (deleteOpacity > 0.1 || keepOpacity > 0.1) ? 2.5 : 1
                )
        )
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.88))
            .clipShape(Capsule())
    }

    private func skipCard() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        stopVideo()
        withAnimation(Theme.softEase) {
            dragOffset = CGSize(width: 0, height: -380)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            store.skipCurrentSwipe()
            dragOffset = .zero
        }
    }

    private func completeSwipe(markForDelete: Bool) {
        UIImpactFeedbackGenerator(style: markForDelete ? .medium : .light).impactOccurred()
        stopVideo()
        let targetX: CGFloat = markForDelete ? -460 : 460
        withAnimation(.easeIn(duration: 0.19)) {
            dragOffset = CGSize(width: targetX, height: 20)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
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

        // Promote preloaded next image instantly for zero-flash transition!
        if nextLoadedAssetId == targetId, let preloaded = nextCardImage {
            cardImage = preloaded
        } else {
            cardImage = nil
        }

        cardMeta = store.cachedMetadata(for: asset)
        store.loadMetadata(for: asset) { meta in
            if self.loadedAssetId == targetId {
                self.cardMeta = meta
            }
        }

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

        // Preload blurred preview of the next asset behind current card
        if let upcoming = nextAsset {
            let upcomingId = upcoming.localIdentifier
            if nextLoadedAssetId != upcomingId {
                nextLoadedAssetId = upcomingId
                nextCardImage = nil
                let nextOpts = PHImageRequestOptions()
                nextOpts.deliveryMode = .opportunistic
                nextOpts.resizeMode = .fast
                nextOpts.isNetworkAccessAllowed = true
                let previewSide = max(UIScreen.main.bounds.width, UIScreen.main.bounds.height) * 0.9 * UIScreen.main.scale
                PHImageManager.default().requestImage(
                    for: upcoming,
                    targetSize: CGSize(width: previewSide, height: previewSide),
                    contentMode: .aspectFit,
                    options: nextOpts
                ) { image, _ in
                    DispatchQueue.main.async {
                        if self.nextLoadedAssetId == upcomingId, let image {
                            self.nextCardImage = image
                        }
                    }
                }
            }
        } else {
            nextLoadedAssetId = ""
            nextCardImage = nil
        }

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
