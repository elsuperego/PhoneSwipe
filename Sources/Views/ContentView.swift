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
    @Namespace private var tabUnderlineNS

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
    @State private var reopenBasketAfterPreview = false
    @State private var showDeleteConfirm = false
    @State private var showTrashBasket = false
    @State private var showStats = false
    @State private var showSimilar = false
    @State private var showBlur = false
    @State private var showReceipts = false
    @State private var showAlbums = false
    @State private var showSmartCleanup = false
    @State private var showFilterSheet = false

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridColumns == 1 ? 0 : 2), count: gridColumns)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                // Only a single slim underline tab bar in Grid mode; nothing stacked in Swipe mode.
                if mode == .grid {
                    categoryTabBar
                }

                if store.hasActiveModifiers {
                    activeModifiersRow
                }

                if store.isIndexing {
                    indexingBanner
                }

                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 0.5)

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
                    .padding(.top, 8)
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
                        .background(Color.black.opacity(0.82))
                        .overlay(Capsule().stroke(Theme.hairlineStrong, lineWidth: 1))
                        .clipShape(Capsule())
                        .padding(.top, 98)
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
        .onChange(of: store.activeFilter) { _ in visibleCellFrames.removeAll() }
        .onChange(of: store.sortOption) { _ in visibleCellFrames.removeAll() }
        .onChange(of: store.sizeFilter) { _ in visibleCellFrames.removeAll() }
        .onChange(of: store.selectedMonth?.key) { _ in visibleCellFrames.removeAll() }
        .onChange(of: store.selectedAlbum?.id) { _ in visibleCellFrames.removeAll() }
        .onChange(of: store.hideReviewed) { _ in visibleCellFrames.removeAll() }
        .onChange(of: gridColumns) { _ in visibleCellFrames.removeAll() }
        .sheet(item: $previewItem, onDismiss: {
            if reopenBasketAfterPreview {
                reopenBasketAfterPreview = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    showTrashBasket = true
                }
            }
        }) { item in
            AssetPreviewView(asset: item.asset, allowNavigation: item.allowNavigation)
                .environmentObject(store)
        }
        .sheet(isPresented: $showTrashBasket) {
            TrashBasketView { asset in
                reopenBasketAfterPreview = true
                showTrashBasket = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset, allowNavigation: false)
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
        .sheet(isPresented: $showFilterSheet) {
            filterSheet
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSimilar) {
            SimilarView { asset in
                showSimilar = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset, allowNavigation: false)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showBlur) {
            BlurView { asset in
                showBlur = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset, allowNavigation: false)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showReceipts) {
            ReceiptScanView { asset in
                showReceipts = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset, allowNavigation: false)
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

    // MARK: - Minimal Outline Header

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                Text("PhoneSwipe")
                    .font(.system(size: 19, weight: .bold))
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

            if mode == .swipe && store.itemCount > 1 {
                headerIconButton(systemName: "shuffle", label: "Acak") {
                    withAnimation(Theme.spring) {
                        store.jumpToRandomSwipe()
                    }
                }
            }

            // Unified Filter & Tools outline button
            Button {
                showFilterSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(store.hasActiveModifiers ? Theme.accent : Color(white: 0.9))
                        .frame(width: 32, height: 32)
                    if store.hasActiveModifiers {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 6, height: 6)
                            .offset(x: -5, y: 6)
                    }
                }
            }
            .buttonStyle(PressableScaleStyle())
            .accessibilityLabel("Filter dan alat")

            headerIconButton(systemName: "lightbulb", label: "Bantu pilih") {
                showSmartCleanup = true
            }

            headerIconButton(systemName: "chart.bar", label: "Statistik") {
                showStats = true
            }

            // Minimal outline Grid / Swipe toggle
            HStack(spacing: 0) {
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
                                RoundedRectangle(cornerRadius: 7)
                                    .stroke(Theme.hairlineStrong, lineWidth: 1)
                                    .background(Theme.surfaceElevated.clipShape(RoundedRectangle(cornerRadius: 7)))
                                    .matchedGeometryEffect(id: "modeOutline", in: modeToggleNS)
                            }
                            Image(systemName: targetMode == .grid ? "square.grid.3x3" : "rectangle.stack")
                                .font(.system(size: 13.5, weight: active ? .semibold : .regular))
                                .foregroundColor(active ? .white : Theme.textSecondary)
                        }
                        .frame(width: 30, height: 28)
                    }
                    .buttonStyle(PressableScaleStyle(scale: 0.9))
                    .accessibilityLabel(targetMode.rawValue)
                }
            }
            .padding(2)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.hairline, lineWidth: 1))
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func headerIconButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(Color(white: 0.9))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel(label)
    }

    // MARK: - Single Slim Underline Category Bar

    private var categoryTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(MediaFilter.allCases) { filter in
                    let isActive = store.activeFilter == filter
                    Button {
                        withAnimation(Theme.snappy) {
                            store.setFilter(filter)
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Text(filter.rawValue)
                                .font(.system(size: 13, weight: isActive ? .semibold : .regular))
                                .foregroundColor(isActive ? Theme.textPrimary : Theme.textSecondary)
                            ZStack {
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(height: 2)
                                if isActive {
                                    Capsule()
                                        .fill(Theme.textPrimary)
                                        .frame(height: 2)
                                        .matchedGeometryEffect(id: "tabLine", in: tabUnderlineNS)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 2)
        }
    }

    // MARK: - Active Modifier Chips (only shown when filtered)

    private var activeModifiersRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let album = store.selectedAlbum {
                    RemovableFilterChip(label: album.title) { store.setAlbum(nil) }
                }
                if let month = store.selectedMonth {
                    RemovableFilterChip(label: month.label) { store.setMonth(nil) }
                }
                if store.sortOption != .newest {
                    RemovableFilterChip(label: store.sortOption.rawValue) { store.setSort(.newest) }
                }
                if store.sizeFilter != .any {
                    RemovableFilterChip(label: store.sizeFilter.rawValue, color: Theme.caution) { store.setSizeFilter(.any) }
                }
                if store.hideReviewed {
                    RemovableFilterChip(label: "Baru", color: Theme.keep) { store.setHideReviewed(false) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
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
        .padding(.vertical, 5)
    }

    // MARK: - Unified Filter & Tools Sheet

    private var filterSheet: some View {
        NavigationStack {
            List {
                if mode == .swipe {
                    Section("Kategori") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(MediaFilter.allCases) { filter in
                                    let active = store.activeFilter == filter
                                    Button {
                                        store.setFilter(filter)
                                    } label: {
                                        Text(filter.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 6)
                                            .background(active ? Theme.textPrimary : Theme.surfaceElevated)
                                            .foregroundColor(active ? .black : Theme.textPrimary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listRowBackground(Theme.surface)
                }

                Section("Filter") {
                    Button {
                        showFilterSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showAlbums = true }
                    } label: {
                        HStack {
                            Label("Album", systemImage: "folder")
                                .foregroundColor(.white)
                            Spacer()
                            Text(store.selectedAlbum?.title ?? "Semua")
                                .font(.caption)
                                .foregroundColor(Theme.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundColor(Theme.textTertiary)
                        }
                    }

                    Picker(selection: Binding(
                        get: { store.selectedMonth?.key ?? "" },
                        set: { key in
                            store.setMonth(store.availableMonths.first { $0.key == key })
                        }
                    )) {
                        Text("Semua Bulan").tag("")
                        ForEach(store.availableMonths) { m in
                            Text("\(m.label) (\(m.count.formatted()))").tag(m.key)
                        }
                    } label: {
                        Label("Bulan", systemImage: "calendar")
                    }

                    Picker(selection: Binding(
                        get: { store.sortOption },
                        set: { store.setSort($0) }
                    )) {
                        ForEach(SortOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    } label: {
                        Label("Urutkan", systemImage: "arrow.up.arrow.down")
                    }

                    Picker(selection: Binding(
                        get: { store.sizeFilter },
                        set: { store.setSizeFilter($0) }
                    )) {
                        ForEach(SizeFilter.allCases) { sf in
                            Text(sf.rawValue).tag(sf)
                        }
                    } label: {
                        Label("Ukuran File", systemImage: "externaldrive")
                    }

                    Toggle(isOn: Binding(
                        get: { store.hideReviewed },
                        set: { store.setHideReviewed($0) }
                    )) {
                        Label("Hanya Belum Direview", systemImage: "eye.slash")
                    }
                    .tint(Theme.keep)
                }
                .listRowBackground(Theme.surface)

                Section("Scan Pintar (Offline)") {
                    Button {
                        showFilterSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showSimilar = true }
                    } label: {
                        Label("Foto Mirip & Bandingkan", systemImage: "square.on.square.dashed")
                            .foregroundColor(.white)
                    }
                    Button {
                        showFilterSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showBlur = true }
                    } label: {
                        Label("Foto Blur / Goyang", systemImage: "camera.metering.none")
                            .foregroundColor(.white)
                    }
                    Button {
                        showFilterSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showReceipts = true }
                    } label: {
                        Label("Struk, QRIS & OTP (OCR)", systemImage: "doc.text.viewfinder")
                            .foregroundColor(.white)
                    }
                }
                .listRowBackground(Theme.surface)

                Section("Pilih Massal") {
                    Button {
                        store.selectTop(20)
                        showFilterSheet = false
                    } label: {
                        Label("Pilih 20 Teratas", systemImage: "checkmark.circle")
                            .foregroundColor(.white)
                    }
                    Button {
                        store.selectTop(50)
                        showFilterSheet = false
                    } label: {
                        Label("Pilih 50 Teratas", systemImage: "checkmark.circle")
                            .foregroundColor(.white)
                    }
                    Button {
                        store.selectAllVisible()
                        showFilterSheet = false
                    } label: {
                        Label("Pilih Semua (\(store.itemCount.formatted()))", systemImage: "checkmark.circle.badge.plus")
                            .foregroundColor(.white)
                    }
                    if !store.selectedIds.isEmpty {
                        Button(role: .destructive) {
                            store.clearSelection()
                            showFilterSheet = false
                        } label: {
                            Label("Batal Semua Pilihan", systemImage: "xmark.circle")
                        }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Filter & Alat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Selesai") { showFilterSheet = false }
                }
                if store.hasActiveModifiers {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Reset") { store.resetAllModifiers() }
                            .foregroundColor(Theme.destructive)
                    }
                }
            }
        }
    }

    // MARK: - Media Grid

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
            .buttonStyle(PressableScaleStyle())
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
                .font(.system(size: 46, weight: .ultraLight))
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
                .font(.system(size: 42, weight: .ultraLight))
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
    var allowNavigation: Bool = true
    var id: String { asset.localIdentifier }
}
