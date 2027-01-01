import Photos
import SwiftUI
import UIKit

struct CompareView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss

    let leftAsset: PHAsset
    let rightAsset: PHAsset
    let bestAssetId: String

    @State private var leftImage: UIImage?
    @State private var rightImage: UIImage?
    @State private var leftMeta: AssetMeta?
    @State private var rightMeta: AssetMeta?

    // Synced zoom & pan across both photos
    @State private var zoomScale: CGFloat = 1.0
    @State private var baseZoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var basePanOffset: CGSize = .zero

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    comparePane(
                        asset: leftAsset,
                        image: leftImage,
                        meta: leftMeta,
                        isBest: leftAsset.localIdentifier == bestAssetId
                    )
                    comparePane(
                        asset: rightAsset,
                        image: rightImage,
                        meta: rightMeta,
                        isBest: rightAsset.localIdentifier == bestAssetId
                    )
                }
                .padding(.horizontal, 10)
                .gesture(
                    MagnificationGesture()
                        .onChanged { value in
                            zoomScale = min(4.5, max(1.0, baseZoomScale * value))
                            if zoomScale <= 1.02 {
                                panOffset = .zero
                                basePanOffset = .zero
                            }
                        }
                        .onEnded { _ in
                            baseZoomScale = zoomScale
                        }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            guard zoomScale > 1.02 else { return }
                            panOffset = CGSize(
                                width: basePanOffset.width + value.translation.width,
                                height: basePanOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            guard zoomScale > 1.02 else { return }
                            basePanOffset = panOffset
                        }
                )
                .onTapGesture(count: 2) {
                    withAnimation(Theme.spring) {
                        if zoomScale > 1.2 {
                            zoomScale = 1.0
                            baseZoomScale = 1.0
                            panOffset = .zero
                            basePanOffset = .zero
                        } else {
                            zoomScale = 2.4
                            baseZoomScale = 2.4
                        }
                    }
                }

                Text(zoomScale > 1.05 ? String(format: "Zoom sinkron %.1f× · Double-tap reset", zoomScale) : "Pinch / double-tap untuk zoom sinkron keduanya")
                    .font(.caption2)
                    .foregroundColor(Theme.textSecondary)

                HStack(spacing: 10) {
                    Button {
                        store.markSelected(leftAsset, selected: true)
                        store.markSelected(rightAsset, selected: false)
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        dismiss()
                    } label: {
                        Text("Hapus Kiri")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.destructive.opacity(0.18))
                            .foregroundColor(Theme.destructive)
                            .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.destructive.opacity(0.6), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                    }

                    Button {
                        store.markSelected(rightAsset, selected: true)
                        store.markSelected(leftAsset, selected: false)
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        dismiss()
                    } label: {
                        Text("Hapus Kanan")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.destructive.opacity(0.18))
                            .foregroundColor(Theme.destructive)
                            .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.destructive.opacity(0.6), lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Bandingkan Foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") { dismiss() }
                }
                if zoomScale > 1.05 {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Reset") {
                            withAnimation(Theme.spring) {
                                zoomScale = 1.0
                                baseZoomScale = 1.0
                                panOffset = .zero
                                basePanOffset = .zero
                            }
                        }
                    }
                }
            }
        }
        .onAppear(perform: loadBoth)
    }

    private func comparePane(asset: PHAsset, image: UIImage?, meta: AssetMeta?, isBest: Bool) -> some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.surface)

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(zoomScale)
                        .offset(panOffset)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    ProgressView().tint(.white)
                }

                if isBest {
                    Text("TERBAIK")
                        .font(.system(size: 8.5, weight: .heavy))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Theme.keep)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                        .padding(8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isBest ? Theme.keep.opacity(0.6) : Theme.hairline, lineWidth: 1)
            )

            VStack(spacing: 2) {
                Text(meta.map { MediaFormatters.bytes($0.size) } ?? "—")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundColor(Theme.textPrimary)
                Text("\(asset.pixelWidth)×\(asset.pixelHeight)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(Theme.textSecondary)
            }
        }
    }

    private func loadBoth() {
        store.loadMetadata(for: leftAsset) { self.leftMeta = $0 }
        store.loadMetadata(for: rightAsset) { self.rightMeta = $0 }

        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        let target = CGSize(width: 1200, height: 1200)

        PHImageManager.default().requestImage(for: leftAsset, targetSize: target, contentMode: .aspectFit, options: options) { img, _ in
            DispatchQueue.main.async { self.leftImage = img }
        }
        PHImageManager.default().requestImage(for: rightAsset, targetSize: target, contentMode: .aspectFit, options: options) { img, _ in
            DispatchQueue.main.async { self.rightImage = img }
        }
    }
}
