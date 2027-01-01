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

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(white: 0.12)

                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }

                if isSelected {
                    Color.red.opacity(0.28)
                }

                // Top badges
                VStack {
                    HStack {
                        if isScreenRecording && !compact {
                            Text("REC")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.9))
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: compact ? 14 : 18, weight: .bold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .red)
                        }
                    }
                    .padding(compact ? 3 : 5)
                    Spacer()

                    // Bottom bar: preview trigger + duration badge
                    if !compact {
                        HStack {
                            Button(action: onPreview) {
                                Image(systemName: isVideo ? "play.fill" : "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(5)
                                    .background(Color.black.opacity(0.6))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if isVideo {
                                Text(MediaFormatters.duration(asset.duration))
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.black.opacity(0.68))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                        }
                        .padding(4)
                    } else if isVideo {
                        HStack {
                            Spacer()
                            Text(MediaFormatters.duration(asset.duration))
                                .font(.system(size: 7.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 1)
                                .background(Color.black.opacity(0.68))
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        .padding(2)
                    }
                }
            }
            .overlay(
                Rectangle()
                    .stroke(isSelected ? Color.red : Color.clear, lineWidth: compact ? 2 : 2.5)
            )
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
                self.thumbnail = image
            }
        }
    }
}
