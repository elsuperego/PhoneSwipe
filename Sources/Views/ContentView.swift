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
    @Namespace private var tabUnderlineNS
    @Namespace private var navSwitcherNS

    @State private var activeTab: MainTab = .swipe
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
    @State private var showExactDuplicates = false
    @State private var showCompress = false
    @State private var showAlbums = false
    @State private var showFilterSheet = false

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: gridColumns == 1 ? 0 : 2), count: gridColumns)
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if activeTab == .grid {
                    categoryTabBar
                }

                if activeTab != .clean && store.hasActiveModifiers {
                    activeModifiersRow
                }

                if store.isIndexing {
                    indexingBanner
                }

                if activeTab != .swipe {
                    Rectangle()
                        .fill(Theme.hairline)
                        .frame(height: 0.5)
                }

                if !store.isAuthorized {
                    permissionView
                } else {
                    switch activeTab {
                    case .clean:
                        CleanHubView(
                            onOpenPreset: { filter, sort, sizeF, targetTab, hideRev, onThisDay in
                                store.setAlbum(nil)
                                store.setMonth(nil)
                                store.setSizeFilter(sizeF)
                                store.setFilter(filter)
                                store.setHideReviewed(hideRev)
                                store.setOnThisDay(onThisDay)
                                store.setSort(sort)
                                store.endSession()
                                withAnimation(Theme.spring) {
                                    activeTab = targetTab
                                }
                            },
                            onStartSession30: {
                                store.setAlbum(nil)
                                store.setMonth(nil)
                                store.setOnThisDay(false)
                                store.setHideReviewed(true)
                                store.setSort(.newest)
                                store.startSession(target: 30)
                                withAnimation(Theme.spring) {
                                    activeTab = .swipe
                                }
                            },
                            onOpenAlbums: { showAlbums = true },
                            onOpenExactDuplicates: { showExactDuplicates = true },
                            onOpenSimilar: { showSimilar = true },
                            onOpenBlur: { showBlur = true },
                            onOpenReceipts: { showReceipts = true },
                            onOpenCompress: { showCompress = true },
                            onOpenStats: { showStats = true }
                        )
                        .transition(.opacity)

                    case .swipe:
                        if store.itemCount == 0 {
                            emptyView
                        } else {
                            SwipeView(
                                onPreview: { asset in
                                    previewItem = PreviewItem(asset: asset, allowNavigation: true)
                                },
                                onOpenBasket: {
                                    showTrashBasket = true
                                }
                            )
                            .transition(.opacity)
                        }

                    case .grid:
                        if store.itemCount == 0 {
                            emptyView
                        } else {
                            mediaGrid
                                .transition(.opacity)
                        }
                    }
                }

                // Smart bottom-bar swap: never stacks 2 bars!
                if !store.selectedIds.isEmpty {
                    bottomSwapDeleteBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    floatingBottomSwitcher
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            if showColumnBadge {
                VStack {
                    Text(gridColumns == 1 ? "1 gambar per tampilan" : "Grid \(gridColumns) kolom")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.84))
                        .overlay(Capsule().stroke(Theme.hairlineStrong, lineWidth: 0.75))
                        .clipShape(Capsule())
                        .padding(.top, 98)
                    Spacer()
                }
                .allowsHitTesting(false)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .animation(Theme.snappy, value: store.selectedIds.isEmpty)
        .animation(Theme.snappy, value: store.hasActiveModifiers)
        .animation(Theme.softEase, value: activeTab)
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
        .sheet(isPresented: $showExactDuplicates) {
            ExactDuplicateView { asset in
                showExactDuplicates = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    previewItem = PreviewItem(asset: asset, allowNavigation: false)
                }
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showCompress) {
            VideoCompressView(asset: nil)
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

    // MARK: - Quiet Single-Line Header (7pt square-rounded outline buttons)

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(activeTab == .swipe ? "PhoneSwipe" : activeTab.rawValue)
                    .font(.system(size: 19, weight: .bold))
                    .tracking(-0.35)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)

                headerSubtitle
            }

            Spacer(minLength: 4)

            if activeTab == .clean {
                squareIconButton(systemName: "gearshape", label: "Statistik dan pengaturan") {
                    showStats = true
                }
            } else if activeTab == .swipe {
                if store.itemCount > 1 {
                    squareIconButton(systemName: "shuffle", label: "Acak") {
                        withAnimation(Theme.spring) {
                            store.jumpToRandomSwipe()
                        }
                    }
                }
                filterSquareButton
            } else {
                squareIconButton(systemName: "folder", label: "Album") {
                    showAlbums = true
                }
                filterSquareButton
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, activeTab == .grid ? 4 : 6)
    }

    @ViewBuilder
    private var headerSubtitle: some View {
        switch activeTab {
        case .clean:
            Text("\(store.itemCount.formatted()) item tersisa")
                .font(.caption2.monospacedDigit())
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
        case .swipe:
            Text("\(min(store.swipeIndex + 1, max(store.itemCount, 1)).formatted()) / \(store.itemCount.formatted()) · Tersimpan")
                .font(.caption2.monospacedDigit())
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
        case .grid:
            Text(store.totalBytesFreed > 0
                 ? "\(store.itemCount.formatted()) item · Hemat \(MediaFormatters.bytes(store.totalBytesFreed))"
                 : "\(store.itemCount.formatted()) item · Pinch 1–5 kolom")
                .font(.caption2.monospacedDigit())
                .foregroundColor(store.totalBytesFreed > 0 ? Theme.keep : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
    }

    private func squareIconButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13.5, weight: .regular))
                .foregroundColor(Color(white: 0.9))
                .frame(width: 30, height: 30)
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.hairlineStrong, lineWidth: 0.75))
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel(label)
    }

    private var filterSquareButton: some View {
        Button {
            showFilterSheet = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13.5, weight: .regular))
                    .foregroundColor(store.hasActiveModifiers ? .white : Color(white: 0.9))
                    .frame(width: 30, height: 30)
                    .background(store.hasActiveModifiers ? Theme.surfaceElevated : Color.clear)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(store.hasActiveModifiers ? Color.white.opacity(0.45) : Theme.hairlineStrong, lineWidth: 0.75))
                if store.hasActiveModifiers {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 5, height: 5)
                        .offset(x: -4, y: 4)
                }
            }
        }
        .buttonStyle(PressableScaleStyle())
        .accessibilityLabel("Filter dan alat")
    }

    // MARK: - Slim Underline Category Bar (Grid only)

    private var categoryTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(MediaFilter.allCases) { filter in
                    let isActive = store.activeFilter == filter
                    Button {
                        withAnimation(Theme.snappy) {
                            store.setFilter(filter)
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Text(filter.rawValue)
                                .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                                .foregroundColor(isActive ? Theme.textPrimary : Theme.textSecondary)
                            ZStack {
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(height: 1.5)
                                if isActive {
                                    Capsule()
                                        .fill(Theme.textPrimary)
                                        .frame(height: 1.5)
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

    // MARK: - Active Modifier Chips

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
                if store.onThisDayOnly {
                    RemovableFilterChip(label: "Tahun Lalu", color: Theme.caution) { store.setOnThisDay(false) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 5)
        }
    }

    private var indexingBanner: some View {
        HStack(spacing: 8) {
            ProgressView()
                .scaleEffect(0.62)
                .tint(.white)
            Text("Memproses \(store.indexedCount.formatted()) / \(store.indexingTotal.formatted())")
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundColor(Theme.textSecondary)
            ProgressView(value: store.indexingProgress)
                .tint(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    // MARK: - Slim Floating Bottom Switcher (~38pt)

    private var floatingBottomSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(MainTab.allCases) { tab in
                let isActive = (activeTab == tab)
                Button {
                    withAnimation(Theme.snappy) {
                        activeTab = tab
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    ZStack {
                        if isActive {
                            RoundedRectangle(cornerRadius: 9)
                                .fill(Color(red: 0.13, green: 0.13, blue: 0.15))
                                .matchedGeometryEffect(id: "navPill", in: navSwitcherNS)
                        }
                        HStack(spacing: 5) {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                        }
                        .foregroundColor(isActive ? .white : Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                    }
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableScaleStyle(scale: 0.96))
            }
        }
        .padding(3)
        .frame(height: 42)
        .background(Color(red: 0.06, green: 0.06, blue: 0.075))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairlineStrong, lineWidth: 0.75))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    // MARK: - Smart Swap Delete Bar (Replaces Switcher)

    private var bottomSwapDeleteBar: some View {
        HStack(spacing: 12) {
            Button {
                showTrashBasket = true
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text("\(store.selectedIds.count) dipilih · ~\(MediaFormatters.bytes(store.selectedTotalBytes))")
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
                        .tint(Theme.destructive)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                } else {
                    Text("Hapus (\(store.selectedIds.count))")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundColor(Theme.destructive)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                }
            }
            .background(Theme.destructive.opacity(0.14))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.destructive.opacity(0.8), lineWidth: 0.75))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .buttonStyle(PressableScaleStyle())
            .disabled(store.isDeleting)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(red: 0.07, green: 0.07, blue: 0.085))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairlineStrong, lineWidth: 0.75))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    // MARK: - Unified Filter & Tools Sheet

    private var filterSheet: some View {
        NavigationStack {
            List {
                if activeTab == .swipe {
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

                Section("Scan Offline") {
                    Button {
                        showFilterSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showExactDuplicates = true }
                    } label: {
                        Label("Duplikat Persis (Hash)", systemImage: "doc.on.doc")
                            .foregroundColor(.white)
                    }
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
                                previewItem = PreviewItem(asset: asset, allowNavigation: true)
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
            .padding(.bottom, 10)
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
