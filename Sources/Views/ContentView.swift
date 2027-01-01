import Photos
import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: PhotoStore
    @State private var previewItem: PreviewItem?
    @State private var showDeleteConfirm = false

    private let columns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                filterBar

                if !store.isAuthorized {
                    permissionView
                } else if store.itemCount == 0 {
                    emptyView
                } else {
                    mediaGrid
                }
            }

            if !store.selectedIds.isEmpty {
                bottomActionBar
            }
        }
        .onAppear {
            store.checkAndRequestAccess()
        }
        .sheet(item: $previewItem) { item in
            AssetPreviewView(asset: item.asset)
                .environmentObject(store)
        }
        .alert("Hapus \(store.selectedIds.count) item?", isPresented: $showDeleteConfirm) {
            Button("Batal", role: .cancel) {}
            Button("Hapus", role: .destructive) {
                store.deleteSelected()
            }
        } message: {
            Text("Item akan dipindahkan ke album Recently Deleted (masih bisa dipulihkan 30 hari).")
        }
        .alert(
            "Gagal menghapus",
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PhoneSwipe")
                    .font(.title2.bold())
                    .foregroundColor(.white)
                Text("\(store.itemCount.formatted()) item · Foto & Video")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if !store.selectedIds.isEmpty {
                Button("Reset") {
                    store.clearSelection()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.blue)
            } else {
                Button {
                    store.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.blue)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(MediaFilter.allCases) { filter in
                    let isActive = store.activeFilter == filter
                    Button {
                        store.setFilter(filter)
                    } label: {
                        Text(filter.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(isActive ? Color.blue : Color(white: 0.14))
                            .foregroundColor(isActive ? .white : Color(white: 0.85))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private var mediaGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(0..<store.itemCount, id: \.self) { index in
                    if let asset = store.asset(at: index) {
                        AssetThumbnailCell(
                            asset: asset,
                            isSelected: store.isSelected(asset),
                            onTap: {
                                store.toggleSelection(for: asset)
                            },
                            onPreview: {
                                previewItem = PreviewItem(asset: asset)
                            }
                        )
                        .id(asset.localIdentifier)
                    }
                }
            }
            .padding(.bottom, store.selectedIds.isEmpty ? 16 : 92)
        }
    }

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.selectedIds.count) ditandai · ~\(MediaFormatters.bytes(store.selectedTotalBytes))")
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                Text("Masuk Recently Deleted (30 hari)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button {
                showDeleteConfirm = true
            } label: {
                if store.isDeleting {
                    ProgressView()
                        .tint(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                } else {
                    Text("Hapus (\(store.selectedIds.count))")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
            }
            .background(Color.red)
            .clipShape(Capsule())
            .disabled(store.isDeleting)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .frame(height: 0.5)
                .foregroundColor(Color(white: 0.25)),
            alignment: .top
        )
    }

    private var permissionView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 46))
                .foregroundColor(.secondary)
            Text("Butuh Izin Akses Photos")
                .font(.headline)
                .foregroundColor(.white)
            Text("Izinkan akses penuh agar PhoneSwipe bisa menampilkan dan membersihkan semua foto & video kamu.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Buka Pengaturan") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "checkmark.seal")
                .font(.system(size: 42))
                .foregroundColor(.secondary)
            Text("Tidak ada item di filter ini")
                .font(.headline)
                .foregroundColor(.white)
            Spacer()
        }
    }
}

private struct PreviewItem: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}
