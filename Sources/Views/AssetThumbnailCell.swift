import Photos
import SwiftUI
import UIKit

struct AssetThumbnailCell: View {
    @EnvironmentObject private var store: PhotoStore
    let asset: PHAsset
    let isSelected: Bool
    var compact: Bool = false
    let onTap: () -> Void
    let onPreview: () -> Void

    @State private var thumbnail: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    private var isVideo: Bool { asset.mediaType == .video }
    private var isScreenRecording: Bool {
        asset.mediaSubtypes.contains(.videoScreenRecording)
    }
    private var isLive: Bool {
        asset.mediaSubtypes.contains(.photoLive)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.surface

                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .transition(.opacity)
                }

                if isSelected {
                    Theme.destructive.opacity(0.24)
                }

                // Top badges
                VStack {
                    HStack(spacing: 3) {
                        if isScreenRecording && !compact {
                            Text("REC")
                                .font(.system(size: 8.5, weight: .bold))
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 2)
                                .background(Theme.destructive.opacity(0.92))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        } else if isLive && !compact {
                            Image(systemName: "livephoto")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(3)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                        }

                        if asset.isFavorite && !compact {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(Theme.caution)
                                .padding(3.5)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                        }

                        Spacer()

                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: compact ? 14 : 18, weight: .bold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Theme.destructive)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(compact ? 3 : 5)

                    Spacer()

                    // Bottom bar: preview trigger + duration badge
                    if !compact {
                        HStack {
                            Button(action: onPreview) {
                                Image(systemName: isVideo ? "play.fill" : "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(5)
                                    .background(Color.black.opacity(0.58))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if isVideo {
                                Text(MediaFormatters.duration(asset.duration))
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.66))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                        }
                        .padding(4)
                    } else if isVideo {
                        HStack {
                            Spacer()
                            Text(MediaFormatters.duration(asset.duration))
                                .font(.system(size: 7.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundColor(.white)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 1)
                                .background(Color.black.opacity(0.66))
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .padding(2)
                    }
                }
            }
            .scaleEffect(isSelected ? 0.96 : 1.0)
            .overlay(
                Rectangle()
                    .stroke(isSelected ? Theme.destructive : Color.clear, lineWidth: compact ? 2 : 2.5)
            )
            .animation(Theme.snappy, value: isSelected)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .onLongPressGesture(minimumDuration: 0.35, perform: onPreview)
            .onAppear {
                loadThumbnail(for: geo.size)
            }
            .onDisappear {
                if requestID != PHInvalidImageRequestID {
                    store.imageManager.cancelImageRequest(requestID)
                    requestID = PHInvalidImageRequestID
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func loadThumbnail(for size: CGSize) {
        guard thumbnail == nil else { return }
        let scale = UIScreen.main.scale
        let target = CGSize(
            width: max(120, min(900, size.width * scale)),
            height: max(120, min(900, size.height * scale))
        )
        requestID = store.requestThumbnail(for: asset, targetSize: target) { image in
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.16)) {
                    self.thumbnail = image
                }
            }
        }
    }
}
