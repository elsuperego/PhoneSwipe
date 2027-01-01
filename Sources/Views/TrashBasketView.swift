import Photos
import SwiftUI
import UIKit

struct TrashBasketView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    let onPreview: (PHAsset) -> Void

    @State private var items: [PHAsset] = []
    @State private var showConfirm = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if items.isEmpty {
                    Spacer()
                    Image(systemName: "trash.slash")
                        .font(.system(size: 46, weight: .ultraLight))
                        .foregroundColor(Theme.textTertiary)
                    Text("Keranjang hapus kosong")
                        .font(.headline)
                        .foregroundColor(Theme.textPrimary)
                        .padding(.top, 8)
                    Spacer()
                } else {
                    List {
                        ForEach(items, id: \.localIdentifier) { asset in
                            TrashRow(asset: asset, onPreview: {
                                onPreview(asset)
                            }, onRemove: {
                                store.markSelected(asset, selected: false)
                                items.removeAll { $0.localIdentifier == asset.localIdentifier }
                            })
                            .listRowBackground(Theme.surface)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)

                    VStack(spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(store.selectedIds.count) item · ~\(MediaFormatters.bytes(store.selectedTotalBytes))")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundColor(Theme.textPrimary)
                                Text("Masuk Recently Deleted (pulih 30 hari)")
                                    .font(.caption2)
                                    .foregroundColor(Theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                showConfirm = true
                            } label: {
                                Text("Hapus Semua")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Theme.destructive)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(PressableScaleStyle())
                            .disabled(store.isDeleting)
                        }
                    }
                    .padding(16)
                    .background(Theme.surface)
                    .overlay(Rectangle().frame(height: 0.5).foregroundColor(Theme.hairlineStrong), alignment: .top)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Keranjang Hapus (\(items.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") { dismiss() }
                }
                if !items.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Batal Semua") {
                            store.clearSelection()
                            items.removeAll()
                        }
                        .foregroundColor(Theme.destructive)
                    }
                }
            }
            .alert("Hapus \(items.count) item?", isPresented: $showConfirm) {
                Button("Batal", role: .cancel) {}
                Button("Hapus", role: .destructive) {
                    store.deleteSelected()
                    dismiss()
                }
            } message: {
                Text("Item akan dipindahkan ke album Recently Deleted (masih bisa dipulihkan 30 hari).")
            }
        }
        .onAppear {
            items = store.selectedAssets()
        }
    }
}

private struct TrashRow: View {
    @EnvironmentObject private var store: PhotoStore
    let asset: PHAsset
    let onPreview: () -> Void
    let onRemove: () -> Void

    @State private var thumb: UIImage?
    @State private var meta: AssetMeta?

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color(white: 0.16))
                        .frame(width: 56, height: 56)
                }

                if asset.mediaType == .video {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8))
                        .foregroundColor(.white)
                        .padding(3)
                        .background(Color.black.opacity(0.65))
                        .clipShape(Circle())
                        .padding(3)
                }
            }
            .onTapGesture(perform: onPreview)

            VStack(alignment: .leading, spacing: 3) {
                Text(meta?.name.isEmpty == false ? meta!.name : (asset.mediaType == .video ? "Video" : "Foto"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let meta, meta.size > 0 {
                        Text(MediaFormatters.bytes(meta.size))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.destructive)
                    }
                    Text(MediaFormatters.date(asset.creationDate))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .onTapGesture(perform: onPreview)

            Spacer()

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundColor(Color(white: 0.55))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Batalkan hapus")
        }
        .padding(.vertical, 4)
        .onAppear {
            store.loadMetadata(for: asset) { m in
                self.meta = m
            }
            _ = store.requestThumbnail(for: asset, targetSize: CGSize(width: 140, height: 140)) { img in
                DispatchQueue.main.async {
                    self.thumb = img
                }
            }
        }
    }
}
