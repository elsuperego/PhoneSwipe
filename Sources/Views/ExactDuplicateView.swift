import Photos
import SwiftUI
import UIKit

struct ExactDuplicateView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    let onPreview: (PHAsset) -> Void

    @State private var isScanning = false
    @State private var stageLabel = "Siap"
    @State private var progressCurrent = 0
    @State private var progressTotal = 0
    @State private var groups: [ExactDuplicateGroup] = []
    @State private var hasScanned = false
    @State private var scanTask: Task<Void, Never>?

    private var totalReclaimable: Int64 {
        groups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    private var totalDuplicateCount: Int {
        groups.reduce(0) { $0 + $1.duplicateIds.count }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    Text("Cocokin ukuran byte, dimensi, durasi & SHA-256 hash — 100% akurat untuk foto & video yang tersimpan ganda.")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if isScanning {
                        VStack(spacing: 6) {
                            ProgressView(value: progressTotal > 0 ? Double(progressCurrent) / Double(progressTotal) : 0)
                                .tint(.white)
                            HStack {
                                Text("\(stageLabel)… \(progressCurrent.formatted()) / \(progressTotal.formatted())")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(Theme.textSecondary)
                                Spacer()
                                Button("Batal") {
                                    scanTask?.cancel()
                                    isScanning = false
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(Theme.destructive)
                            }
                        }
                    } else {
                        Button(action: startScan) {
                            Label(hasScanned ? "Scan Ulang" : "Scan Duplikat Persis", systemImage: "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(white: 0.94))
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(PressableScaleStyle())
                    }
                }
                .padding(12)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 0.75))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                .padding(.horizontal, 14)

                if !groups.isEmpty {
                    HStack {
                        Text("\(groups.count) grup · \(totalDuplicateCount) dobel · ~\(MediaFormatters.bytes(totalReclaimable))")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Button("Tandai Semua") {
                            store.markIds(groups.flatMap(\.duplicateIds), selected: true)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.destructive)
                    }
                    .padding(.horizontal, 16)

                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(groups) { group in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("\(group.assets.count) kembar · \(MediaFormatters.bytes(group.fileSizeBytes))/file")
                                            .font(.caption.bold().monospacedDigit())
                                            .foregroundColor(.white)
                                        Spacer()
                                        Button("Tandai \(group.duplicateIds.count)") {
                                            store.markIds(group.duplicateIds, selected: true)
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        }
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(Theme.destructive)
                                    }

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 8) {
                                            ForEach(group.assets, id: \.localIdentifier) { asset in
                                                let isOriginal = (asset.localIdentifier == group.keepAssetId)
                                                ZStack(alignment: .topLeading) {
                                                    AssetThumbnailCell(
                                                        asset: asset,
                                                        isSelected: store.isSelected(asset),
                                                        onTap: { store.toggleSelection(for: asset) },
                                                        onPreview: { onPreview(asset) }
                                                    )
                                                    .frame(width: 96, height: 96)
                                                    .clipShape(RoundedRectangle(cornerRadius: 8))

                                                    if isOriginal {
                                                        Text("ASLI")
                                                            .font(.system(size: 8, weight: .bold))
                                                            .padding(.horizontal, 5)
                                                            .padding(.vertical, 2)
                                                            .background(Theme.keep)
                                                            .foregroundColor(.black)
                                                            .clipShape(Capsule())
                                                            .padding(5)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(10)
                                .background(Theme.surface)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.hairline, lineWidth: 0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 20)
                    }
                } else if hasScanned && !isScanning {
                    Spacer()
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 42, weight: .ultraLight))
                        .foregroundColor(Theme.keep)
                    Text("Tidak ada duplikat persis ditemukan")
                        .font(.headline)
                        .foregroundColor(.white)
                    Spacer()
                } else if !isScanning {
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 42, weight: .ultraLight))
                        .foregroundColor(Theme.textTertiary)
                    Text("100% akurat, offline, foto + video")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(Theme.textSecondary)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Duplikat Persis")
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
    }

    private func startScan() {
        scanTask?.cancel()
        groups = []
        hasScanned = false
        isScanning = true
        progressCurrent = 0
        progressTotal = 0

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let all = PHAsset.fetchAssets(with: options)
        var list: [PHAsset] = []
        list.reserveCapacity(all.count)
        all.enumerateObjects { asset, _, _ in
            list.append(asset)
        }
        progressTotal = list.count

        scanTask = Task {
            let found = await ExactDuplicateService.scan(assets: list) { curr, total, label in
                self.progressCurrent = curr
                self.progressTotal = total
                self.stageLabel = label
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
