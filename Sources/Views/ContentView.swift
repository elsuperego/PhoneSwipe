import Photos
import SwiftUI
import UIKit

private struct GridCellFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: PhotoStore
    @Namespace private var modeToggleNS

    @State private var mode: AppMode = .grid
    @State private var gridColumns: Int = 3
    @State private var lastPinchScale: CGFloat = 1.0
    @State private var showColumnBadge = false
    @State private var badgeHideTask: DispatchWorkItem?

    // Automatic drag-to-select state (active whenever multi-select is active)
    @State private var visibleCellFrames: [String: CGRect] = [:]
    @State private var dragVisitedIds: Set<String> = []
    @State private var dragTargetState: Bool = true
    @State private var isDragSelecting = false

    @State private var previewItem: PreviewItem?
    @State private var showDeleteConfirm = false
    @State private var showTrashBasket = false
    @State private var showStats = false
    @State private var showSimilar = false
    @State private var showBlur = false
    @State private var showReceipts = false
    @State private var showAlbums = false
    @State private var showSmartCleanup = false
    @State private var showSwipeFilters = false

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridColumns == 1 ? 0 : 2), count: gridColumns)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                // In Grid mode, show compact filter & control rows.
                // In Swipe mode, hide them so the card has maximum breathing room (accessible via Filter button in header).
                if mode == .grid {
                    filterRow
                    controlRow
                }

                if store.hasActiveModifiers {
                    activeModifiersRow
                }

                if store.isIndexing {
                    indexingBanner
                }

                if !store.isAuthorized {
                    permissionView
                } else if store.itemCount == 0 {
                    emptyView
                } else if mode == .swipe {
                    SwipeView(
                        onPreview: { asset in
                            previewItem = PreviewItem(asset: asset)
                        },
                        onOpenBasket: {
                            showTrashBasket = true
                        }
                    )
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                } else {
                    mediaGrid
                        .transition(.opacity)
                }
            }

            if showColumnBadge {
                VStack {
                    Text(gridColumns == 1 ? "1 gambar per tampilan" : "Grid \(gridColumns) kolom")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.8))
                        .overlay(Capsule().stroke(Theme.hairlineStrong, lineWidth: 1))
                        .clipShape(Capsule())
                        .padding(.top, 124)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }

            if !store.selectedIds.isEmpty {
                bottomActionBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Theme.snappy, value: store.selectedIds.isEmpty)
        .animation(Theme.snappy, value: store.hasActiveModifiers)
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
        .sheet(isPresented: $showAlbums) {
            AlbumPickerView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showSwipeFilters) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Kategori Media")
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal, 14)
                    filterRow
                    Text("Filter & Alat")
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.textSecondary)
                        .padding(.horizontal, 14)
                    controlRow
                    Spacer()
                }
                .padding(.top, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.canvas.ignoresSafeArea())
                .navigationTitle("Filter Swipe")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Selesai") { showSwipeFilters = false }
                    }
                    if store.hasActiveModifiers {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Reset") { store.resetAllModifiers() }
                                .foregroundColor(Theme.destructive)
                        }
                    }
                }
            }
            .presentationDetents([.medium])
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
        .sheet(isPresented: $showReceipts) {
            ReceiptScanView { asset in
                showReceipts = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showSmartCleanup) {
            SmartCleanupView(
                onApplyPreset: { filter, sort, sizeF, targetMode, hideRev in
                    store.setAlbum(nil)
                    store.setMonth(nil)
                    store.setSizeFilter(sizeF)
                    store.setFilter(filter)
                    store.setHideReviewed(hideRev)
                    store.setSort(sort)
                    withAnimation(Theme.spring) {
                        mode = targetMode
                    }
                },
                onOpenAlbums: { showAlbums = true },
                onOpenSimilar: { showSimilar = true },
                onOpenBlur: { showBlur = true },
                onOpenReceipts: { showReceipts = true }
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
            VStack(alignment: .leading, spacing: 1) {
                Text("PhoneSwipe")
                    .font(.title3.bold())
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                if store.totalBytesFreed > 0 {
                    Text("\(store.itemCount.formatted()) · Hemat \(MediaFormatters.bytes(store.totalBytesFreed))")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(Theme.keep)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text("\(store.itemCount.formatted()) item · \(store.selectedAlbum?.title ?? store.activeFilter.rawValue)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            Spacer(minLength: 4)

            // In Swipe mode, compact Filter button replaces the two stacked rows
            if mode == .swipe {
                Button {
                    showSwipeFilters = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(store.hasActiveModifiers ? Theme.accent : .white)
                        .frame(width: 30, height: 30)
                        .background(store.hasActiveModifiers ? Theme.accent.opacity(0.18) : Theme.surfaceElevated)
                        .overlay(Circle().stroke(store.hasActiveModifiers ? Theme.accent.opacity(0.55) : Theme.hairline, lineWidth: 1))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Filter swipe")
            }

            // Bantu Pilih button
            Button {
                showSmartCleanup = true
            } label: {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.caution)
                    .frame(width: 30, height: 30)
                    .background(Theme.surfaceElevated)
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Bantu pilih")

            // Stats button
            Button {
                showStats = true
            } label: {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 30, height: 30)
                    .background(Theme.surfaceElevated)
                    .overlay(Circle().stroke(Theme.hairline, lineWidth: 1))
                    .clipShape(Circle())
            }
            .accessibilityLabel("Statistik")

            // Grid / Swipe animated segmented toggle
            HStack(spacing: 2) {
                ForEach(AppMode.allCases) { targetMode in
                    let active = (mode == targetMode)
                    Button {
                        withAnimation(Theme.spring) {
                            mode = targetMode
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        ZStack {
                            if active {
                                Capsule()
                                    .fill(Theme.accent)
                                    .matchedGeometryEffect(id: "modeIndicator", in: modeToggleNS)
                            }
                            Image(systemName: targetMode == .grid ? "square.grid.3x3.fill" : "rectangle.stack.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(active ? .white : Theme.textSecondary)
                        }
                        .frame(width: 34, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(targetMode.rawValue)
                }
            }
            .padding(3)
            .background(Theme.surfaceElevated)
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
            .clipShape(Capsule())
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 5)
    }

    // Row 1: Category pills
    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(MediaFilter.allCases) { filter in
                    let isActive = store.activeFilter == filter
                    Button {
                        withAnimation(Theme.snappy) {
                            store.setFilter(filter)
                        }
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6.5)
                            .background(isActive ? Theme.accent : Theme.surfaceElevated)
                            .foregroundColor(isActive ? .white : Color(white: 0.85))
                            .overlay(
                                Capsule()
                                    .stroke(isActive ? Color.clear : Theme.hairline, lineWidth: 1)
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
        }
    }

    // Row 2: Compact scrollable control strip — all tools easy to reach
    private var controlRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // Album browser
                Button {
                    showAlbums = true
                } label: {
                    ControlChip(
                        icon: "folder.fill",
                        title: store.selectedAlbum?.title ?? "Album",
                        isActive: store.selectedAlbum != nil
                    )
                }
                .buttonStyle(.plain)

                // Month picker
                Menu {
                    Button {
                        store.setMonth(nil)
                    } label: {
                        HStack {
                            Text("Semua Bulan")
                            if store.selectedMonth == nil { Image(systemName: "checkmark") }
                        }
                    }
                    Divider()
                    ForEach(store.availableMonths) { bucket in
                        Button {
                            store.setMonth(bucket)
                        } label: {
                            HStack {
                                Text("\(bucket.label) (\(bucket.count.formatted()))")
                                if store.selectedMonth?.key == bucket.key { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    ControlChip(
                        icon: "calendar",
                        title: store.selectedMonth?.label ?? "Bulan",
                        isActive: store.selectedMonth != nil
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
                                if store.sortOption == option { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    ControlChip(
                        icon: "arrow.up.arrow.down",
                        title: store.sortOption == .newest ? "Urut" : store.sortOption.rawValue,
                        isActive: store.sortOption != .newest
                    )
                }

                // Size threshold filter
                Menu {
                    ForEach(SizeFilter.allCases) { sf in
                        Button {
                            store.setSizeFilter(sf)
                        } label: {
                            HStack {
                                Text(sf.rawValue)
                                if store.sizeFilter == sf { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } label: {
                    ControlChip(
                        icon: "externaldrive",
                        title: store.sizeFilter == .any ? "Ukuran" : store.sizeFilter.rawValue,
                        isActive: store.sizeFilter != .any,
                        activeColor: Theme.caution
                    )
                }

                // Hide reviewed ("Baru")
                Button {
                    store.setHideReviewed(!store.hideReviewed)
                } label: {
                    ControlChip(
                        icon: store.hideReviewed ? "eye.slash.fill" : "eye",
                        title: "Baru",
                        isActive: store.hideReviewed,
                        activeColor: Theme.keep
                    )
                }
                .buttonStyle(.plain)

                // Smart Scan menu
                Menu {
                    Button { showSimilar = true } label: {
                        Label("Foto Mirip & Bandingkan", systemImage: "square.on.square.dashed")
                    }
                    Button { showBlur = true } label: {
                        Label("Foto Blur / Goyang", systemImage: "camera.metering.none")
                    }
                    Button { showReceipts = true } label: {
                        Label("Struk, QRIS & OTP (OCR)", systemImage: "doc.text.viewfinder")
                    }
                } label: {
                    ControlChip(icon: "sparkles", title: "Scan", isActive: false)
                }

                // Select All / Reset
                if store.itemCount > 0 {
                    Button {
                        if !store.selectedIds.isEmpty {
                            store.clearSelection()
                        } else {
                            store.selectAllVisible()
                        }
                    } label: {
                        ControlChip(
                            icon: store.selectedIds.isEmpty ? "checkmark.circle" : "xmark.circle",
                            title: store.selectedIds.isEmpty ? "Pilih" : "Reset",
                            isActive: !store.selectedIds.isEmpty,
                            activeColor: Theme.destructive
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 6)
        }
    }

    // Row 3: Quick removable active-modifier chips ("×")
    private var activeModifiersRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let album = store.selectedAlbum {
                    RemovableFilterChip(label: "Album: \(album.title)") {
                        store.setAlbum(nil)
                    }
                }
                if let month = store.selectedMonth {
                    RemovableFilterChip(label: month.label) {
                        store.setMonth(nil)
                    }
                }
                if store.sortOption != .newest {
                    RemovableFilterChip(label: store.sortOption.rawValue) {
                        store.setSort(.newest)
                    }
                }
                if store.sizeFilter != .any {
                    RemovableFilterChip(label: store.sizeFilter.rawValue, color: Theme.caution) {
                        store.setSizeFilter(.any)
                    }
                }
                if store.hideReviewed {
                    RemovableFilterChip(label: "Hanya Baru", color: Theme.keep) {
                        store.setHideReviewed(false)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 6)
        }
    }

    private var indexingBanner: some View {
        HStack(spacing: 8) {
            ProgressView()
                .scaleEffect(0.65)
                .tint(Theme.accent)
            Text("Memproses \(store.indexedCount.formatted()) / \(store.indexingTotal.formatted())")
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundColor(Theme.textSecondary)
            ProgressView(value: store.indexingProgress)
                .tint(Theme.accent)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 5)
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
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: GridCellFrameKey.self,
                                    value: [asset.localIdentifier: geo.frame(in: .named("gridSpace"))]
                                )
                            }
                        )
                        .id("\(gridColumns)-\(store.sortOption.rawValue)-\(store.hideReviewed)-\(store.sizeFilter.rawValue)-\(store.selectedMonth?.key ?? "all")-\(store.selectedAlbum?.id ?? "all")-\(asset.localIdentifier)")
                    }
                }
            }
            .coordinateSpace(name: "gridSpace")
            .onPreferenceChange(GridCellFrameKey.self) { frames in
                visibleCellFrames = frames
            }
            .padding(.bottom, store.selectedIds.isEmpty ? 16 : 92)
        }
        .scrollDisabled(isDragSelecting)
        .simultaneousGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .named("gridSpace"))
                .onChanged { value in
                    // Automatically enable sweep-select when items are already selected
                    // and the user drags horizontally across cells (keeps vertical scroll smooth).
                    guard !store.selectedIds.isEmpty else { return }
                    if !isDragSelecting {
                        let dx = abs(value.translation.width)
                        let dy = abs(value.translation.height)
                        guard dx > 12 && dx > dy * 1.15 else { return }
                        isDragSelecting = true
                        handleDragSelect(at: value.startLocation)
                    }
                    handleDragSelect(at: value.location)
                }
                .onEnded { _ in
                    isDragSelecting = false
                    dragVisitedIds.removeAll()
                }
        )
        .simultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    guard !isDragSelecting else { return }
                    let delta = value / lastPinchScale
                    if delta > 1.24 {
                        if gridColumns > 1 {
                            changeGridColumns(to: gridColumns - 1)
                            lastPinchScale = value
                        }
                    } else if delta < 0.78 {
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

    private func handleDragSelect(at location: CGPoint) {
        guard let (id, _) = visibleCellFrames.first(where: { $0.value.contains(location) }) else {
            return
        }
        guard !dragVisitedIds.contains(id) else { return }
        if dragVisitedIds.isEmpty {
            dragTargetState = !store.selectedIds.contains(id)
        }
        dragVisitedIds.insert(id)
        store.markIds([id], selected: dragTargetState, respectFavoriteProtection: false)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func changeGridColumns(to newCount: Int) {
        let clamped = max(1, min(5, newCount))
        guard clamped != gridColumns else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(Theme.spring) {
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
                            .font(.subheadline.bold().monospacedDigit())
                            .foregroundColor(.white)
                        Image(systemName: "chevron.up")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(Theme.textSecondary)
                    }
                    Text("Ketuk untuk cek keranjang")
                        .font(.caption2)
                        .foregroundColor(Theme.textSecondary)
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
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                }
            }
            .background(Theme.destructive)
            .clipShape(Capsule())
            .disabled(store.isDeleting)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .overlay(
            Rectangle()
                .frame(height: 0.5)
                .foregroundColor(Theme.hairlineStrong),
            alignment: .top
        )
    }

    private var permissionView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 46))
                .foregroundColor(Theme.textTertiary)
            Text("Butuh Izin Akses Photos")
                .font(.headline)
                .foregroundColor(.white)
            Text("Izinkan akses penuh agar PhoneSwipe bisa menampilkan dan membersihkan semua foto & video kamu.")
                .font(.subheadline)
                .foregroundColor(Theme.textSecondary)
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
                .foregroundColor(Theme.keep)
            Text(store.hideReviewed ? "Semua item sudah direview!" : "Tidak ada item di filter ini")
                .font(.headline)
                .foregroundColor(.white)
            if store.hasActiveModifiers {
                Button("Reset Filter") {
                    store.resetAllModifiers()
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
