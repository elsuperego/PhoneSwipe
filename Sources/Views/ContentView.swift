import Photos
import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: PhotoStore
    @State private var mode: AppMode = .grid
    @State private var previewItem: PreviewItem?
    @State private var showDeleteConfirm = false
    @State private var showTrashBasket = false
    @State private var showStats = false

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
                filterAndSortBar

                if store.isIndexing {
                    indexingBanner
                }

                if !store.isAuthorized {
                    permissionView
                } else if store.itemCount == 0 {
                    emptyView
                } else if mode == .swipe {
                    SwipeView { asset in
                        previewItem = PreviewItem(asset: asset)
                    }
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
        .sheet(isPresented: $showTrashBasket) {
            TrashBasketView { asset in
                showTrashBasket = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showStats) {
            StatsView()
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
        HStack(alignment: .center, spacing: 8) {
            if mode == .swipe {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        mode = .grid
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.bold))
                        Text("Grid")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.blue)
                }
                .padding(.trailing, 2)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("PhoneSwipe")
                    .font(.title3.bold())
                    .foregroundColor(.white)
                if store.totalBytesFreed > 0 {
                    Text("\(store.itemCount.formatted()) item · Hemat \(MediaFormatters.bytes(store.totalBytesFreed))")
                        .font(.caption2)
                        .foregroundColor(.green)
                } else {
                    Text("\(store.itemCount.formatted()) item · \(store.activeFilter.rawValue)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            // Stats button
            Button {
                showStats = true
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.blue)
                    .frame(width: 30, height: 30)
                    .background(Color(white: 0.14))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Statistik")

            // Grid / Swipe segmented toggle
            HStack(spacing: 2) {
                ForEach(AppMode.allCases) { targetMode in
                    let active = (mode == targetMode)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            mode = targetMode
                        }
                    } label: {
                        Image(systemName: targetMode == .grid ? "square.grid.3x3.fill" : "rectangle.stack.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(active ? .white : Color(white: 0.7))
                            .frame(width: 34, height: 28)
                            .background(active ? Color.blue : Color.clear)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(targetMode.rawValue)
                }
            }
            .padding(3)
            .background(Color(white: 0.14))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var filterAndSortBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(MediaFilter.allCases) { filter in
                        let isActive = store.activeFilter == filter
                        Button {
                            store.setFilter(filter)
                        } label: {
                            Text(filter.rawValue)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(isActive ? Color.blue : Color(white: 0.14))
                                .foregroundColor(isActive ? .white : Color(white: 0.85))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    // Toggle: hide already reviewed items
                    Button {
                        store.setHideReviewed(!store.hideReviewed)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: store.hideReviewed ? "eye.slash.fill" : "eye")
                                .font(.caption2)
                            Text("Baru")
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(store.hideReviewed ? Color.green.opacity(0.22) : Color(white: 0.14))
                        .foregroundColor(store.hideReviewed ? .green : Color(white: 0.85))
                        .overlay(
                            Capsule()
                                .stroke(store.hideReviewed ? Color.green.opacity(0.8) : Color.clear, lineWidth: 1)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Menu {
                ForEach(SortOption.allCases) { option in
                    Button {
                        store.setSort(option)
                    } label: {
                        HStack {
                            Label(option.rawValue, systemImage: option.systemImage)
                            if store.sortOption == option {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.caption2.weight(.bold))
                    Text("Urut")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(white: 0.16))
                .foregroundColor(.white)
                .overlay(
                    Capsule()
                        .stroke(store.sortOption == .newest ? Color.clear : Color.blue.opacity(0.8), lineWidth: 1)
                )
                .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    private var indexingBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                ProgressView()
                    .scaleEffect(0.75)
                    .tint(.blue)
                Text("Mengurutkan \(store.sortOption.rawValue)… \(store.indexedCount.formatted()) / \(store.indexingTotal.formatted())")
                    .font(.caption2.weight(.medium))
                    .foregroundColor(.secondary)
                Spacer()
            }
            ProgressView(value: store.indexingProgress)
                .tint(.blue)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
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
                        .id("\(store.sortOption.rawValue)-\(store.hideReviewed)-\(asset.localIdentifier)")
                    }
                }
            }
            .padding(.bottom, store.selectedIds.isEmpty ? 16 : 92)
        }
    }

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            Button {
                showTrashBasket = true
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(store.selectedIds.count) ditandai · ~\(MediaFormatters.bytes(store.selectedTotalBytes))")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                        Image(systemName: "chevron.up")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                    Text("Ketuk untuk cek keranjang")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)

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
                .foregroundColor(.green)
            Text(store.hideReviewed ? "Semua item sudah direview!" : "Tidak ada item di filter ini")
                .font(.headline)
                .foregroundColor(.white)
            if store.hideReviewed {
                Button("Tampilkan Semua") {
                    store.setHideReviewed(false)
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
    }
}

private struct PreviewItem: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}
