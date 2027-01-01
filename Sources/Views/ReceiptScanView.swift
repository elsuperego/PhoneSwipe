import Photos
import SwiftUI
import UIKit

struct ReceiptScanView: View {
    @EnvironmentObject private var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    let onPreview: (PHAsset) -> Void

    @State private var scope: ScanScope = .latest500
    @State private var useActiveMonth = true
    @State private var isScanning = false
    @State private var scannedCount = 0
    @State private var scanTotal = 0
    @State private var candidates: [ReceiptCandidate] = []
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
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Picker("Cakupan", selection: $scope) {
                            ForEach(ScanScope.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 230)
                    }

                    if let month = store.selectedMonth {
                        Toggle("Hanya bulan \(month.label)", isOn: $useActiveMonth)
                            .font(.caption.weight(.semibold))
                            .tint(Theme.accent)
                    }

                    if isScanning {
                        VStack(spacing: 6) {
                            ProgressView(value: scanTotal > 0 ? Double(scannedCount) / Double(scanTotal) : 0)
                                .tint(Theme.accent)
                            HStack {
                                Text("Membaca teks OCR \(scannedCount.formatted()) / \(scanTotal.formatted()) screenshot…")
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
                        Button {
                            startScan()
                        } label: {
                            Label(hasScanned ? "Scan Ulang" : "Scan Struk / OTP / Transfer", systemImage: "doc.text.viewfinder")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Theme.accent)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
                .padding(12)
                .background(Theme.surface)
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusSheet).stroke(Theme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSheet))
                .padding(.horizontal, 12)

                if !candidates.isEmpty {
                    HStack {
                        Text("\(candidates.count) screenshot terdeteksi")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Button("Tandai Semua") {
                            store.markIds(candidates.map(\.id), selected: true)
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(Theme.destructive)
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
                                    Text(item.matchedTag)
                                        .font(.system(size: 8.5, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Theme.accent.opacity(0.92))
                                        .foregroundColor(.white)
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
                        .font(.system(size: 44))
                        .foregroundColor(Theme.keep)
                    Text("Tidak ada struk/OTP ditemukan")
                        .font(.headline)
                        .foregroundColor(Theme.textPrimary)
                    Spacer()
                } else if !isScanning {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 44))
                        .foregroundColor(Theme.textTertiary)
                    Text("Deteksi OCR 100% offline")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Theme.textPrimary)
                    Text("Cari screenshot QRIS, transfer e-wallet/bank, kode OTP, dan struk belanja yang sudah kadaluarsa.")
                        .font(.caption)
                        .foregroundColor(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.canvas.ignoresSafeArea())
            .navigationTitle("Struk & OTP (OCR)")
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

        let assets = store.screenshotAssetsForScan(scope: scope, restrictToActiveMonth: useActiveMonth)
        scanTotal = assets.count

        scanTask = Task {
            let found = await ReceiptScanService.scan(assets: assets) { current, total in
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
