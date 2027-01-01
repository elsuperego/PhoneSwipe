import Photos
import SwiftUI
import UIKit

struct SimilarView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    let onPreview: (PHAsset) -> Void

    @State private var scope: ScanScope = .latest500
    @State private var preset: SimilarityPreset = .medium
    @State private var useActiveMonth = true
    @State private var isScanning = false
    @State private var scannedCount = 0
    @State private var scanTotal = 0
    @State private var groups: [SimilarGroup] = []
    @State private var hasScanned = false
    @State private var scanTask: Task<Void, Never>?
    @State private var compareGroup: SimilarGroup?

    private var totalDuplicates: Int {
        groups.reduce(0) { $0 + $1.duplicateIds.count }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                // Controls card
                VStack(spacing: 10) {
                    HStack {
                        Text("Cakupan")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("Cakupan", selection: $scope) {
                            ForEach(ScanScope.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 230)
                    }

                    HStack {
                        Text("Kemiripan")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("Kemiripan", selection: $preset) {
                            ForEach(SimilarityPreset.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 230)
                    }

                    if let month = store.selectedMonth {
                        Toggle("Hanya bulan \(month.label)", isOn: $useActiveMonth)
                            .font(.caption.weight(.semibold))
                            .tint(.blue)
                    }

                    if isScanning {
                        VStack(spacing: 6) {
                            ProgressView(value: scanTotal > 0 ? Double(scannedCount) / Double(scanTotal) : 0)
                                .tint(.blue)
                            HStack {
                                Text("Menganalisis \(scannedCount.formatted()) / \(scanTotal.formatted()) foto (offline)…")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Batal") {
                                    scanTask?.cancel()
                                    isScanning = false
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.red)
                            }
                        }
                    } else {
                        Button {
                            startScan()
                        } label: {
                            Label(hasScanned ? "Scan Ulang" : "Mulai Scan Mirip", systemImage: "sparkles.rectangle.stack")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(12)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 12)

                // Results
                if !groups.isEmpty {
                    HStack {
                        Text("\(groups.count) grup · \(totalDuplicates) duplikat ditemukan")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Tandai Semua Duplikat") {
                            let ids = groups.flatMap(\.duplicateIds)
                            store.markIds(ids, selected: true)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.red)
                    }
                    .padding(.horizontal, 14)

                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(groups) { group in
                                SimilarGroupCard(
                                    group: group,
                                    onPreview: onPreview,
                                    onCompare: { compareGroup = group }
                                )
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 20)
                    }
                } else if hasScanned && !isScanning {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 46))
                        .foregroundColor(.green)
                    Text("Tidak ada foto mirip ditemukan")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Coba ubah kemiripan ke Longgar atau perluas cakupan.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                } else if !isScanning {
                    Spacer()
                    Image(systemName: "square.on.square.dashed")
                        .font(.system(size: 46))
                        .foregroundColor(.secondary)
                    Text("100% offline pakai Apple Vision")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Otomatis tandai foto resolusi tertinggi sebagai TERBAIK.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Foto Mirip & Duplikat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Tutup") {
                        scanTask?.cancel()
                        dismiss()
                    }
                }
            }
        }
        .onDisappear {
            scanTask?.cancel()
        }
        .sheet(item: $compareGroup) { group in
            if group.assets.count >= 2 {
                CompareView(
                    leftAsset: group.assets[0],
                    rightAsset: group.assets[1],
                    bestAssetId: group.bestAssetId
                )
                .environmentObject(store)
            }
        }
    }

    private func startScan() {
        scanTask?.cancel()
        groups = []
        hasScanned = false
        isScanning = true
        scannedCount = 0

        let assets = store.photoAssetsForScan(
            scope: scope,
            restrictToActiveMonth: useActiveMonth
        )
        scanTotal = assets.count
        let distance = preset.maxDistance

        scanTask = Task {
            let found = await SimilarScanService.scan(
                assets: assets,
                maxDistance: distance
            ) { current, total in
                self.scannedCount = current
                self.scanTotal = total
            }
            if !Task.isCancelled {
                await MainActor.run {
                    self.groups = found
                    self.isScanning = false
                    self.hasScanned = true
                }
            }
        }
    }
}

private struct SimilarGroupCard: View {
    @EnvironmentObject private var store: PhotoStore
    let group: SimilarGroup
    let onPreview: (PHAsset) -> Void
    let onCompare: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(group.assets.count) foto mirip")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                Spacer()
                Button("Bandingkan") {
                    onCompare()
                }
                .font(.caption2.weight(.bold))
                .foregroundColor(Theme.accent)
                Button("Tandai \(group.duplicateIds.count)") {
                    store.markIds(group.duplicateIds, selected: true)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                .font(.caption2.weight(.bold))
                .foregroundColor(.red)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(group.assets, id: \.localIdentifier) { asset in
                        let isBest = (asset.localIdentifier == group.bestAssetId)
                        let isSelected = store.isSelected(asset)
                        ZStack(alignment: .topTrailing) {
                            AssetThumbnailCell(
                                asset: asset,
                                isSelected: isSelected,
                                onTap: { store.toggleSelection(for: asset) },
                                onPreview: { onPreview(asset) }
                            )
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            if isBest {
                                VStack {
                                    HStack {
                                        Text("TERBAIK")
                                            .font(.system(size: 8, weight: .heavy))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.green)
                                            .foregroundColor(.black)
                                            .clipShape(Capsule())
                                        Spacer()
                                    }
                                    Spacer()
                                }
                                .padding(5)
                            } else if let score = group.matchScores[asset.localIdentifier] {
                                VStack {
                                    HStack {
                                        Text("\(score)% mirip")
                                            .font(.system(size: 8, weight: .bold))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Color.black.opacity(0.75))
                                            .foregroundColor(.white)
                                            .clipShape(Capsule())
                                        Spacer()
                                    }
                                    Spacer()
                                }
                                .padding(5)
                            }
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color(white: 0.1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
