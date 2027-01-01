import Photos
import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: PhotoStore
    @State private var mode: AppMode = .grid
    @State private var gridColumns: Int = 3
    @State private var lastPinchScale: CGFloat = 1.0
    @State private var showColumnBadge = false
    @State private var badgeHideTask: DispatchWorkItem?

    @State private var previewItem: PreviewItem?
    @State private var showDeleteConfirm = false
    @State private var showTrashBasket = false
    @State private var showStats = false
    @State private var showSimilar = false
    @State private var showBlur = false
    @State private var showSmartCleanup = false

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridColumns == 1 ? 0 : 2), count: gridColumns)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                filterRow
                controlRow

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

            if showColumnBadge {
                VStack {
                    Text(gridColumns == 1 ? "1 gambar per tampilan" : "Grid \(gridColumns) kolom")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.78))
                        .overlay(Capsule().stroke(Color(white: 0.3), lineWidth: 1))
                        .clipShape(Capsule())
                        .padding(.top, 118)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.opacity)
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
        .sheet(isPresented: $showSimilar) {
            SimilarView { asset in
                showSimilar = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showBlur) {
            BlurView { asset in
                showBlur = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showSmartCleanup) {
            SmartCleanupView(
                onApplyPreset: { filter, sort, targetMode, hideRev in
                    store.setMonth(nil)
                    store.setFilter(filter)
                    store.setHideReviewed(hideRev)
                    store.setSort(sort)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        mode = targetMode
                    }
                },
                onOpenSimilar: { showSimilar = true },
                onOpenBlur: { showBlur = true }
            )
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

            // Smart Cleanup Helper button ("Bantu Pilih")
            Button {
                showSmartCleanup = true
            } label: {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.yellow)
                    .frame(width: 30, height: 30)
                    .background(Color(white: 0.14))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Bantu pilih yang mau dihapus")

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
        .padding(.bottom, 5)
    }

    // Row 1: Category pills (all media types)
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(MediaFilter.allCases) { filter in
                    let isActive = store.activeFilter == filter
                    Button {
                        store.setFilter(filter)
                    } label: {
                        Text(filter.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(isActive ? Color.blue : Color(white: 0.14))
                            .foregroundColor(isActive ? .white : Color(white: 0.85))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
        }
    }

    // Row 2: Compact control bar — always visible, nothing hidden!
    private var controlRow: some View {
        HStack(spacing: 6) {
            // Month picker
            Menu {
                Button {
                    store.setMonth(nil)
                } label: {
                    HStack {
                        Text("Semua Bulan")
                        if store.selectedMonth == nil {
                            Image(systemName: "checkmark")
                        }
                    }
                }
                Divider()
                ForEach(store.availableMonths) { bucket in
                    Button {
                        store.setMonth(bucket)
                    } label: {
                        HStack {
                            Text("\(bucket.label) (\(bucket.count.formatted()))")
                            if store.selectedMonth?.key == bucket.key {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                controlPill(
                    icon: "calendar",
                    title: store.selectedMonth?.label ?? "Bulan",
                    isActive: store.selectedMonth != nil,
                    activeColor: .blue
                )
            }

            // Sort picker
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
                controlPill(
                    icon: "arrow.up.arrow.down",
                    title: "Urut",
                    isActive: store.sortOption != .newest,
                    activeColor: .blue
                )
            }

            // Hide already-reviewed toggle ("Baru")
            Button {
                store.setHideReviewed(!store.hideReviewed)
            } label: {
                controlPill(
                    icon: store.hideReviewed ? "eye.slash.fill" : "eye",
                    title: "Baru",
                    isActive: store.hideReviewed,
                    activeColor: .green
                )
            }
            .buttonStyle(.plain)

            // AI / Smart Scan menu (Mirip & Blur)
            Menu {
                Button {
                    showSimilar = true
                } label: {
                    Label("Foto Mirip / Duplikat", systemImage: "square.on.square.dashed")
                }
                Button {
                    showBlur = true
                } label: {
                    Label("Foto Blur / Goyang", systemImage: "camera.metering.none")
                }
            } label: {
                controlPill(
                    icon: "sparkles",
                    title: "Scan",
                    isActive: false,
                    activeColor: .purple
                )
            }

            Spacer(minLength: 0)

            // Select All / Reset
            if store.itemCount > 0 {
                Button {
                    if !store.selectedIds.isEmpty {
                        store.clearSelection()
                    } else {
                        store.selectAllVisible()
                    }
                } label: {
                    Text(store.selectedIds.isEmpty ? "Pilih" : "Reset")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(store.selectedIds.isEmpty ? .blue : .red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .padding(.bottom, 7)
    }

    private func controlPill(icon: String, title: String, isActive: Bool, activeColor: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(isActive ? activeColor.opacity(0.22) : Color(white: 0.14))
        .foregroundColor(isActive ? activeColor : Color(white: 0.9))
        .overlay(
            Capsule()
                .stroke(isActive ? activeColor.opacity(0.8) : Color.clear, lineWidth: 1)
        )
        .clipShape(Capsule())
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
            LazyVGrid(columns: columns, spacing: gridColumns == 1 ? 6 : 2) {
                ForEach(0..<store.itemCount, id: \.self) { index in
                    if let asset = store.asset(at: index) {
                        AssetThumbnailCell(
                            asset: asset,
                            isSelected: store.isSelected(asset),
                            compact: gridColumns >= 4,
                            onTap: {
                                store.toggleSelection(for: asset)
                            },
                            onPreview: {
                                previewItem = PreviewItem(asset: asset)
                            }
                        )
                        .id("\(gridColumns)-\(store.sortOption.rawValue)-\(store.hideReviewed)-\(store.selectedMonth?.key ?? "all")-\(asset.localIdentifier)")
                    }
                }
            }
            .padding(.bottom, store.selectedIds.isEmpty ? 16 : 92)
        }
        .simultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    let delta = value / lastPinchScale
                    if delta > 1.24 {
                        // Pinch out (zoom in) -> fewer columns (down to 1)
                        if gridColumns > 1 {
                            changeGridColumns(to: gridColumns - 1)
                            lastPinchScale = value
                        }
                    } else if delta < 0.78 {
                        // Pinch in (zoom out) -> more columns (up to 5)
                        if gridColumns < 5 {
                            changeGridColumns(to: gridColumns + 1)
                            lastPinchScale = value
                        }
                    }
                }
                .onEnded { _ in
                    lastPinchScale = 1.0
                }
        )
    }

    private func changeGridColumns(to newCount: Int) {
        let clamped = max(1, min(5, newCount))
        guard clamped != gridColumns else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            gridColumns = clamped
            showColumnBadge = true
        }
        badgeHideTask?.cancel()
        let task = DispatchWorkItem {
            withAnimation(.easeOut(duration: 0.25)) {
                showColumnBadge = false
            }
        }
        badgeHideTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: task)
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
