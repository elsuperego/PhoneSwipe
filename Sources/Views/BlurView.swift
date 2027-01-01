import Photos
import SwiftUI
import UIKit

private enum BlurSensitivity: String, CaseIterable, Identifiable {
    case strict = "Sangat Blur"
    case medium = "Sedang"
    case loose = "Longgar"

    var id: String { rawValue }

    var threshold: Double {
        switch self {
        case .strict: return 38
        case .medium: return 80
        case .loose: return 140
        }
    }
}

struct BlurView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    let onPreview: (PHAsset) -> Void

    @State private var scope: ScanScope = .latest500
    @State private var sensitivity: BlurSensitivity = .medium
    @State private var useActiveMonth = true
    @State private var isScanning = false
    @State private var scannedCount = 0
    @State private var scanTotal = 0
    @State private var candidates: [BlurCandidate] = []
    @State private var hasScanned = false
    @State private var scanTask: Task<Void, Never>?

    private let columns = [
        GridItem(.flexible(), spacing: 3),
        GridItem(.flexible(), spacing: 3),
        GridItem(.flexible(), spacing: 3)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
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
                        Text("Batas")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Picker("Batas", selection: $sensitivity) {
                            ForEach(BlurSensitivity.allCases) { s in
                                Text(s.rawValue).tag(s)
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
                                .tint(.orange)
                            HStack {
                                Text("Cek ketajaman \(scannedCount.formatted()) / \(scanTotal.formatted()) foto…")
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
                            Label(hasScanned ? "Scan Ulang" : "Mulai Scan Blur", systemImage: "camera.metering.none")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color.orange)
                                .foregroundColor(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(12)
                .background(Color(white: 0.1))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 12)

                if !candidates.isEmpty {
                    HStack {
                        Text("\(candidates.count) foto terdeteksi blur")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Tandai Semua Blur") {
                            store.markIds(candidates.map(\.id), selected: true)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.red)
                    }
                    .padding(.horizontal, 14)

                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 3) {
                            ForEach(candidates) { item in
                                ZStack(alignment: .bottomLeading) {
                                    AssetThumbnailCell(
                                        asset: item.asset,
                                        isSelected: store.isSelected(item.asset),
                                        onTap: { store.toggleSelection(for: item.asset) },
                                        onPreview: { onPreview(item.asset) }
                                    )
                                    Text("Skor \(Int(item.sharpness))")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.9))
                                        .foregroundColor(.black)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                        .padding(4)
                                }
                            }
                        }
                        .padding(.horizontal, 3)
                        .padding(.bottom, 20)
                    }
                } else if hasScanned && !isScanning {
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 46))
                        .foregroundColor(.green)
                    Text("Tidak ada foto blur ditemukan")
                        .font(.headline)
                        .foregroundColor(.white)
                    Text("Coba geser batas ke Longgar untuk hasil lebih banyak.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                } else if !isScanning {
                    Spacer()
                    Image(systemName: "aqi.medium")
                        .font(.system(size: 46))
                        .foregroundColor(.secondary)
                    Text("Urut dari paling blur dulu")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                    Text("Skor rendah berarti detail/edge lebih kabur.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Deteksi Foto Blur")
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
        candidates = []
        hasScanned = false
        isScanning = true
        scannedCount = 0

        let assets = store.photoAssetsForScan(
            scope: scope,
            restrictToActiveMonth: useActiveMonth
        )
        scanTotal = assets.count
        let threshold = sensitivity.threshold

        scanTask = Task {
            let found = await BlurScanService.scan(
                assets: assets,
                threshold: threshold
            ) { current, total in
                self.scannedCount = current
                self.scanTotal = total
            }
            if !Task.isCancelled {
                await MainActor.run {
                    self.candidates = found
                    self.isScanning = false
                    self.hasScanned = true
                }
            }
        }
    }
}
